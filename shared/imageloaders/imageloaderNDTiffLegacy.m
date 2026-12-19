classdef imageloaderNDTiffLegacy<imageloaderTifSimple
    % Legacy MLS reader for NDTiffStack files without an adjacent index.
    methods
        function obj=imageloaderNDTiffLegacy(varargin)
            obj@imageloaderTifSimple(varargin{:});
        end
        function tags=getmetadatatagsi(obj)
            tags=getmetadatatagsi@imageloaderTifSimple(obj);
            try
                reader=py.importlib.import_module('shared.imageloaders.read_tiff_dataset');
                entries=reader.read_tiff_metadata(fileparts(fileparts(obj.file)));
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
                tags=[extra; tags];
            catch err
                warning('MLS:NDTiffMetadata','Using TIFF tags for %s. Python metadata unavailable: %s',obj.file,err.message);
            end
            obj.allmetadatatags=tags;
        end
    end
end
