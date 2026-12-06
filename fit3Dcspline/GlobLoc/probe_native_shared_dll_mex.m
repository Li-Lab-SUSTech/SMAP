% Compare the production MEX adapters with the DLL bridge on captured ROIs.
traceRoot = getenv('SMAP_TRACE_ROOT');
assert(~isempty(traceRoot), 'Set SMAP_TRACE_ROOT first.');
fitRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(traceRoot, 'bridge'));
dllRoot = fullfile(fitRoot, 'lib', 'dll');

singleInput = load(fullfile(traceRoot, 'single', 'single_stages.mat'), ...
    'imstack', 'coeff', 'Pgpu', 'Pcpu');
imstack = singleInput.imstack;
coeff = singleInput.coeff;
z0 = single(size(coeff, 3) / 2);
[p, c, ll] = GPUmleFit_LM_NoRestrict(imstack, 5, 50, coeff, single(0), 1, z0);
[pRef, cRef, llRef] = render_gpu_dll_bridge('single', ...
    fullfile(dllRoot, 'GPUmleFit_LM.dll'), imstack, 5, 50, coeff, single(0), z0);
assert(max(abs(p(:)-pRef(:))) < 1e-3);
assert(max(abs(c(:)-cRef(:))) < 1e-3);
assert(max(abs(ll(:)-llRef(:))) < 1e-3);
fprintf('SINGLE_SPLINE_MEX_DLL_MAX_DIFF=%.9g\n', max(abs(p(:)-pRef(:))));
fprintf('SINGLE_SPLINE_NEW_OLD_GPU_MAX_DIFF=%.9g\n', ...
    max(abs(p(:)-singleInput.Pgpu(:))));
[pCpu, ~, ~] = CPUmleFit_LM(imstack, 5, 50, coeff, single(0), 1, z0);
assert(all(isfinite(pCpu(:))));
fprintf('SINGLE_SPLINE_NEW_OLD_CPU_MAX_DIFF=%.9g\n', ...
    max(abs(pCpu(:)-singleInput.Pcpu(:))));

for fitMode = [1 2 4]
    roi = imstack(:,:,1);
    sigma = single(1.5);
    [p, c, ll] = GPUmleFit_LM_NoRestrict(roi, fitMode, 30, sigma, single(0), 1, single(0));
    [pRef, cRef, llRef] = render_gpu_dll_bridge('single', ...
        fullfile(dllRoot, 'GPUmleFit_LM.dll'), roi, fitMode, 30, sigma, single(0), single(0));
    assert(max(abs(p(:)-pRef(:))) < 1e-3);
    assert(max(abs(c(:)-cRef(:))) < 1e-3);
    assert(max(abs(ll(:)-llRef(:))) < 1e-3);
    [pCpu, cCpu, llCpu] = CPUmleFit_LM(roi, fitMode, 30, sigma, single(0), 1, single(0));
    assert(isequal(size(pCpu),size(p)) && isequal(size(cCpu),size(c)));
    assert(all(isfinite(pCpu(:))) && all(isfinite(cCpu(:))) && all(isfinite(llCpu(:))));
    fprintf('SINGLE_MODE_%d_MEX_DLL_MAX_DIFF=%.9g\n', fitMode, max(abs(p(:)-pRef(:))));
end

gaussianZ = single([1.5 0 0 0 0 0.5 0.5 1.5]);
[p, c, ll] = CPUmleFit_LM(imstack(:,:,1), 3, 30, gaussianZ, single(0), 1, single(0));
[pRef, cRef, llRef] = CPUmleFit_LM_legacy(imstack(:,:,1), 3, 30, gaussianZ, single(0), 1, single(0));
assert(isequaln(p,pRef) && isequaln(c,cRef) && isequaln(ll,llRef));
fprintf('GAUSSIAN_Z_LEGACY_FALLBACK=ok\n');
[p, c, ll] = GPUmleFit_LM_NoRestrict(imstack(:,:,1), 3, 30, gaussianZ, single(0), 1, single(0));
[pRef, cRef, llRef] = GPUmleFit_LM_NoRestrict_legacy(imstack(:,:,1), 3, 30, gaussianZ, single(0), 1, single(0));
assert(isequaln(p,pRef) && isequaln(c,cRef) && isequaln(ll,llRef));
fprintf('GAUSSIAN_Z_GPU_LEGACY_FALLBACK=ok\n');

dualInput = load(fullfile(traceRoot, 'dual', 'input.mat'), ...
    'stack', 'shared', 'coeff', 'shift', 'iterations', 'zstart');
