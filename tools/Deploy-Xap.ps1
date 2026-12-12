param(
    [Parameter(Mandatory = $true)]
    [string]$Xap
)

$ErrorActionPreference = "Stop"

if (!(Test-Path $Xap)) {
    [Console]::Error.WriteLine("Missing XAP: $Xap")
    exit 1
}

$cmd = Join-Path ${env:ProgramFiles(x86)} "Microsoft SDKs\Windows Phone\v8.1\Tools\AppDeploy\AppDeployCmd.exe"
if (!(Test-Path $cmd)) {
    [Console]::Error.WriteLine("AppDeployCmd not found: $cmd")
    exit 1
}

# USB device, screen unlocked. A locked screen fails with 0x8973180F.
& $cmd /installlaunch (Resolve-Path $Xap).Path /targetdevice:de
exit $LASTEXITCODE
