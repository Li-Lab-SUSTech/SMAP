# GPU MEX Spline trace

`GPUmleFit_LM_EMCCD.cu` in both fitter projects can print one zero-based ROI's
iteration state when built with `SMAP_MLS_TRACE_FIT`. The log includes the
parameter vector, objective (`err`), previous objective, damping (`lambda`),
gradient and Hessian diagonal. The unmodified build emits no trace.
For the dual spline fitter, `SMAP_DUAL_STOP` also prints the signed and
absolute relative objective change, the tolerance, and the convergence
decision for the selected ROI immediately before the stop check.

The existing single-channel binary is named `GPUmleFit_LM_NoRestrict`.
The source file normally clamps spline x and y to the ROI center range.
Set `MLS_SPLINE_NO_RESTRICT=1` in the MATLAB process to disable the four
x/y clamp statements at runtime; unset it or set it to `0` for the default.
The diagnostic build can also use `-NoRestrict` to define the original
compile-time `SMAP_MLS_NO_RESTRICT` override. Without either switch, frame 35
ROI 1 ends at `(9.25, 2.75)`; with no restriction, it ends near
`(12.1786, -4.9620)`.

## Reproduce on this machine

From `E:\LiLab\Git\SMAP-MLS-Debug` in PowerShell:

```powershell
.\fit3Dcspline\source\build_trace_mex.ps1 -Mode single -FitIndex 1 -NoRestrict
.\fit3Dcspline\source\build_trace_mex.ps1 -Mode single -NoTrace
.\fit3Dcspline\source\build_trace_mex.ps1 -Mode dual -FitIndex 1
.\fit3Dcspline\source\build_trace_mex.ps1 -Mode dual -NoTrace
```

The script writes separately named MEX files under `%TEMP%\smap_mex_trace`.
It does not replace the MEX files used by SMAP. The default `sm_61` target
matches this machine's Quadro P620. The script uses CUDA 11.8, MATLAB R2020b,
MSVC and Visual Studio's ScopeCppSDK headers and libraries.

For single-channel frame 35, export the ROI inputs and compare:

```powershell
$env:RENDER_SINGLE_PROBE_DIR = Join-Path $env:TEMP 'smap_mex_trace\single'
$env:RENDER_SINGLE_PROBE_FRAME = '35'
& 'D:\Program Files\Polyspace\R2020b\bin\matlab.exe' -batch "run('E:/LiLab/Git/render/tests/matlab_single_stage_probe.m')"
$env:SMAP_TRACE_DIR = $env:RENDER_SINGLE_PROBE_DIR
& 'D:\Program Files\Polyspace\R2020b\bin\matlab.exe' -batch "run('E:/LiLab/Git/SMAP-MLS-Debug/fit3Dcspline/source/trace_single_probe.m')"
```

For dual-channel frame 48, export the actual render/SMAP workflow inputs and
compare the MEX results:

```powershell
$env:RENDER_MATLAB_PARITY = '1'
$env:SMAP_TRACE_DUAL_INPUT = Join-Path $env:TEMP 'smap_mex_trace\dual\input.mat'
Push-Location E:\LiLab\Git\render
& 'C:\Users\sheng\AppData\Local\pypoetry\Cache\virtualenvs\render-LGLvuGnl-py3.10\Scripts\python.exe' -m unittest tests.test_smap_dual_stage_parity.SmapDualStageParityTest.test_frame_48_native_fitter
Pop-Location
$env:SMAP_TRACE_DUAL_DIR = Join-Path $env:TEMP 'smap_mex_trace\dual'
& 'D:\Program Files\Polyspace\R2020b\bin\matlab.exe' -batch "run('E:/LiLab/Git/SMAP-MLS-Debug/fit3Dcspline/source/trace_dual_probe.m')"
```

## Observations from the local run

- Single frame 35, zero-based ROI 1: the NoRestrict trace ends at
  `x=12.1786366, y=-4.96205139, z=9.23678493, phot=264007.188` after
  43 iterations. The existing MEX agrees in x/y/z; photon count differs by
  about 1 out of 264000. The CPU MEX stays at the x/y clamp boundary and
  reaches 50 iterations.
