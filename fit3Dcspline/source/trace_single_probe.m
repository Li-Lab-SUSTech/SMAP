% Reuse the frame/ROI inputs exported by render/tests/matlab_single_stage_probe.m.
% Set SMAP_TRACE_DIR to the directory containing single_stages.mat and the
% independently named GPUmleFit_LM_NoRestrict_trace MEX.
traceDir = getenv('SMAP_TRACE_DIR');
assert(~isempty(traceDir), 'Set SMAP_TRACE_DIR before running this probe.');
load(fullfile(traceDir, 'single_stages.mat'), 'imstack', 'coeff', ...
    'Pgpu', 'CRLBgpu', 'LLgpu');
addpath(traceDir);
zstart = single(size(coeff, 3) / 2);
[Ptrace, CRLBtrace, LLtrace] = GPUmleFit_LM_NoRestrict_trace( ...
    imstack, 5, 50, coeff, 0, 1, zstart);
fprintf('SINGLE_TRACE_BASELINE P_maxdiff=%.9g C_maxdiff=%.9g L_maxdiff=%.9g\n', ...
    max(abs(Ptrace(:)-Pgpu(:))), max(abs(CRLBtrace(:)-CRLBgpu(:))), ...
    max(abs(LLtrace(:)-LLgpu(:))));
disp('SINGLE_TRACE_ROW2_BASELINE'); disp(Pgpu(2, :));
disp('SINGLE_TRACE_ROW2_DEBUG'); disp(Ptrace(2, :));
assert(max(abs(Ptrace(2, [1 2 5])-Pgpu(2, [1 2 5]))) < 1e-4, ...
    'The trace MEX no longer reproduces the existing MEX x/y/z.');
assert(abs(Ptrace(2, 3)-Pgpu(2, 3)) < 2, ...
    'The trace MEX no longer reproduces the existing MEX photon count.');
save(fullfile(traceDir, 'single_trace_result.mat'), 'Ptrace', 'CRLBtrace', 'LLtrace');
