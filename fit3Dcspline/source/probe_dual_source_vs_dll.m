% Compare SMAP's checked-in dual MEX source with DLL_Source on identical ROIs.
traceRoot = getenv('SMAP_TRACE_ROOT');
assert(~isempty(traceRoot), 'Set SMAP_TRACE_ROOT to the captured input folder.');
addpath(fullfile(traceRoot, 'dual'));
addpath(fullfile(traceRoot, 'bridge'));
load(fullfile(traceRoot, 'dual', 'input.mat'), ...
    'stack', 'shared', 'coeff', 'shift', 'iterations', 'zstart');
nfits = size(stack, 3);
nchannels = size(stack, 4);
shared = repmat(int32(shared(:)), [1 nfits]);
dT = zeros(5, nchannels*2, nfits, 'single');
dT(1:2, 1:nchannels, :) = shift(1:2, :, :);
dT(:, nchannels+1:2*nchannels, :) = ...
    repmat(ones(5, nchannels, 'single'), [1 1 nfits]);
zstarts = repmat(single(size(coeff, 3)/2 + zstart), [1 nfits]);
[Pmex, Cmex, Lmex] = GPUmleFit_LM_MultiChannel_source( ...
    stack, 2, shared, int32(iterations), coeff, dT, single(0), 1, zstarts);
dllPath = fullfile(traceRoot, 'dual_source_dll', ...
    'GPUmleFit_LM_MultiChannel.dll');
[Pdll, Cdll, Ldll] = render_gpu_dll_bridge('dual', dllPath, ...
    stack, 2, shared, int32(iterations), coeff, dT, single(0), zstarts);
fprintf('DUAL_SOURCE_VS_DLL P_maxdiff=%.9g C_maxdiff=%.9g L_maxdiff=%.9g\n', ...
    max(abs(Pmex(:)-Pdll(:))), max(abs(Cmex(:)-Cdll(:))), ...
    max(abs(Lmex(:)-Ldll(:))));
fprintf('DUAL_SOURCE_ROW2='); fprintf(' %.9g', Pmex(2, :)); fprintf('\n');
fprintf('DUAL_DLL_ROW2='); fprintf(' %.9g', Pdll(2, :)); fprintf('\n');
assert(isequaln(Pmex, Pdll) && isequaln(Cmex, Cdll) && ...
    isequaln(Lmex, Ldll), 'SMAP source and DLL_Source output differ.');
save(fullfile(traceRoot, 'dual', 'source_vs_dll.mat'), ...
    'Pmex', 'Cmex', 'Lmex', 'Pdll', 'Cdll', 'Ldll');
