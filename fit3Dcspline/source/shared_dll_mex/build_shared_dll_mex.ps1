param(
    [string]$OutputDirectory = (Join-Path $env:TEMP 'smap_shared_dll_mex'),
    [string]$MatlabRoot = 'D:\Program Files\Polyspace\R2020b',
    [string]$WindowsSdkRoot = 'C:\Program Files\Microsoft Visual Studio\2022\Community\SDK\ScopeCppSDK\vc15\SDK'
)

$ErrorActionPreference = 'Stop'
$source = Join-Path $PSScriptRoot 'mex_dll_adapter.cpp'
$definition = Join-Path (Split-Path $PSScriptRoot -Parent) 'GPUmleFit_LM_SingleChannel\GPUmleFit_LM\matlab.def'
$cl = (Get-Command cl.exe -ErrorAction Stop).Source
$link = (Get-Command link.exe -ErrorAction Stop).Source
$vcRoot = Split-Path (Split-Path (Split-Path (Split-Path $cl -Parent) -Parent) -Parent) -Parent
$sdkInclude = Join-Path $WindowsSdkRoot 'include'
$sdkLib = Join-Path $WindowsSdkRoot 'lib'
New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null

$targets = @(
    @{ Name = 'GPUmleFit_LM_NoRestrict'; Cpu = 0; Dual = 0 },
    @{ Name = 'CPUmleFit_LM'; Cpu = 1; Dual = 0 },
    @{ Name = 'GPUmleFit_LM_MultiChannel'; Cpu = 0; Dual = 1 },
    @{ Name = 'CPUmleFit_LM_MultiChannel'; Cpu = 1; Dual = 1 }
)
foreach ($target in $targets) {
    $object = Join-Path $OutputDirectory ($target.Name + '.obj')
    $output = Join-Path $OutputDirectory ($target.Name + '.mexw64')
    & $cl /nologo /c /O2 /MD /EHsc /std:c++17 "/DMEX_CPU=$($target.Cpu)" "/DMEX_DUAL=$($target.Dual)" `
        "/I$(Join-Path $MatlabRoot 'extern\include')" `
        "/I$(Join-Path $vcRoot 'include')" `
        "/I$(Join-Path $sdkInclude 'um')" "/I$(Join-Path $sdkInclude 'shared')" "/I$(Join-Path $sdkInclude 'ucrt')" `
        "/Fo$object" $source
    if ($LASTEXITCODE -ne 0) { throw "Compilation failed: $($target.Name)" }
    & $link /nologo /DLL "/OUT:$output" "/DEF:$definition" `
        $object "/LIBPATH:$(Join-Path $MatlabRoot 'extern\lib\win64\microsoft')" `
        "/LIBPATH:$sdkLib" "/LIBPATH:$(Join-Path $vcRoot 'lib\x64')" `
        libmex.lib libmx.lib kernel32.lib
    if ($LASTEXITCODE -ne 0) { throw "Link failed: $($target.Name)" }
    Write-Output $output
}
