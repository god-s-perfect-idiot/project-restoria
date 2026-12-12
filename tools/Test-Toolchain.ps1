param(
    [switch]$RequireWp81
)

$msbuild = Join-Path ${env:ProgramFiles(x86)} "MSBuild\14.0\Bin\MSBuild.exe"
$targets = Join-Path ${env:ProgramFiles(x86)} "MSBuild\Microsoft\WindowsPhone\v8.1\Microsoft.WindowsPhone.CSharp.targets"
$refs = Join-Path ${env:ProgramFiles(x86)} "Reference Assemblies\Microsoft\Framework\WindowsPhone\v8.1"
$appdeploy = Join-Path ${env:ProgramFiles(x86)} "Microsoft SDKs\Windows Phone\v8.1\Tools\AppDeploy\AppDeployCmd.exe"

$msbuildOk = Test-Path $msbuild
$wpOk = (Test-Path $targets) -and (Test-Path $refs) -and (Test-Path $appdeploy)

$uwp = $false
$kitBin = Join-Path ${env:ProgramFiles(x86)} "Windows Kits\10\bin"
if (Test-Path $kitBin) {
    $found = Get-ChildItem $kitBin -Recurse -Filter WinAppDeployCmd.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { $uwp = $true }
}

Write-Output ("msbuild14=" + $(if ($msbuildOk) { "ready" } else { "missing" }))
Write-Output ("wp81=" + $(if ($wpOk) { "ready" } else { "missing" }))
Write-Output ("appdeploy=" + $(if (Test-Path $appdeploy) { "ready" } else { "missing" }))
Write-Output ("uwp=" + $(if ($uwp) { "ready" } else { "missing" }))
Write-Output "defaultTarget=silverlight-xap"

if ($RequireWp81 -and -not ($msbuildOk -and $wpOk)) {
    exit 1
}
exit 0