- Dual frame 48, zero-based ROI 1: the current MEX stops at iteration 8.
  The rebuilt CUDA 11.8 MEX stops at iteration 9, both with and without trace
  logging. Forcing the rebuilt MEX to return after 8 iterations reproduces
  the current MEX's parameters (largest difference among x/y/z/photon/
  background: 0.0254 photon). The rebuilt iteration 8 has `err=92436.7578`
  and `oldErr=92436.6562`; their relative difference is approximately
  `1.10e-6`, close to `TOLERANCE=1e-6` at the convergence check in the CUDA
  kernel. The existing MEX reports CUDA runtime 10.1, while the rebuilt MEX
  uses CUDA 11.8. That toolchain difference may change the floating point
  result at the threshold. The existing binary has no internal trace, so its
  exact iteration-8 error value is still unknown.

These observations locate the dual discrepancy at the iteration-8 convergence
decision; they do not establish that the original binary was built from this
exact source revision or that CUDA version alone caused the rounding change.

With the added stop-decision log, the rebuilt source reports for zero-based
ROI 1: at iteration 8, `absRelative=1.09872417e-6` and `converged=0`;
at iteration 9, `absRelative=8.45172536e-8` and `converged=1`. The
threshold is `9.99999997e-7` as represented in float. On the captured input,
the logged rebuild, the rebuild without logging, and the current shared-DLL
MEX have identical parameters, CRLB and likelihood outputs. The legacy MEX
stops at iteration 8; limiting the rebuilt MEX to 8 iterations gives a
maximum parameter difference of `0.025390625` for this ROI. The probe log is
`F:\TEMP\sfzhang\smap_mex_trace\dual\stop_trace_run.log` on this machine.
Adding logging to the checked-in source cannot reveal the internal values of
the already compiled legacy MEX. Its matching source revision, compiler
options and CUDA toolkit are needed for a definitive root-cause attribution.

## Source-only comparison with DLL_Source

`probe_dual_source_vs_dll.m` uses a MEX rebuilt from SMAP's checked-in dual
CUDA source and a DLL rebuilt from `DLL_Source` with the same CUDA 11.8/MSVC
toolchain. On the captured frame-48 input, all parameter, CRLB, and likelihood
array elements match exactly. Both return iteration 9 for ROI 1. The source
differences include `floor`/`floorf`, `abs`/`fabs`, block size 64/256,
maximum channel capacity 2/10, and a `max(1e-9, temp)` floor on DLL_Source's
spline model. None produces an output difference for this captured input.
This comparison is independent of the old precompiled MEX binary.

## Calling render's installed GPU DLL from MATLAB

`build_render_dll_bridge.ps1` builds `render_gpu_dll_bridge.mexw64` in
`%TEMP%\smap_mex_trace\bridge`. It does not replace either production MEX.
The bridge uses `LoadLibrary` to call the same
`render\lib\dll\GPUmleFit_LM.dll` and
`GPUmleFit_LM_MultiChannel.dll` that Python uses. Set `SMAP_TRACE_ROOT` to the
captured trace folder and run `probe_shared_render_dll.m` in MATLAB. The
Python test `tests.test_shared_render_gpu_dll_bridge` invokes this probe and
compares all returned parameters, CRLB values and likelihoods with render's
own Python wrappers on the same inputs.

On the captured single frame-35 ROI 1, the shared DLL returned
`(x,y,phot,z)=(9.25,2.75,227926.188,0.078268)`, close to the CPU MEX.
The existing SMAP `NoRestrict` GPU MEX returned
`(12.178617,-4.962044,264006.156,9.236764)`. The photon difference is
about 36080. On dual frame-48 ROI 1, the shared DLL returned first and
second channel photons `(25586.965,14581.504)`; the existing SMAP GPU MEX
returned `(25705.160,14225.953)`. MATLAB and Python calls to the shared DLL
agree within 0.001 for all returned values in the automated test. This
directly confirms different numerical results from the two GPU binaries on
identical inputs. It does not identify the old SMAP binary's exact source or
compiler options.
