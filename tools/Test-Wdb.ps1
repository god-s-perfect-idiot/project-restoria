# Tests the wdb device layer. Offline by default (fixtures, no phone needed).
# -Live also talks to the attached phone: read-only, plus a launch/stop of an inbox app if -Launch is given.
param(
    [switch]$Live,
    [string]$Serial,
    [string]$Launch
)

$ErrorActionPreference = "Stop"
$here = $PSScriptRoot
Import-Module (Join-Path $here "Wdb.psm1") -Force -DisableNameChecking
$fx = Join-Path $here "fixtures\wdb"
$cli = Join-Path $here "wdb.ps1"
$script:failures = 0

function Check([string]$Name, [bool]$Ok, [string]$Detail = "") {
    if ($Ok) { Write-Output "ok   $Name" }
    else {
        $script:failures++
        Write-Output "FAIL $Name $Detail"
    }
}

function Throws([scriptblock]$Block, [string]$Id) {
    try { & $Block | Out-Null; return $false }
    catch { return ($_.FullyQualifiedErrorId -like "$Id*") }
}

# ---- parsers ----
$list = @(ConvertFrom-WdbDeployList -Lines (Get-Content (Join-Path $fx "deploy-devices.txt")))
Check "deploy-list count" ($list.Count -eq 2) "got $($list.Count)"
Check "deploy-list usb row" ($list[0].Address -eq "127.0.0.1" -and $list[0].Guid -eq "00000015-bc7a-01a4-0000-000000000000" -and $list[0].Name -eq "Lumia 950 (RM-1104)")
Check "deploy-list network row" ($list[1].Address -eq "192.0.2.20" -and $list[1].Name -eq "Lumia 640 XL")
Check "deploy-list ignores noise" (@(ConvertFrom-WdbDeployList -Lines @("Discovering devices...", "Done.")).Count -eq 0)

# ---- state table ----
$cases = @(
    @{ Usb = $true; Status = "OK"; Listed = $true; Portal = 200; Want = "device" },
    @{ Usb = $true; Status = "OK"; Listed = $true; Portal = 401; Want = "unauthorized" },
    @{ Usb = $true; Status = "OK"; Listed = $true; Portal = 0; Want = "no-portal" },
    @{ Usb = $true; Status = "OK"; Listed = $false; Portal = 0; Want = "usb-only" },
    @{ Usb = $true; Status = "Error"; Listed = $false; Portal = 0; Want = "offline" },
    @{ Usb = $false; Status = "OK"; Listed = $true; Portal = 200; Want = "device" },
    @{ Usb = $false; Status = "OK"; Listed = $false; Portal = 0; Want = "absent" }
)
foreach ($c in $cases) {
    $got = (Resolve-WdbState -UsbPresent $c.Usb -UsbStatus $c.Status -Listed $c.Listed -PortalStatus $c.Portal).State
    Check "state usb=$($c.Usb)/$($c.Status) listed=$($c.Listed) portal=$($c.Portal) -> $($c.Want)" ($got -eq $c.Want) "got $got"
}
Check "non-device states explain the fix" ((Resolve-WdbState -UsbPresent $true -Listed $false -PortalStatus 0).Hint.Length -gt 20)

# ---- portal payloads ----
$portal = Get-Content (Join-Path $fx "portal.json") -Raw | ConvertFrom-Json
$pk = @(ConvertTo-WdbPackage -Payload $portal.packages)
Check "packages parsed" ($pk.Count -eq 3)
Check "package version" ($pk[1].Version -eq "1.2.3.4") "got $($pk[1].Version)"
Check "package xap flag" ($pk[0].IsXap -and -not $pk[2].IsXap)
Check "package product id is family name" ($pk[1].ProductId -eq "aaaaaaaa-1111-2222-3333-444444444444")
Check "package user filter" (@($pk | Where-Object { $_.CanUninstall }).Count -eq 2)
Check "packages empty payload" (@(ConvertTo-WdbPackage -Payload $null).Count -eq 0)

$info = ConvertTo-WdbInfo -Os $portal.os -Family $portal.family -Battery $portal.battery -Perf $portal.perf -Net $portal.net
Check "info build" ($info.OsBuild -eq "15254.603") "got $($info.OsBuild)"
Check "info release" ($info.OsRelease -eq "1709") "got $($info.OsRelease)"
Check "info arch" ($info.Arch -eq "arm") "got $($info.Arch)"
Check "info battery" ($info.BatteryPercent -eq 25 -and $info.Charging -eq $true)
Check "info ram and gpu" ($info.RamMB -eq 3072 -and $info.Gpu -eq "Qualcomm Adreno 430")
Check "info wifi skips loopback" ($info.WifiAddress -eq "192.0.2.8" -and $info.WifiMac -eq "00-00-5e-00-53-01")
$empty = ConvertTo-WdbInfo -Os $null -Family $null -Battery $null -Perf $null -Net $null
Check "info tolerates missing payloads" ($empty.OsBuild -eq "" -and $null -eq $empty.BatteryPercent)

