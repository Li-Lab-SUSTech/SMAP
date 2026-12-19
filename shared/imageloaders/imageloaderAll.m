function [io]=imageloaderAll(varargin)
% imageloaderAll selects the right image loader based on the presence of
% metadata.
%file, metadata, P
file=varargin{1};
if iscell(file) %multiple channales
    file=file{1};
end
   [path,~,ext]=fileparts(file);
%    info=imfinfo(file);Tiff
   switch lower(ext)
       case {'.tif','.tiff'}
           if isNDTiff(path)
               imloader=@imageloaderNDTiff;
           elseif exist([path filesep 'metadata.txt'],'file')
%                imloader=@imageloaderMM;s
               if countfiles(file)>1 && ~(any(strfind(file,'MMStack'))||any(strfind(file,'.ome.')))
                   imloader=@imageloaderMMsingle;
               else
                   imloader=@imageloaderMM;
               end
           elseif ~isempty(dir([path filesep '*metadata.txt']))
                imloader=@imageloaderMM;
           elseif imageloaderTucam.matches(file)
               imloader=@imageloaderTucam;
           elseif any(strfind(file,'MMStack'))
                imloader=@imageloaderMM;
           elseif filesize(file)>4e9&&filesize(file)<4.5e9
               imloader=@imageloaderMM;
           elseif countfiles(file)>1000
               imloader=@imageloaderMMsingle;
           elseif contains(file,'NDTiffStack')
               imloader=@imageloaderNDTiffLegacy;
           else
               imloader=@imageloaderOME;
%                imloader=@imageloaderMM;
           end
       case '' %directory
           if isNDTiff(file)
               imloader=@imageloaderNDTiff;
           else
               fns=dir([file filesep '*.tif']);
               varargin{1}=[file filesep fns(1).name];
               ext='.tif';
               imloader=@imageloaderMMsingle;
           end
       case '.dcimg'
           imloader=@imageloaderDCIMG;
       case '.mat'
           imloader=@imageloader_mat;
       otherwise
           imloader=@imageloaderOME;
   end    
   isTiff=any(strcmpi(ext,{'.tif','.tiff'}));
   if isTiff && isequal(imloader,@imageloaderOME) && ~bfCheckJavaPath()
       imloader=@imageloaderTifSimple;
   end
   try
       io=imloader(varargin{:});
   catch primaryError
       if ~isTiff || isequal(imloader,@imageloaderTifSimple) || isequal(imloader,@imageloaderTucam)
           rethrow(primaryError)
       end
       try
           io=imageloaderTifSimple(varargin{:});
       catch tiffError
           rethrow(addCause(primaryError,tiffError))
       end
       fprintf('Using the simple TIFF reader for %s (%s: %s)\n', ...
           file,func2str(imloader),primaryError.message);
   end
end

function isnd=isNDTiff(path)
%NDTiff datasets are directories with an NDTiff.index file
if isempty(path)
    path='.';
end
isnd=exist([path filesep 'NDTiff.index'],'file')>0;
end
function f=filesize(file)
d=dir(file);
f=d.bytes;
end
function numf=countfiles(file)
files=myfastdir(fileparts(file),'*.tif');
if isempty(files)
    numf=0;
    return
end
sstr=regexprep(files{1},'[0-9]*','[0-9]*');
isfile=regexp(files,sstr);
numf=sum(cell2mat(isfile));

end

%distinguish:
    %MM Tif single (with Metadata)
    %MM Tif stack (with Metadata)
    %Tif single wihtout metadata
    %Tif stack without metadata
    %any ome compatible file