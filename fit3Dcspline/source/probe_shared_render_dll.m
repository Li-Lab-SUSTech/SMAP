% Call SMAP's shared GPU DLLs from MATLAB on captured fitter inputs.
% The bridge is diagnostic and leaves SMAP's production MEX selection intact.
traceRoot = getenv('SMAP_TRACE_ROOT');
assert(~isempty(traceRoot), 'Set SMAP_TRACE_ROOT to the smap_mex_trace directory.');
addpath(fullfile(traceRoot, 'bridge'));
sharedDllRoot = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'lib', 'dll');

singleInput = fullfile(traceRoot, 'single', 'single_stages.mat');
load(singleInput, 'imstack', 'coeff', 'Pgpu', 'Pcpu');
[Psingle, Csingle, Lsingle] = render_gpu_dll_bridge('single', ...
    fullfile(sharedDllRoot, 'GPUmleFit_LM.dll'), imstack, 5, 50, coeff, ...
    single(0), single(size(coeff, 3)/2));
fprintf('SHARED_DLL_SINGLE_ROW2='); fprintf(' %.9g', Psingle(2, :)); fprintf('\n');
fprintf('SMAP_GPU_SINGLE_ROW2='); fprintf(' %.9g', Pgpu(2, :)); fprintf('\n');
fprintf('SMAP_CPU_SINGLE_ROW2='); fprintf(' %.9g', Pcpu(2, :)); fprintf('\n');
save(fullfile(traceRoot, 'single', 'shared_dll_result.mat'), ...
    'Psingle', 'Csingle', 'Lsingle');

dualInput = fullfile(traceRoot, 'dual', 'input.mat');
load(dualInput, 'stack', 'shared', 'coeff', 'shift', 'iterations', 'zstart');
addpath(fullfile(fileparts(fileparts(fileparts(mfilename('fullpath')))), 'shared', 'mexfiles'));
nfits = size(stack, 3);
nchannels = size(stack, 4);
shared = repmat(int32(shared), [1 nfits]);
dT = zeros(5, nchannels*2, nfits, 'single');
dT(1:2, 1:nchannels, :) = shift(1:2, :, :);
dT(:, nchannels+1:2*nchannels, :) = repmat(ones(5, nchannels, 'single'), [1 1 nfits]);
zstarts = repmat(single(size(coeff, 3)/2 + zstart), [1 nfits]);
[Pdual, Cdual, Ldual] = render_gpu_dll_bridge('dual', ...
    fullfile(sharedDllRoot, 'GPUmleFit_LM_MultiChannel.dll'), stack, 2, ...
    shared, int32(iterations), coeff, dT, single(0), zstarts);
[Psmap, Csmap, Lsmap] = GPUmleFit_LM_MultiChannel( ...
    stack, 2, shared, int32(iterations), coeff, dT, single(0), 1, zstarts);
fprintf('SHARED_DLL_DUAL_ROW2='); fprintf(' %.9g', Pdual(2, :)); fprintf('\n');
fprintf('SMAP_GPU_DUAL_ROW2='); fprintf(' %.9g', Psmap(2, :)); fprintf('\n');
save(fullfile(traceRoot, 'dual', 'shared_dll_result.mat'), ...
    'Pdual', 'Cdual', 'Ldual', 'Psmap', 'Csmap', 'Lsmap');