# ---- xap manifest ----
Add-Type -AssemblyName System.IO.Compression.FileSystem
$tmp = Join-Path $env:TEMP ("wdb-test-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tmp | Out-Null
try {
    $good = Join-Path $tmp "good.xap"
    $zip = [System.IO.Compression.ZipFile]::Open($good, "Create")
    $entry = $zip.CreateEntry("WMAppManifest.xml")
    $w = New-Object System.IO.StreamWriter($entry.Open())
    $w.Write('<Deployment xmlns="http://schemas.microsoft.com/windowsphone/2012/deployment" AppPlatformVersion="8.0"><App ProductID="{AAAAAAAA-1111-2222-3333-444444444444}" Title="Fixture" Version="1.2.3.4" /></Deployment>')
    $w.Dispose(); $zip.Dispose()
    $m = Get-WdbXapManifest -Path $good
    Check "xap product id normalised" ($m.ProductId -eq "aaaaaaaa-1111-2222-3333-444444444444") "got $($m.ProductId)"
    Check "xap title and version" ($m.Title -eq "Fixture" -and $m.Version -eq "1.2.3.4")

    $bad = Join-Path $tmp "bad.xap"
    $zip = [System.IO.Compression.ZipFile]::Open($bad, "Create")
    [void]$zip.CreateEntry("readme.txt")
    $zip.Dispose()
    Check "xap without manifest is rejected" (Throws { Get-WdbXapManifest -Path $bad } "Wdb.BadXap")
    Check "install rejects missing file" (Throws { Install-WdbXap -Xap (Join-Path $tmp "none.xap") } "Wdb.BadXap")
}
finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }

# ---- device selection ----
function Dev($serial, $model, $state) {
    [pscustomobject]@{ Serial = $serial; Guid = "guid-$serial"; Model = $model; State = $state; Hint = "hint"; Transport = "usb" }
}
$one = Dev "AAAA1111" "Lumia 950 (RM-1104)" "device"
$two = Dev "BBBB2222" "Lumia 640 XL" "usb-only"
Check "select: none -> NoDevice" (Throws { Select-WdbDevice -Devices @() } "Wdb.NoDevice")
Check "select: single device" ((Select-WdbDevice -Devices @($one)).Serial -eq "AAAA1111")
Check "select: two devices -> Ambiguous" (Throws { Select-WdbDevice -Devices @($one, $two) } "Wdb.Ambiguous")
Check "select: serial prefix" ((Select-WdbDevice -Serial "bbbb" -Devices @($one, $two)).Serial -eq "BBBB2222")
Check "select: model text" ((Select-WdbDevice -Serial "640" -Devices @($one, $two)).Serial -eq "BBBB2222")
Check "select: unknown serial -> NoDevice" (Throws { Select-WdbDevice -Serial "zzzz" -Devices @($one, $two) } "Wdb.NoDevice")
Check "select: not ready -> NotReady" (Throws { Select-WdbDevice -Devices @($two) -RequireReady } "Wdb.NotReady")
Check "select: ready passes RequireReady" ((Select-WdbDevice -Devices @($one) -RequireReady).State -eq "device")

# ---- CLI contract ----
& $cli help *> $null
Check "cli help exits 0" ($LASTEXITCODE -eq 0)
& $cli nonsense *> $null
Check "cli unknown command exits 2" ($LASTEXITCODE -eq 2)
& $cli install *> $null
Check "cli install without xap exits 2" ($LASTEXITCODE -eq 2)

# ---- live ----
if ($Live) {
    Write-Output "-- live --"
    $devices = @(Get-WdbDevice)
    Check "live: a device is attached" ($devices.Count -ge 1)
    $d = Select-WdbDevice -Serial $Serial -Devices $devices
    Check "live: state is device" ($d.State -eq "device") "state=$($d.State). $($d.Hint)"
    if ($d.State -eq "device") {
        $i = Get-WdbDeviceInfo -Serial $d.Serial -Full
        Check "live: info has OS build" ($i.OsBuild -match '^\d+\.\d+$') "got '$($i.OsBuild)'"
        Check "live: info has battery" ($null -ne $i.BatteryPercent)
        Check "live: info has RAM" ($i.RamMB -gt 0)
        Check "live: info lists packages" ($i.PackageCount -gt 0)
        Check "live: storage via MTP" (@($i.Storage).Count -ge 1 -and $i.Storage[0].TotalBytes -gt 0)
        Check "live: packages mark XAP" (@(Get-WdbPackage -Serial $d.Serial -All | Where-Object { $_.IsXap }).Count -gt 0)
        & $cli get-state -Serial $d.Serial *> $null
        Check "live: cli get-state exits 0" ($LASTEXITCODE -eq 0)
        $j = (& $cli devices -Json | Out-String) | ConvertFrom-Json
        Check "live: cli devices -Json parses" (@($j).Count -ge 1 -and @($j)[0].State -eq "device")
        if ($Launch) {
            $s = Start-WdbApp -Name $Launch -Serial $d.Serial
            Start-Sleep -Seconds 2
            $t = Stop-WdbApp -Name $Launch -Serial $d.Serial
            Check "live: launch and stop $($s.Name)" ($s.FullName -eq $t.FullName)
        }
    }
}

if ($script:failures -gt 0) {
    [Console]::Error.WriteLine("wdb tests failed: $script:failures")
    exit 1
}
Write-Output "wdb-ok"
exit 0
