function [pairs,roi]=readTiffSidecar(file)
% Match acquisition sections by TIFF name. An unlisted [metadata] section
% is also usable in the conventional metadata.cfg next to an ordinary TIFF.
pairs=cell(0,2);
roi=[];
[folder,name,ext]=fileparts(file);
if ~any(strcmpi(ext,{'.tif','.tiff'})), return; end
if isempty(folder), folder='.'; end
files=dir(fullfile(folder,'*metadata.cfg'));
[~,order]=sort(~strcmpi({files.name},'metadata.cfg'));
for index=order(:)'
    try
        contents=fileread(fullfile(folder,files(index).name));
    catch
        continue
    end
    header='(?m)^[ \t]*\[([^\]\r\n]+)\][ \t]*\r?$';
    sections=regexp(contents,header,'split');
    names=regexp(contents,header,'tokens');
    hasFileList=~isempty(regexpi(contents,'(?m)^[ \t]*Filename[0-9]+[ \t]*=','once'));
    for k=1:numel(sections)
        entries=regexp(sections{k},'(?m)^[ \t]*([^=;#\r\n]+?)[ \t]*=[ \t]*([^\r\n]*)','tokens');
        if isempty(entries), continue; end
        tags=strtrim(vertcat(entries{:}));
        listed=~cellfun('isempty',regexpi(tags(:,1),'^Filename[0-9]+$','once'));
        if hasFileList
            if ~any(strcmpi(tags(listed,2),[name ext])), continue; end
        elseif ~strcmpi(files(index).name,'metadata.cfg') || k==1 || ~strcmpi(names{k-1}{1},'metadata')
            continue
        end
        idx=find(strcmpi(tags(:,1),'ROI direct'),1);
        if ~isempty(idx)
            r=str2double(regexp(tags{idx,2},'[,\s]+','split'));
            if numel(r)~=4 || any(~isfinite(r) | r~=fix(r) | r<0), continue; end
            reader=Tiff(file,'r');
            cleanup=onCleanup(@() reader.close());
            sz=double([reader.getTag('ImageWidth') reader.getTag('ImageLength')]);
            clear cleanup
            if ~isequal(r(3:4),sz), continue; end
            roi=r;
            tags{idx,2}=num2str(r);
        end
        pairs=tags;
        return
    end
end
end
