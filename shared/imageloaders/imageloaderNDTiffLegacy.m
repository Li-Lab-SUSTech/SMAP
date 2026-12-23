classdef imageloaderNDTiffLegacy<imageloaderTifSimple
    % Legacy MLS reader for NDTiffStack files without an adjacent index.
    methods
        function obj=imageloaderNDTiffLegacy(varargin)
            obj@imageloaderTifSimple(varargin{:});
        end
        function tags=getmetadatatagsi(obj)
            tags=getmetadatatagsi@imageloaderTifSimple(obj);
            try
                extra=readLegacyNDTiffMetadata(obj.file);
                tags=[extra; tags];
            catch err
                warning('MLS:NDTiffMetadata','Using TIFF tags for %s. Python metadata unavailable: %s',obj.file,err.message);
            end
            obj.allmetadatatags=tags;
        end
    end
end
