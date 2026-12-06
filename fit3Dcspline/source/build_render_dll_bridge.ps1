param(
    [string]$OutputDirectory = (Join-Path $env:TEMP 'smap_mex_trace\bridge'),
    [string]$MatlabRoot = 'D:\Program Files\Polyspace\R2020b',
    [string]$WindowsSdkRoot = 'C:\Program Files\Microsoft Visual Studio\2022\Community\SDK\ScopeCppSDK\vc15\SDK'
)

$ErrorActionPreference = 'Stop'
$sourceRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$cl = (Get-Command cl.exe -ErrorAction Stop).Source
$link = (Get-Command link.exe -ErrorAction Stop).Source
$vcRoot = Split-Path (Split-Path (Split-Path (Split-Path $cl -Parent) -Parent) -Parent) -Parent
$sdkInclude = Join-Path $WindowsSdkRoot 'include'
$sdkLib = Join-Path $WindowsSdkRoot 'lib'
New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
$object = Join-Path $OutputDirectory 'render_gpu_dll_bridge.obj'
$target = Join-Path $OutputDirectory 'render_gpu_dll_bridge.mexw64'
& $cl /nologo /c /O2 /MD /EHsc `
    "/I$(Join-Path $MatlabRoot 'extern\include')" `
    "/I$(Join-Path $vcRoot 'include')" `
    "/I$(Join-Path $sdkInclude 'um')" "/I$(Join-Path $sdkInclude 'shared')" "/I$(Join-Path $sdkInclude 'ucrt')" `
    "/Fo$object" (Join-Path $sourceRoot 'render_gpu_dll_bridge.cpp')
if ($LASTEXITCODE -ne 0) { throw 'cl failed' }
& $link /nologo /DLL "/OUT:$target" `
    "/DEF:$(Join-Path $sourceRoot 'GPUmleFit_LM_SingleChannel\GPUmleFit_LM\matlab.def')" `
    $object "/LIBPATH:$(Join-Path $MatlabRoot 'extern\lib\win64\microsoft')" `
    "/LIBPATH:$sdkLib" "/LIBPATH:$(Join-Path $vcRoot 'lib\x64')" `
    libmex.lib libmx.lib kernel32.lib
if ($LASTEXITCODE -ne 0) { throw 'link failed' }
Write-Output $target
