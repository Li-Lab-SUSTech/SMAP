param(
    [Parameter(Mandatory)][string]$OutputDirectory,
    [string]$CudaRoot = 'C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v11.8',
    [string]$MatlabRoot = 'D:\Program Files\Polyspace\R2020b',
    [string]$WindowsSdkRoot = 'C:\Program Files\Microsoft Visual Studio\2022\Community\SDK\ScopeCppSDK\vc15\SDK'
)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
foreach ($mode in @('single', 'dual')) {
    & (Join-Path $root 'build_trace_mex.ps1') -Mode $mode -NoTrace `
        -OutputDirectory $OutputDirectory -CudaRoot $CudaRoot `
        -MatlabRoot $MatlabRoot -WindowsSdkRoot $WindowsSdkRoot
    if ($LASTEXITCODE -ne 0) { throw "GPU MEX build failed: $mode" }
}
$cl = (Get-Command cl.exe -ErrorAction Stop).Source
$link = (Get-Command link.exe -ErrorAction Stop).Source
$vcRoot = Split-Path (Split-Path (Split-Path (Split-Path $cl -Parent) -Parent) -Parent) -Parent
foreach ($mode in @('single', 'dual')) {
    $project = if ($mode -eq 'single') {
        Join-Path $root 'GPUmleFit_LM_SingleChannel\CPUmleFit_LM'
    } else {
        Join-Path $root 'GPUmleFit_LM_MultiChannel\GPUmleFit_LM_Globalfit\CPUmleFit_LM'
    }
    $out = Join-Path $OutputDirectory $mode
    New-Item -ItemType Directory -Force -Path $out | Out-Null
    $objects = @()
    foreach ($name in @('CPUgaussLib.cpp', 'CPUmleFit_LM.cpp', 'CPUsplineLib.cpp', 'mexFunction.cpp')) {
        $object = Join-Path $out ("cpu_" + [IO.Path]::GetFileNameWithoutExtension($name) + '.obj')
        & $cl /nologo /c /O2 /MD /EHsc `
            "/I$(Join-Path $MatlabRoot 'extern\include')" `
            "/I$(Join-Path $vcRoot 'include')" `
            "/I$(Join-Path $WindowsSdkRoot 'include\um')" `
            "/I$(Join-Path $WindowsSdkRoot 'include\shared')" `
            "/I$(Join-Path $WindowsSdkRoot 'include\ucrt')" `
            "/I$project" "/Fo$object" (Join-Path $project $name)
        if ($LASTEXITCODE -ne 0) { throw "CPU MEX compilation failed: $mode/$name" }
        $objects += $object
    }
    $target = Join-Path $out 'CPUmleFit_LM_source.mexw64'
    & $link /nologo /DLL "/OUT:$target" "/DEF:$(Join-Path $project 'matlab.def')" `
        @objects "/LIBPATH:$(Join-Path $MatlabRoot 'extern\lib\win64\microsoft')" `
        "/LIBPATH:$(Join-Path $WindowsSdkRoot 'lib')" `
        "/LIBPATH:$(Join-Path $vcRoot 'lib\x64')" `
        libmex.lib libmat.lib libmx.lib kernel32.lib
    if ($LASTEXITCODE -ne 0) { throw "CPU MEX linking failed: $mode" }
    Write-Output $target
}
