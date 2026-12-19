function [P,CRLB,LogL]=mleFit_LM_global_gauss(varargin)
% The legacy native Gaussian fitters require all three output arguments.
persistent fitter
backends={@GPUmleFit_LM_MultiChannel_Gauss,@CPUmleFit_global_Gauss};
if ~isempty(fitter)
    [P,CRLB,LogL]=backends{fitter}(varargin{:});
    return
end
try
    [P,CRLB,LogL]=backends{1}(varargin{:});
    fitter=1;
catch gpuError
    try
        [P,CRLB,LogL]=backends{2}(varargin{:});
        fitter=2;
    catch cpuError
        rethrow(addCause(cpuError,gpuError));
    end
end
disp(['using: ' func2str(backends{fitter})]);
end
