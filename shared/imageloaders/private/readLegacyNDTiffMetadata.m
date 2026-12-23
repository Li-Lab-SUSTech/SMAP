function extra=readLegacyNDTiffMetadata(file)
% MATLAB may resolve py.* before entering the caller's try block. Keep
% interpreter startup inside this function so TIFF-only reading still works.
reader=py.importlib.import_module('shared.imageloaders.read_tiff_dataset');
entries=reader.read_tiff_metadata(fileparts(fileparts(file)));
extra=cell(0,2);
for k=1:length(entries)
    entry=cell(entries{k});
    v=entry{2};
    if isa(v,'py.str'), v=char(v); end
    if isa(v,'py.int'), v=double(v); end
    if ischar(v) || isnumeric(v)
        extra(end+1,:)={char(entry{1}),v};
    end
end
end
