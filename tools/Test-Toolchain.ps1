param(
    [switch]$RequireWp81
)

$msbuild = Join-Path ${env:ProgramFiles(x86)} "MSBuild\14.0\Bin\MSBuild.exe"
$targets = Join-Path ${env:ProgramFiles(x86)} "MSBuild\Microsoft\WindowsPhone\v8.1\Microsoft.WindowsPhone.CSharp.targets"
$refs = Join-Path ${env:ProgramFiles(x86)} "Reference Assemblies\Microsoft\Framework\WindowsPhone\v8.1"
$appdeploy = Join-Path ${env:ProgramFiles(x86)} "Microsoft SDKs\Windows Phone\v8.1\Tools\AppDeploy\AppDeployCmd.exe"

$msbuildOk = Test-Path $msbuild
$wpOk = (Test-Path $targets) -and (Test-Path $refs) -and (Test-Path $appdeploy)

$kit = Join-Path ${env:ProgramFiles(x86)} "Windows Kits\10"
$kitBin = Join-Path $kit "bin"
$winAppDeploy = $null
$makeAppx = $null
if (Test-Path $kitBin) {
    $winAppDeploy = Get-ChildItem $kitBin -Recurse -Filter WinAppDeployCmd.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    $makeAppx = Get-ChildItem $kitBin -Recurse -Filter makeappx.exe -ErrorAction SilentlyContinue | Select-Object -First 1
}
$mobileExt = Test-Path (Join-Path $kit "Extension SDKs\WindowsMobile")
$uwpSdk = ($null -ne $winAppDeploy) -and ($null -ne $makeAppx) -and $mobileExt

# A UWP app also needs the XAML MSBuild targets and the UWP reference packages (Visual Studio).
$xamlTargets = Test-Path (Join-Path ${env:ProgramFiles(x86)} "MSBuild\Microsoft\WindowsXaml")
$uwpPackages = Test-Path (Join-Path ${env:ProgramFiles(x86)} "Microsoft SDKs\UWPNuGetPackages")
$uwpBuild = $xamlTargets -and $uwpPackages
$uwp = $uwpSdk -and $uwpBuild

Write-Output ("msbuild14=" + $(if ($msbuildOk) { "ready" } else { "missing" }))
Write-Output ("wp81=" + $(if ($wpOk) { "ready" } else { "missing" }))
Write-Output ("appdeploy=" + $(if (Test-Path $appdeploy) { "ready" } else { "missing" }))
Write-Output ("uwp-sdk=" + $(if ($uwpSdk) { "ready" } else { "missing" }))
Write-Output ("uwp-build=" + $(if ($uwpBuild) { "ready" } else { "missing" }))
Write-Output ("uwp=" + $(if ($uwp) { "ready" } else { "missing" }))
if ($winAppDeploy) { Write-Output ("winappdeploy=" + $winAppDeploy.FullName) }
Write-Output "defaultTarget=silverlight-xap"

if ($RequireWp81 -and -not ($msbuildOk -and $wpOk)) {
    exit 1
}
exit 0