stack = dualInput.stack;
nfits = size(stack,3);
nchannels = size(stack,4);
shared = repmat(int32(dualInput.shared(:)), [1 nfits]);
coeff = dualInput.coeff;
dT = zeros(5, nchannels*2, nfits, 'single');
dT(1:2, 1:nchannels, :) = dualInput.shift(1:2, :, :);
dT(:, nchannels+1:2*nchannels, :) = repmat(ones(5,nchannels,'single'),[1 1 nfits]);
zstarts = repmat(single(size(coeff,3)/2 + dualInput.zstart), [1 nfits]);
[p, c, ll] = GPUmleFit_LM_MultiChannel(stack, 2, shared, ...
    int32(dualInput.iterations), coeff, dT, single(0), 1, zstarts);
[pRef, cRef, llRef] = render_gpu_dll_bridge('dual', ...
    fullfile(dllRoot, 'GPUmleFit_LM_MultiChannel.dll'), stack, 2, shared, ...
    int32(dualInput.iterations), coeff, dT, single(0), zstarts);
assert(max(abs(p(:)-pRef(:))) < 1e-3);
assert(max(abs(c(:)-cRef(:))) < 1e-3);
assert(max(abs(ll(:)-llRef(:))) < 1e-3);
fprintf('DUAL_SPLINE_MEX_DLL_MAX_DIFF=%.9g\n', max(abs(p(:)-pRef(:))));
% Calibration's mleFit_LM_global may repeat an already ROI-expanded shared
% matrix. Its eight-input fitter probe must retain the legacy MEX behavior.
expandedShared = repmat(shared, [1 nfits]);
[pProbe, cProbe, llProbe] = GPUmleFit_LM_MultiChannel(stack, 2, ...
    shared, int32(dualInput.iterations), coeff, dT, single(0), 0);
[pExpanded, cExpanded, llExpanded] = GPUmleFit_LM_MultiChannel(stack, 2, ...
    expandedShared, int32(dualInput.iterations), coeff, dT, single(0), 0);
assert(isequaln(pExpanded,pProbe) && isequaln(cExpanded,cProbe) && isequaln(llExpanded,llProbe));
fprintf('DUAL_CALIBRATION_EXPANDED_SHARED=ok\n');
pSpline = p;
[pCpu, cCpu, llCpu] = CPUmleFit_LM_MultiChannel(stack, 2, shared, ...
    int32(dualInput.iterations), coeff, dT, single(0), 1, zstarts);
assert(isequal(size(pCpu),size(p)) && isequal(size(cCpu),size(c)));
assert(all(isfinite(pCpu(:))) && all(isfinite(cCpu(:))) && all(isfinite(llCpu(:))));
fprintf('DUAL_CPU_SPLINE=ok\n');

sigma = single(1.5);
[p, c, ll] = GPUmleFit_LM_MultiChannel(stack(:,:,1,:), 1, shared(:,1), ...
    int32(30), sigma, dT(:,:,1), single(0), 1, single(0));
[pRef, cRef, llRef] = render_gpu_dll_bridge('dual', ...
    fullfile(dllRoot, 'GPUmleFit_LM_MultiChannel.dll'), stack(:,:,1,:), 1, ...
    shared(:,1), int32(30), sigma, dT(:,:,1), single(0), single(0));
assert(max(abs(p(:)-pRef(:))) < 1e-3);
assert(max(abs(c(:)-cRef(:))) < 1e-3);
assert(max(abs(ll(:)-llRef(:))) < 1e-3);
[pCpu, cCpu, llCpu] = CPUmleFit_LM_MultiChannel(stack(:,:,1,:), 1, shared(:,1), ...
    int32(30), sigma, dT(:,:,1), single(0), 1, single(0));
assert(isequal(size(pCpu),size(p)) && isequal(size(cCpu),size(c)));
assert(all(isfinite(pCpu(:))) && all(isfinite(cCpu(:))) && all(isfinite(llCpu(:))));
fprintf('DUAL_GAUSSIAN_MEX_DLL_MAX_DIFF=%.9g\n', max(abs(p(:)-pRef(:))));
oldDualFile = fullfile(traceRoot, 'dual', 'shared_dll_result.mat');
if isfile(oldDualFile)
    oldDual = load(oldDualFile, 'Psmap');
    fprintf('DUAL_SPLINE_NEW_OLD_GPU_MAX_DIFF=%.9g\n', ...
        max(abs(pSpline(:)-oldDual.Psmap(:))));
end
