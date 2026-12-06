% Reproduce the old MEX / shared DLL differences on captured identical ROIs.
% Set SMAP_TRACE_ROOT to the directory containing single/ and dual/ inputs.
traceRoot = getenv('SMAP_TRACE_ROOT');
assert(~isempty(traceRoot), 'SMAP_TRACE_ROOT is required.');
smapRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(fullfile(smapRoot, 'shared', 'mexfiles'));
setenv('PATH', [fullfile(smapRoot, 'fit3Dcspline', 'lib', 'dll') ...
    pathsep getenv('PATH')]);
dualLegacy = fullfile(traceRoot, 'dual', 'GPUmleFit_LM_MultiChannel_legacy.mexw64');
if ~isfile(dualLegacy)
    copyfile(fullfile(smapRoot, 'mex_backup_20261206', 'shared_mexfiles', ...
        'GPUmleFit_LM_MultiChannel.mexw64'), dualLegacy);
end
oldCudaRuntime = fullfile(traceRoot, 'dual', 'cudart64_101.dll');
if ~isfile(oldCudaRuntime)
    copyfile(fullfile(smapRoot, 'shared', 'mexfiles', 'cudart64_101.dll'), ...
        oldCudaRuntime);
end
globlocLegacy = fullfile(traceRoot, 'dual', ...
    'GPUmleFit_LM_MultiChannel_globloc.mexw64');
if ~isfile(globlocLegacy)
    copyfile(fullfile(smapRoot, 'mex_backup_20261206', ...
        'GPUmleFit_LM_MultiChannel.mexw64'), globlocLegacy);
end
globlocCudaRuntime = fullfile(traceRoot, 'dual', 'cudart64_110.dll');
if ~isfile(globlocCudaRuntime)
    copyfile(fullfile(smapRoot, 'fit3Dcspline', 'lib', 'dll', ...
        'cudart64_110.dll'), globlocCudaRuntime);
end
addpath(fullfile(traceRoot, 'dual'));

singleInput = load(fullfile(traceRoot, 'single', 'single_stages.mat'), ...
    'imstack', 'coeff');
stack = singleInput.imstack;
coeff = singleInput.coeff;
zstart = single(size(coeff, 3) / 2);
[oldSingle, ~, oldSingleLL] = GPUmleFit_LM_NoRestrict_legacy( ...
    stack, 5, 50, coeff, single(0), 1, zstart);
[newSingle, ~, newSingleLL] = GPUmleFit_LM_NoRestrict( ...
    stack, 5, 50, coeff, single(0), 1, zstart);
row = 2; % Captured frame-35, zero-based ROI 1.
roiSize = size(stack, 1);
lower = (roiSize-1)/2 - roiSize/4;
upper = (roiSize-1)/2 + roiSize/4;
fprintf('SINGLE_ROI_SIZE=%d XY_CLAMP=[%.9g,%.9g]\n', roiSize, lower, upper);
fprintf('SINGLE_OLD x=%.9g y=%.9g z=%.9g photons=%.9g iter=%.9g LL=%.9g\n', ...
    oldSingle(row,1), oldSingle(row,2), oldSingle(row,5), ...
    oldSingle(row,3), oldSingle(row,6), oldSingleLL(row));
fprintf('SINGLE_NEW x=%.9g y=%.9g z=%.9g photons=%.9g iter=%.9g LL=%.9g\n', ...
    newSingle(row,1), newSingle(row,2), newSingle(row,5), ...
    newSingle(row,3), newSingle(row,6), newSingleLL(row));
assert(oldSingle(row,1) > upper && oldSingle(row,2) < lower);
assert(abs(newSingle(row,1)-upper) < 1e-5 && ...
       abs(newSingle(row,2)-lower) < 1e-5);

dualInput = load(fullfile(traceRoot, 'dual', 'input.mat'), ...
    'stack', 'shared', 'coeff', 'shift', 'iterations', 'zstart');
stack = dualInput.stack;
nfits = size(stack, 3);
nchannels = size(stack, 4);
shared = repmat(int32(dualInput.shared(:)), [1 nfits]);
coeff = dualInput.coeff;
dT = zeros(5, nchannels*2, nfits, 'single');
dT(1:2, 1:nchannels, :) = dualInput.shift(1:2, :, :);
dT(:, nchannels+1:2*nchannels, :) = ...
    repmat(ones(5,nchannels,'single'), [1 1 nfits]);
zstarts = repmat(single(size(coeff,3)/2 + dualInput.zstart), [1 nfits]);
[oldDual, ~, oldDualLL] = GPUmleFit_LM_MultiChannel_legacy( ...
    stack, 2, shared, int32(dualInput.iterations), coeff, dT, 0, 1, zstarts);
[oldGlobloc, ~, oldGloblocLL] = GPUmleFit_LM_MultiChannel_globloc( ...
    stack, 2, shared, int32(dualInput.iterations), coeff, dT, 0, 1, zstarts);
[newDual, ~, newDualLL] = GPUmleFit_LM_MultiChannel( ...
    stack, 2, shared, int32(dualInput.iterations), coeff, dT, 0, 1, zstarts);
[eightDual, ~, ~] = GPUmleFit_LM_MultiChannel( ...
    stack, 2, shared, int32(8), coeff, dT, 0, 1, zstarts);
row = 2; % Captured frame-48, zero-based ROI 1.
fprintf('DUAL_OLD iter=%.9g phot1=%.9g phot2=%.9g LL=%.9g\n', ...
    oldDual(row,end), oldDual(row,4), oldDual(row,5), oldDualLL(row));
fprintf('DUAL_GLOBLOC_OLD iter=%.9g phot1=%.9g phot2=%.9g LL=%.9g\n', ...
    oldGlobloc(row,end), oldGlobloc(row,4), oldGlobloc(row,5), oldGloblocLL(row));
fprintf('DUAL_NEW iter=%.9g phot1=%.9g phot2=%.9g LL=%.9g\n', ...
    newDual(row,end), newDual(row,4), newDual(row,5), newDualLL(row));
fprintf('DUAL_NEW_EIGHT iter=%.9g phot1=%.9g phot2=%.9g\n', ...
    eightDual(row,end), eightDual(row,4), eightDual(row,5));
fprintf('DUAL_EIGHT_VS_OLD_MAX_PARAM_DIFF=%.9g\n', ...
    max(abs(eightDual(row,1:end-1)-oldDual(row,1:end-1))));
assert(oldDual(row,end) == 8 && newDual(row,end) == 9);
assert(max(abs(eightDual(row,1:end-1)-oldDual(row,1:end-1))) < 0.1);
