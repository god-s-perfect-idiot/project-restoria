# wdb: Windows Debug Bridge. An adb-style CLI for Windows Phone / Windows 10 Mobile.
# Run: .\tools\wdb.ps1 <command> [target] [options]    Help: .\tools\wdb.ps1 help
param(
    [Parameter(Position = 0)][string]$Command = "help",
    [Parameter(Position = 1)][string]$Target,
    [Alias("s")][string]$Serial = $env:WDB_SERIAL,
    [switch]$Json,
    [Alias("l")][switch]$Long,
    [switch]$All,
    [switch]$Full,
    [switch]$Wait,
    [ValidateSet("auto", "usb", "mtp")][string]$Method = "auto",
    [int]$TimeoutSec = 0
)

$ErrorActionPreference = "Stop"
Import-Module (Join-Path $PSScriptRoot "Wdb.psm1") -Force -DisableNameChecking

# Exit codes: 0 ok, 1 failed, 2 usage, 3 no ready device.
function Show-Help {
    @"
wdb - Windows Debug Bridge (adb for Windows Phone / Windows 10 Mobile)

usage: .\tools\wdb.ps1 <command> [target] [options]

  devices [-Long]            list devices and their state (device, usb-only, no-portal, offline, unauthorized)
  get-state                  print the state of the selected device; exit 0 only when it is 'device'
  info [-Full]               model, OS build, battery, RAM, storage, network (-Full adds app counts, ~5 s slower)
  wait-for-device            block until a device is ready (-TimeoutSec, default 60)
  packages [-All]            installed apps (user apps by default; -All adds inbox apps)
  install <xap> [-Method auto|usb|mtp] [-Wait]
                             deliver a XAP. -Wait polls until the app shows up in packages (default 120 s)
  launch <name|productId>    start an installed app
  stop <name|productId>      force-stop an app
  uninstall <name|productId> remove a user app
  doctor                     check the host and the phone, with fixes

options: -Serial <serial|model>  (or env WDB_SERIAL)   -Json   -TimeoutSec <n>
exit codes: 0 ok, 1 failed, 2 usage, 3 no ready device
"@
}

function Write-Result($Object, [scriptblock]$Text) {
    if ($Json) { ConvertTo-Json -InputObject $Object -Depth 6 } else { & $Text }
}

function Format-Bytes($Bytes) {
    if ($null -eq $Bytes) { return "?" }
    if ($Bytes -ge 1GB) { return ("{0:N1} GB" -f ($Bytes / 1GB)) }
    ("{0:N0} MB" -f ($Bytes / 1MB))
}

function Exit-Code([System.Management.Automation.ErrorRecord]$Err) {
    switch -Wildcard ($Err.FullyQualifiedErrorId) {
        "Wdb.NoDevice*" { return 3 }
        "Wdb.NotReady*" { return 3 }
        default { return 1 }
    }
}

