param(
    [ValidateSet('single', 'dual')][string]$Mode = 'single',
    [ValidateRange(0, 1000000)][int]$FitIndex = 1,
    [switch]$NoTrace,
    [switch]$NoRestrict,
    [string]$OutputDirectory = (Join-Path $env:TEMP 'smap_mex_trace'),
    [string]$CudaRoot = 'C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v11.8',
    [string]$MatlabRoot = 'D:\Program Files\Polyspace\R2020b',
    [string]$WindowsSdkRoot = 'C:\Program Files\Microsoft Visual Studio\2022\Community\SDK\ScopeCppSDK\vc15\SDK'
)

$ErrorActionPreference = 'Stop'
$sourceRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
if ($Mode -eq 'single') {
    $solution = Join-Path $sourceRoot 'GPUmleFit_LM_SingleChannel'
    $project = Join-Path $solution 'GPUmleFit_LM'
    $name = 'GPUmleFit_LM_NoRestrict_trace'
} else {
    $solution = Join-Path $sourceRoot 'GPUmleFit_LM_MultiChannel\GPUmleFit_LM_Globalfit'
    $project = Join-Path $solution 'GPUmleFit_LM'
    $name = 'GPUmleFit_LM_MultiChannel_trace'
}
$build = Join-Path $OutputDirectory $Mode
if ($NoTrace) { $name = $name -replace '_trace$', '_source' }
New-Item -ItemType Directory -Path $build -Force | Out-Null
$nvcc = Join-Path $CudaRoot 'bin\nvcc.exe'
$cl = (Get-Command cl.exe -ErrorAction Stop).Source
$link = (Get-Command link.exe -ErrorAction Stop).Source
$vcRoot = Split-Path (Split-Path (Split-Path (Split-Path $cl -Parent) -Parent) -Parent) -Parent
$sdkInclude = Join-Path $WindowsSdkRoot 'include'
$sdkLib = Join-Path $WindowsSdkRoot 'lib'
if (-not (Test-Path (Join-Path $sdkInclude 'um\Windows.h'))) {
    throw "Windows SDK headers not found: $sdkInclude"
}
$includes = @("-I$project", "-I$(Join-Path $solution 'Lib')",
              "-I$(Join-Path $MatlabRoot 'extern\include')")
$traceDefines = @()
if (-not $NoTrace) { $traceDefines += "-DSMAP_MLS_TRACE_FIT=$FitIndex" }
if ($Mode -eq 'single' -and $NoRestrict) { $traceDefines += '-DSMAP_MLS_NO_RESTRICT' }
$objects = @()
foreach ($sourceName in @('GPUmleFit_LM_EMCCD.cu', 'GPUmleFit_LM_sCMOS.cu', 'wrapper.cu')) {
    $obj = Join-Path $build ([IO.Path]::GetFileNameWithoutExtension($sourceName) + '.obj')
    & $nvcc -c -O2 -arch=sm_61 -allow-unsupported-compiler `
        -D_ALLOW_COMPILER_AND_STL_VERSION_MISMATCH -Xcompiler /MD `
        @traceDefines @includes `
        -o $obj (Join-Path $project $sourceName)
    if ($LASTEXITCODE -ne 0) { throw "nvcc failed: $sourceName" }
    $objects += $obj
}
$mexObj = Join-Path $build 'mexFunction.obj'
& $cl /nologo /c /O2 /MD /EHsc `
    "/I$(Join-Path $MatlabRoot 'extern\include')" `
    "/I$(Join-Path $CudaRoot 'include')" `
    "/I$(Join-Path $vcRoot 'include')" `
    "/I$(Join-Path $sdkInclude 'um')" "/I$(Join-Path $sdkInclude 'shared')" "/I$(Join-Path $sdkInclude 'ucrt')" `
    "/I$project" "/I$(Join-Path $solution 'Lib')" `
    "/Fo$mexObj" (Join-Path $project 'mexFunction.cpp')
if ($LASTEXITCODE -ne 0) { throw 'cl failed: mexFunction.cpp' }
$objects += $mexObj
$target = Join-Path $build "$name.mexw64"
$matlabLib = Join-Path $MatlabRoot 'extern\lib\win64\microsoft'
$cudaLib = Join-Path $CudaRoot 'lib\x64'
& $link /nologo /DLL "/OUT:$target" "/DEF:$(Join-Path $project 'matlab.def')" `
    @objects "/LIBPATH:$matlabLib" "/LIBPATH:$cudaLib" "/LIBPATH:$sdkLib" `
    "/LIBPATH:$(Join-Path $vcRoot 'lib\x64')" `
    libmex.lib libmat.lib libmx.lib cudart.lib
if ($LASTEXITCODE -ne 0) { throw 'link failed' }
Write-Output $target
