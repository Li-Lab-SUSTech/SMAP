classdef imageloaderTucam<interfaces.imageloaderSMAP
    % Read all TIFF segments of one acquisition in camera manifest order.
    properties
        filename
        fileFrames
        tiffHandle
    end
    methods (Static)
        function yes=matches(file)
            tags=readTiffSidecar(file);
            yes=any(strcmpi(tags(:,1),'NumberOfFiles')) && ...
                any(strcmpi(tags(:,1),'Filename1')) && any(strcmpi(tags(:,1),'NumberOfFrames1'));
        end
    end
    methods
        function obj=imageloaderTucam(varargin)
            obj@interfaces.imageloaderSMAP(varargin{:});
        end
        function openi(obj,file)
            obj.closei();
            obj.file=file;
            tags=readTiffSidecar(file);
            count=str2double(value(tags,'NumberOfFiles'));
            if ~isscalar(count) || ~isfinite(count) || count<1 || count~=fix(count)
                error('Tucam:Manifest','Invalid NumberOfFiles for %s.',file);
            end
            obj.fileFrames=zeros(1,count);
            obj.filename=cell(1,count);
            obj.tiffHandle=cell(1,count);
            folder=fileparts(file);
            for k=1:count
                name=value(tags,sprintf('Filename%d',k));
                n=str2double(value(tags,sprintf('NumberOfFrames%d',k)));
                if isempty(name) || ~isfinite(n) || n<1 || n~=fix(n)
                    error('Tucam:Manifest','Invalid segment %d in the manifest for %s.',k,file);
                end
                obj.filename{k}=fullfile(folder,name);
                obj.fileFrames(k)=n;
            end
            obj.tiffHandle{1}=Tiff(obj.filename{1},'r');
            try
                first=obj.tiffHandle{1};
                n=sum(obj.fileFrames);
                obj.allmetadatatags=[tags; {'Width info',first.getTag('ImageWidth'); ...
                    'Height info',first.getTag('ImageLength'); 'FileName',file; ...
                    'Frames',num2str(n); 'numberOfFrames info',n}];
                if ~any(strcmpi(tags(:,1),'frames direct'))
                    obj.allmetadatatags(end+1,:)={'frames direct',num2str(n)};
                end
                obj.metadata.numberOfFrames=n;
                obj.getmetadata();
                [~,~,ext]=fileparts(file);
                obj.metadata.basefile=[folder ext];
            catch err
                obj.closei();
                rethrow(err)
            end
        end
        function image=getimagei(obj,frame)
            image=[];
            ends=cumsum(obj.fileFrames);
            k=find(frame<=ends,1);
            if isempty(k) || frame<1 || frame~=fix(frame), return; end
            if isempty(obj.tiffHandle{k})
                obj.tiffHandle{k}=Tiff(obj.filename{k},'r');
            end
            t=obj.tiffHandle{k};
            % Walk the TIFF directory chain for consecutive frames, as in
            % Shiwei. Only seek for a jump or a rewind within this segment.
            target=frame-ends(k)+obj.fileFrames(k);
            current=t.currentDirectory();
            if target==current+1
                t.nextDirectory();
            elseif target~=current
                t.setDirectory(target);
            end
            image=t.read();
        end
        function closei(obj)
            for k=1:numel(obj.tiffHandle)
                if ~isempty(obj.tiffHandle{k}), obj.tiffHandle{k}.close(); end
            end
            obj.tiffHandle={};
        end
        function tags=getmetadatatagsi(obj)
            tags=obj.allmetadatatags;
        end
    end
end

function out=value(tags,key)
idx=find(strcmpi(tags(:,1),key),1);
out='';
if ~isempty(idx), out=tags{idx,2}; end
end