try {
    switch ($Command.ToLower()) {
        { $_ -in "help", "-h", "--help", "/?" } { Show-Help; exit 0 }

        "devices" {
            $devices = @(Get-WdbDevice)
            Write-Result $devices {
                "List of devices attached"
                foreach ($d in $devices) {
                    $line = "{0,-34} {1,-12} {2,-8} {3}" -f $d.Serial, $d.State, $d.Transport, $d.Model
                    if ($Long) { $line += "  guid:$($d.Guid) usb:$($d.Vid):$($d.Pid) portal:$($d.Portal)" }
                    $line
                    if ($d.Hint) { "  hint: $($d.Hint)" }
                }
            }
            exit 0
        }

        "get-state" {
            $devices = @(Get-WdbDevice)
            $d = Select-WdbDevice -Serial $Serial -Devices $devices
            Write-Result $d { $d.State }
            if ($d.State -eq "device") { exit 0 }
            if (-not $Json -and $d.Hint) { [Console]::Error.WriteLine($d.Hint) }
            exit 3
        }

        "info" {
            $i = Get-WdbDeviceInfo -Serial $Serial -Full:$Full
            Write-Result $i {
                "serial:      $($i.Serial)"
                "model:       $($i.Model)"
                "state:       $($i.State) ($($i.Transport), $($i.Portal))"
                "usb id:      $($i.UsbId)"
                "name:        $($i.MachineName)"
                "os:          Windows 10 Mobile $($i.OsRelease) build $($i.OsBuild) $($i.Arch) ($($i.Family), $($i.Edition))"
                "language:    $($i.Language)"
                "battery:     $($i.BatteryPercent)% charging=$($i.Charging)"
                "ram:         $($i.RamMB) MB"
                "gpu:         $($i.Gpu)"
                "wifi:        $($i.WifiAddress) $($i.WifiMac)"
                if ($null -ne $i.PackageCount) { "packages:    $($i.PackageCount) ($($i.UserAppCount) user, $($i.XapCount) XAP)" }
                foreach ($s in $i.Storage) { "storage:     $($s.Name) $(Format-Bytes $s.FreeBytes) free of $(Format-Bytes $s.TotalBytes)" }
            }
            exit 0
        }

        "wait-for-device" {
            $t = 60
            if ($TimeoutSec -gt 0) { $t = $TimeoutSec }
            $d = Wait-WdbDevice -Serial $Serial -TimeoutSec $t
            Write-Result $d { "$($d.Serial) $($d.State)" }
            exit 0
        }

        "packages" {
            $p = @(Get-WdbPackage -Serial $Serial -All:$All)
            Write-Result $p {
                foreach ($x in $p) { "{0,-38} {1,-12} {2,-5} {3}" -f $x.ProductId, $x.Version, $(if ($x.IsXap) { "xap" } else { "appx" }), $x.Name }
            }
            exit 0
        }

        "install" {
            if (-not $Target) { [Console]::Error.WriteLine("usage: wdb install <xap> [-Method auto|usb|mtp] [-Wait]"); exit 2 }
            $args2 = @{ Xap = $Target; Method = $Method; Serial = $Serial; Wait = $Wait }
            if ($TimeoutSec -gt 0) { $args2.TimeoutSec = $TimeoutSec; $args2.WaitTimeoutSec = $TimeoutSec }
            $r = Install-WdbXap @args2
            Write-Result $r {
                foreach ($m in $r.Messages) { $m }
                if ($r.Ok) { "install-ok method=$($r.Method) product=$($r.ProductId) version=$($r.Version)" }
                else { "install-failed exit=$($r.ExitCode)" }
            }
            if ($r.Ok) { exit 0 }
            if ($r.ExitCode -gt 1) { exit $r.ExitCode }
            exit 1
        }

        { $_ -in "launch", "stop", "uninstall" } {
            if (-not $Target) { [Console]::Error.WriteLine("usage: wdb $Command <name|productId>"); exit 2 }
            switch ($Command.ToLower()) {
                "launch" { $p = Start-WdbApp -Name $Target -Serial $Serial; $verb = "launched" }
                "stop" { $p = Stop-WdbApp -Name $Target -Serial $Serial; $verb = "stopped" }
                "uninstall" { $p = Remove-WdbApp -Name $Target -Serial $Serial -Confirm:$false; $verb = "uninstalled" }
            }
            Write-Result $p { "$verb $($p.Name) ($($p.ProductId))" }
            exit 0
        }

        "doctor" {
            $checks = @(Test-WdbHost)
            Write-Result $checks {
                foreach ($c in $checks) { "{0,-6} {1}: {2}" -f $c.Status.ToUpper(), $c.Check, $c.Detail }
            }
            if (@($checks | Where-Object { $_.Status -eq "fail" }).Count -gt 0) { exit 1 }
            exit 0
        }

        default {
            [Console]::Error.WriteLine("wdb: unknown command '$Command'. Run: .\tools\wdb.ps1 help")
            exit 2
        }
    }
}
catch {
    [Console]::Error.WriteLine("wdb: error: " + $_.Exception.Message)
    exit (Exit-Code $_)
}
