# Installs a XAP on the phone. A thin wrapper over `wdb install`, so there is one deploy path.
# usb: AppDeployCmd only. mtp: copy to the phone's Documents folder only.
# auto: usb, then mtp. auto skips usb while the phone's Wi-Fi is on (AppDeployCmd times out; airplane mode fixes it).
param(
    [Parameter(Mandatory = $true)]
    [string]$Xap,
    [ValidateSet("auto", "usb", "mtp")]
    [string]$Method = "auto",
    [int]$TimeoutSeconds = 40,
    # Poll Device Portal until the app appears in the phone's package list.
    [switch]$Wait,
    [string]$Serial = $env:WDB_SERIAL
)

$ErrorActionPreference = "Stop"

if (!(Test-Path $Xap)) {
    [Console]::Error.WriteLine("Missing XAP: $Xap")
    exit 1
}

$wdbArgs = @{ Method = $Method; TimeoutSec = $TimeoutSeconds; Wait = $Wait }
if ($Serial) { $wdbArgs.Serial = $Serial }
& (Join-Path $PSScriptRoot "wdb.ps1") install (Resolve-Path $Xap).Path @wdbArgs
exit $LASTEXITCODE
