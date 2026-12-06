% Compare the SMAP source MEX and DLL_Source build with the same spline ROI.
traceRoot = getenv('SMAP_TRACE_ROOT');
assert(~isempty(traceRoot), 'Set SMAP_TRACE_ROOT to the captured input folder.');
buildRoot = fullfile(traceRoot, 'runtime_switch');
addpath(fullfile(buildRoot, 'single'));
addpath(fullfile(traceRoot, 'bridge'));
smapRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(fullfile(smapRoot, 'shared', 'mexfiles'));
setenv('PATH', [fullfile(smapRoot, 'fit3Dcspline', 'lib', 'dll') ...
    pathsep getenv('PATH')]);
load(fullfile(traceRoot, 'single', 'single_stages.mat'), 'imstack', 'coeff');
oldSetting = getenv('MLS_SPLINE_NO_RESTRICT');
restoreSetting = onCleanup(@() setenv('MLS_SPLINE_NO_RESTRICT', oldSetting));
zstart = single(size(coeff, 3)/2);
dllPath = fullfile(buildRoot, 'dll', 'GPUmleFit_LM.dll');

for noRestrict = 0:1
    setenv('MLS_SPLINE_NO_RESTRICT', num2str(noRestrict));
    [Pmex, Cmex, Lmex] = GPUmleFit_LM_NoRestrict_source( ...
        imstack, 5, 50, coeff, single(0), 1, zstart);
    [Pdll, Cdll, Ldll] = render_gpu_dll_bridge('single', ...
        dllPath, imstack, 5, 50, coeff, single(0), zstart);
    [Pformal, ~, ~] = GPUmleFit_LM_NoRestrict( ...
        imstack, 5, 50, coeff, single(0), 1, zstart);
    row = 2;
    fprintf('NO_RESTRICT=%d MEX_ROW2=', noRestrict);
    fprintf(' %.9g', Pmex(row, :)); fprintf('\n');
    fprintf('NO_RESTRICT=%d DLL_ROW2=', noRestrict);
    fprintf(' %.9g', Pdll(row, :)); fprintf('\n');
    fprintf('NO_RESTRICT=%d FORMAL_ROW2=', noRestrict);
    fprintf(' %.9g', Pformal(row, :)); fprintf('\n');
    fprintf('NO_RESTRICT=%d MAX_DIFF P=%.9g C=%.9g L=%.9g\n', ...
        noRestrict, max(abs(Pmex(:)-Pdll(:))), ...
        max(abs(Cmex(:)-Cdll(:))), max(abs(Lmex(:)-Ldll(:))));
    if noRestrict == 0
        assert(abs(Pmex(row,1)-9.25) < 1e-4 && ...
            abs(Pmex(row,2)-2.75) < 1e-4);
    else
        assert(Pmex(row,1) > 9.25 && Pmex(row,2) < 2.75);
    end
    assert(max(abs(Pmex(row,1:2)-Pdll(row,1:2))) < 0.01);
    assert(isequaln(Pformal, Pdll), ...
        'The deployed SMAP MEX and the DLL_Source build differ.');
end
