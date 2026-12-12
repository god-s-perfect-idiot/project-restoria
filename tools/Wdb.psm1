#requires -Version 5.1
# Wdb: Windows Debug Bridge. Detects Windows Phone / Windows 10 Mobile devices and reads their state,
# the way adb does for Android. Use tools\wdb.ps1 from a shell, or import this module from a script.
#
# Sources, all measured on a Lumia 950 (build 15254):
#   PnP                 USB identity: model, VID/PID, serial.
#   WinAppDeployCmd     Transport and GUID (IP over USB shows the phone as 127.0.0.1).
#   Device Portal       http://127.0.0.1:10080 over USB, no login. State, OS, battery, RAM, packages, launch/stop.
#   MTP (Shell)         Storage size and free space, and the Documents copy used to hand over a XAP.
#
# XAP install on build 15254: Device Portal installs .appx only, so a XAP goes through the WP 8.1 AppDeployCmd
# (CoreCon) or an MTP copy plus PacMan on the phone. CoreCon connects over USB only while the phone's Wi-Fi is off
# (airplane mode); with Wi-Fi on, Connect() fails with 0x89731B01 after ~127 s (measured, then confirmed on device).

Set-StrictMode -Version 1.0

$script:PortalLoopbackPort = 10080
$script:ToolCache = @{}
$script:PhonePattern = 'Lumia|Windows [Pp]hone|\(RM-\d+\)'
$script:OsRelease = @{ 10586 = '1511'; 14393 = '1607'; 15063 = '1703'; 15254 = '1709' }

# ---------- errors ----------

function New-WdbError {
    param([string]$Id, [string]$Message)
    $ex = New-Object System.InvalidOperationException $Message
    New-Object System.Management.Automation.ErrorRecord $ex, $Id, ([System.Management.Automation.ErrorCategory]::InvalidOperation), $null
}

# ---------- tools ----------

function Get-WdbTool {
    param([Parameter(Mandatory)][ValidateSet('WinAppDeploy', 'AppDeploy')][string]$Name)
    if ($script:ToolCache.ContainsKey($Name)) { return $script:ToolCache[$Name] }
    $path = $null
    if ($Name -eq 'AppDeploy') {
        $candidate = Join-Path ${env:ProgramFiles(x86)} 'Microsoft SDKs\Windows Phone\v8.1\Tools\AppDeploy\AppDeployCmd.exe'
        if (Test-Path $candidate) { $path = $candidate }
    }
    else {
        $bin = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin'
        if (Test-Path $bin) {
            $hit = Get-ChildItem $bin -Recurse -Filter WinAppDeployCmd.exe -ErrorAction SilentlyContinue |
                Sort-Object FullName -Descending | Select-Object -First 1
            if ($hit) { $path = $hit.FullName }
        }
    }
    $script:ToolCache[$Name] = $path
    return $path
}

function Invoke-WdbProcess {
    param([string]$File, [string[]]$Arguments = @(), [int]$TimeoutSec = 30)
    Wait-WdbProcess -Handle (Start-WdbProcess -File $File -Arguments $Arguments) -TimeoutSec $TimeoutSec
}

# Starts a process without waiting, so slow tools can overlap other work. Finish with Wait-WdbProcess.
function Start-WdbProcess {
    param([string]$File, [string[]]$Arguments = @())
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $File
    $psi.Arguments = (($Arguments | ForEach-Object { if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ } }) -join ' ')
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $proc = [System.Diagnostics.Process]::Start($psi)
    [pscustomobject]@{ Process = $proc; Out = $proc.StandardOutput.ReadToEndAsync(); Err = $proc.StandardError.ReadToEndAsync() }
}

function Wait-WdbProcess {
    param($Handle, [int]$TimeoutSec = 30)
    $proc = $Handle.Process
    $outTask = $Handle.Out
    $errTask = $Handle.Err
    $timedOut = $false
    if (-not $proc.WaitForExit($TimeoutSec * 1000)) {
        $timedOut = $true
        try { $proc.Kill() } catch { }
    }
    else { $proc.WaitForExit() }
    $text = ''
    if ($outTask.Wait(2000)) { $text += $outTask.Result }
    if ($errTask.Wait(2000)) { $text += "`n" + $errTask.Result }
    $lines = @($text -split "\r?\n" | Where-Object { $_.Trim() })
    $code = 124
    if (-not $timedOut) { $code = $proc.ExitCode }
    [pscustomobject]@{ ExitCode = $code; TimedOut = $timedOut; Output = $lines }
}

# ---------- parsers (pure; covered by Test-Wdb.ps1) ----------

# Parses `WinAppDeployCmd devices` output: "<ip>  <guid>  <name>".
function ConvertFrom-WdbDeployList {
    param([string[]]$Lines)
    $rx = '^\s*(\d{1,3}(?:\.\d{1,3}){3})\s+([0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12})\s+(.+?)\s*$'
    foreach ($line in $Lines) {
        if ($line -match $rx) {
            [pscustomobject]@{ Address = $Matches[1]; Guid = $Matches[2].ToLower(); Name = $Matches[3] }
        }
    }
}

# Maps what was observed to an adb-style state and a hint for the person at the phone.
# PortalStatus: HTTP status, or 0 when nothing answered.
function Resolve-WdbState {
    param([bool]$UsbPresent, [string]$UsbStatus = 'OK', [bool]$Listed, [int]$PortalStatus)
    if ($PortalStatus -eq 200) {
        return [pscustomobject]@{ State = 'device'; Hint = '' }
    }
    if ($PortalStatus -eq 401 -or $PortalStatus -eq 403) {
        return [pscustomobject]@{ State = 'unauthorized'; Hint = 'Device Portal asked for credentials. Over USB it needs none; for a network address pair it in Settings > Update & security > For developers.' }
    }
    if ($UsbPresent -and $UsbStatus -ne 'OK') {
        return [pscustomobject]@{ State = 'offline'; Hint = "Windows reports the USB device as '$UsbStatus'. Replug the cable and unlock the phone." }
    }
    if ($Listed) {
        return [pscustomobject]@{ State = 'no-portal'; Hint = 'The phone is visible over IP over USB but Device Portal is off. Settings > Update & security > For developers: Developer mode on, Device Portal on.' }
    }
    if ($UsbPresent) {
        return [pscustomobject]@{ State = 'usb-only'; Hint = 'The phone is on USB (file transfer) but the developer transport is not visible. Unlock the phone, turn on Developer mode, and replug.' }
    }
    [pscustomobject]@{ State = 'absent'; Hint = 'No phone found. Connect the USB cable and unlock the phone.' }
}

function ConvertTo-WdbPackage {
    param($Payload)
    $list = @()
    if ($Payload -and $Payload.InstalledPackages) { $list = @($Payload.InstalledPackages) }
    foreach ($p in $list) {
        $v = $p.Version
        $version = ''
        if ($v) { $version = '{0}.{1}.{2}.{3}' -f $v.Major, $v.Minor, $v.Build, $v.Revision }
        [pscustomobject]@{
            PSTypeName  = 'Restoria.Wdb.Package'
            Name        = $p.Name
            ProductId   = $p.PackageFamilyName
            FullName    = $p.PackageFullName
            RelativeId  = $p.PackageRelativeId
            Version     = $version
            IsXap       = [bool]$p.IsXAP
            CanUninstall = [bool]$p.CanUninstall
            Publisher   = $p.Publisher
        }
    }
}

function ConvertTo-WdbInfo {
    param($Os, $Family, $Battery, $Perf, $Net)
    $ver = ''
    if ($Os) { $ver = [string]$Os.OsVersion }
    $parts = @($ver -split '\.')
    $build = ''
    $arch = ''
    $release = ''
    if ($parts.Count -ge 2) { $build = '{0}.{1}' -f $parts[0], $parts[1] }
    if ($parts.Count -ge 3) { $arch = ($parts[2] -replace 'fre$|chk$', '') }
    $major = 0
    if ($parts.Count -ge 1 -and [int]::TryParse($parts[0], [ref]$major) -and $script:OsRelease.ContainsKey($major)) { $release = $script:OsRelease[$major] }

    $percent = $null
    $charging = $null
    if ($Battery -and $Battery.MaximumCapacity) {
        $percent = [math]::Round(100.0 * $Battery.RemainingCapacity / $Battery.MaximumCapacity)
        $charging = [bool]$Battery.Charging
    }
    $ramMb = $null
    $gpu = $null
    if ($Perf) {
        if ($Perf.TotalInstalledInKb) { $ramMb = [int]($Perf.TotalInstalledInKb / 1024) }
        if ($Perf.GPUData -and $Perf.GPUData.AvailableAdapters) { $gpu = @($Perf.GPUData.AvailableAdapters)[0].Description }
    }
    $wifi = $null
    $mac = $null
    if ($Net -and $Net.Adapters) {
        foreach ($a in @($Net.Adapters)) {
            if ($a.Type -match '802\.11') {
                $ip = @($a.IpAddresses | Where-Object { $_.IpAddress -and $_.IpAddress -ne '0.0.0.0' }) | Select-Object -First 1
                if ($ip) { $wifi = $ip.IpAddress; $mac = $a.HardwareAddress; break }
            }
        }
    }
    $deviceType = $null
    if ($Family) { $deviceType = $Family.DeviceType }
    [pscustomobject]@{
        OsVersion   = $ver
        OsBuild     = $build
        OsRelease   = $release
        Arch        = $arch
        Family      = $deviceType
        Edition     = $(if ($Os) { $Os.OsEdition } else { $null })
        Language    = $(if ($Os) { $Os.Language } else { $null })
        MachineName = $(if ($Os) { $Os.ComputerName } else { $null })
        BatteryPercent = $percent
        Charging    = $charging
        RamMB       = $ramMb
        Gpu         = $gpu
        WifiAddress = $wifi
        WifiMac     = $mac
    }
}

# Reads ProductID, Title, Version from WMAppManifest.xml inside a XAP. ProductId is normalised to match
# PackageFamilyName in Device Portal: lower case, no braces.
function Get-WdbXapManifest {
    param([Parameter(Mandatory)][string]$Path)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $full = (Resolve-Path $Path).Path
    $zip = [System.IO.Compression.ZipFile]::OpenRead($full)
    try {
        $entry = $zip.GetEntry('WMAppManifest.xml')
        if ($null -eq $entry) { throw (New-WdbError 'Wdb.BadXap' "Not a Silverlight XAP (no WMAppManifest.xml): $full") }
        $reader = New-Object System.IO.StreamReader($entry.Open())
        try { $xml = [xml]$reader.ReadToEnd() } finally { $reader.Dispose() }
    }
    finally { $zip.Dispose() }
    $app = $xml.Deployment.App
    if ($null -eq $app) { throw (New-WdbError 'Wdb.BadXap' "WMAppManifest.xml has no Deployment/App element: $full") }
    [pscustomobject]@{
        Path      = $full
        ProductId = ([string]$app.ProductID).Trim('{', '}').ToLower()
        Title     = [string]$app.Title
        Version   = [string]$app.Version
    }
}

# ---------- USB (PnP) ----------

function Get-WdbUsbPhone {
    [CmdletBinding()] param()
    $rx = '^USB\\VID_([0-9A-F]{4})&PID_([0-9A-F]{4})(&MI_\d+)?\\(.+)$'
    $phones = @{}
    $serialOf = @{}   # "VID:PID" -> serial; the parent lookup is slow, so do it once per phone
    foreach ($class in 'USBDevice', 'WPD') {
        $nodes = @(Get-PnpDevice -Class $class -PresentOnly -ErrorAction SilentlyContinue)
        foreach ($node in $nodes) {
            # -notmatch does not fill $Matches, so match positively.
            $m = [regex]::Match([string]$node.InstanceId, $rx, 'IgnoreCase')
            if (-not $m.Success) { continue }
            if (-not ([string]$node.FriendlyName -match $script:PhonePattern)) { continue }
            $vid = $m.Groups[1].Value.ToUpper(); $pid_ = $m.Groups[2].Value.ToUpper(); $isChild = $m.Groups[3].Success; $tail = $m.Groups[4].Value
            $serial = $tail
            if ($isChild) {
                $usbKey = "$vid`:$pid_"
                if (-not $serialOf.ContainsKey($usbKey)) {
                    $serialOf[$usbKey] = $tail
                    $parent = Get-PnpDeviceProperty -InstanceId $node.InstanceId -KeyName 'DEVPKEY_Device_Parent' -ErrorAction SilentlyContinue
                    if ($parent) {
                        $pm = [regex]::Match([string]$parent.Data, '^USB\\VID_[0-9A-F]{4}&PID_[0-9A-F]{4}\\(.+)$', 'IgnoreCase')
                        if ($pm.Success) { $serialOf[$usbKey] = $pm.Groups[1].Value }
                    }
                }
                $serial = $serialOf[$usbKey]
            }
            $key = "$vid`:$pid_`:$serial"
            if (-not $phones.ContainsKey($key)) {
                $phones[$key] = [pscustomobject]@{ Vid = $vid; Pid = $pid_; Serial = $serial; Model = $node.FriendlyName; Status = 'OK' }
            }
            $entry = $phones[$key]
            # A named model ("Lumia 950 (RM-1104)") beats the generic WPD name ("Windows phone").
            if ($node.FriendlyName -match 'Lumia|\(RM-\d+\)') { $entry.Model = $node.FriendlyName }
            if ($node.Status -ne 'OK') { $entry.Status = [string]$node.Status }
        }
    }
    $phones.Values
}

function Start-WdbDeployList {
    param([int]$TimeoutSec = 1)
    $exe = Get-WdbTool WinAppDeploy
    if (-not $exe) { return $null }
    Start-WdbProcess -File $exe -Arguments @('devices', [string]$TimeoutSec)
}

function Get-WdbDeployDevice {
    [CmdletBinding()] param([int]$TimeoutSec = 1, $Handle)
    if (-not $Handle) { $Handle = Start-WdbDeployList -TimeoutSec $TimeoutSec }
    if (-not $Handle) { return }
    $run = Wait-WdbProcess -Handle $Handle -TimeoutSec ($TimeoutSec + 8)
    ConvertFrom-WdbDeployList -Lines $run.Output
}

# ---------- Device Portal ----------

function Get-WdbPortalBase {
    param([string]$Address)
    if ($Address -eq '127.0.0.1') { return "http://127.0.0.1:$($script:PortalLoopbackPort)" }
    "http://$Address"
}

# Returns @{ Status = <http status or 0>; Body = <string or $null> }.
function Invoke-WdbPortalRaw {
    param([string]$Base, [string]$Path, [string]$Method = 'GET', [int]$TimeoutSec = 8)
    try {
        $r = Invoke-WebRequest -Uri ($Base + $Path) -Method $Method -UseBasicParsing -TimeoutSec $TimeoutSec -ErrorAction Stop
        return @{ Status = [int]$r.StatusCode; Body = $r.Content }
    }
    catch {
        $resp = $_.Exception.Response
        if ($resp) {
            $body = $null
            try {
                $sr = New-Object System.IO.StreamReader($resp.GetResponseStream())
                $body = $sr.ReadToEnd()
                $sr.Dispose()
            } catch { }
            return @{ Status = [int]$resp.StatusCode; Body = $body }
        }
        return @{ Status = 0; Body = $null }
    }
}

function Invoke-WdbPortal {
    param($Device, [string]$Path, [string]$Method = 'GET', [int]$TimeoutSec = 8)
    $r = Invoke-WdbPortalRaw -Base $Device.Portal -Path $Path -Method $Method -TimeoutSec $TimeoutSec
    if ($r.Status -lt 200 -or $r.Status -ge 300) {
        $reason = ''
        if ($r.Body) { try { $reason = ' ' + ($r.Body | ConvertFrom-Json).Reason } catch { $reason = ' ' + $r.Body } }
        throw (New-WdbError 'Wdb.Portal' "Device Portal $Method $Path failed (HTTP $($r.Status)).$reason")
    }
    if ($r.Body) { return ($r.Body | ConvertFrom-Json) }
}

# ---------- devices ----------

function Get-WdbDevice {
    [CmdletBinding()] param([int]$ListTimeoutSec = 1)
    # WinAppDeployCmd discovery runs while the PnP scan works.
    $handle = Start-WdbDeployList -TimeoutSec $ListTimeoutSec
    $usb = @(Get-WdbUsbPhone)
    $listed = @(Get-WdbDeployDevice -TimeoutSec $ListTimeoutSec -Handle $handle)
    $taken = @{}
    $devices = @()

    $build = {
        param($u, $l)
        $address = $null; $guid = $null
        if ($l) { $address = $l.Address; $guid = $l.Guid }
        $portal = $null; $status = 0
        if ($address) {
            $portal = Get-WdbPortalBase $address
            $status = (Invoke-WdbPortalRaw -Base $portal -Path '/api/os/info' -TimeoutSec 3).Status
        }
        $usbStatus = 'OK'
        if ($u) { $usbStatus = $u.Status }
        $st = Resolve-WdbState -UsbPresent ([bool]$u) -UsbStatus $usbStatus -Listed ([bool]$l) -PortalStatus $status
        $model = ''
        if ($u) { $model = $u.Model } elseif ($l) { $model = $l.Name }
        $serial = ''
        if ($u) { $serial = $u.Serial } elseif ($l) { $serial = $l.Guid }
        $transport = 'usb'
        if ((-not $u) -and $address -and $address -ne '127.0.0.1') { $transport = 'network' }
        [pscustomobject]@{
            PSTypeName = 'Restoria.Wdb.Device'
            Serial     = $serial
            Guid       = $guid
            Model      = $model
            State      = $st.State
            Transport  = $transport
            Address    = $address
            Portal     = $portal
            Vid        = $(if ($u) { $u.Vid } else { $null })
            Pid        = $(if ($u) { $u.Pid } else { $null })
            Hint       = $st.Hint
        }
    }

    foreach ($u in $usb) {
        $loop = @($listed | Where-Object { $_.Address -eq '127.0.0.1' -and -not $taken.ContainsKey($_.Guid) })
        $match = $loop | Where-Object { $_.Name -eq $u.Model } | Select-Object -First 1
        if (-not $match -and $loop.Count -eq 1 -and $usb.Count -eq 1) { $match = $loop[0] }
        if ($match) { $taken[$match.Guid] = $true }
        $devices += (& $build $u $match)
    }
    foreach ($l in $listed) {
        if ($taken.ContainsKey($l.Guid)) { continue }
        $devices += (& $build $null $l)
    }
    $devices
}

# Picks one device the way adb does: -Serial (or $env:WDB_SERIAL) selects by exact or prefix match on
# serial, GUID, or model text. With no selector it needs exactly one device.
function Select-WdbDevice {
    [CmdletBinding()]
    param([string]$Serial, [switch]$RequireReady, [object[]]$Devices)
    if (-not $Serial) { $Serial = $env:WDB_SERIAL }
    if ($null -eq $Devices) { $Devices = @(Get-WdbDevice) }
    $Devices = @($Devices)
    if ($Devices.Count -eq 0) { throw (New-WdbError 'Wdb.NoDevice' 'no devices found. Connect the phone with USB and unlock it.') }
    $pick = $Devices
    if ($Serial) {
        $needle = $Serial.ToLower()
        $pick = @($Devices | Where-Object {
                ([string]$_.Serial).ToLower().StartsWith($needle) -or ([string]$_.Guid).StartsWith($needle) -or ([string]$_.Model).ToLower().Contains($needle)
            })
        if ($pick.Count -eq 0) { throw (New-WdbError 'Wdb.NoDevice' "device '$Serial' not found. Run: wdb devices") }
    }
    if ($pick.Count -gt 1) { throw (New-WdbError 'Wdb.Ambiguous' 'more than one device. Pass -Serial <serial> (or set WDB_SERIAL). Run: wdb devices') }
    $dev = $pick[0]
    if ($RequireReady -and $dev.State -ne 'device') {
        throw (New-WdbError 'Wdb.NotReady' "device '$($dev.Serial)' is $($dev.State). $($dev.Hint)")
    }
    $dev
}

# Uses an already-selected device object when given (no rescan), otherwise selects one.
function Resolve-WdbTarget {
    param($Device, [string]$Serial)
    if ($Device) {
        if ($Device.State -ne 'device') { throw (New-WdbError 'Wdb.NotReady' "device '$($Device.Serial)' is $($Device.State). $($Device.Hint)") }
        return $Device
    }
    Select-WdbDevice -Serial $Serial -RequireReady
}

function Wait-WdbDevice {
    [CmdletBinding()]
    param([string]$Serial, [int]$TimeoutSec = 60, [string]$State = 'device')
    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSec)
    while ($true) {
        $devices = @(Get-WdbDevice)
        $ready = @($devices | Where-Object { $_.State -eq $State })
        if ($Serial) {
            $needle = $Serial.ToLower()
            $ready = @($ready | Where-Object { ([string]$_.Serial).ToLower().StartsWith($needle) -or ([string]$_.Model).ToLower().Contains($needle) })
        }
        if ($ready.Count -gt 0) { return $ready[0] }
        if ([DateTime]::UtcNow -ge $deadline) {
            $last = 'no device'
            if ($devices.Count -gt 0) { $last = "$($devices[0].State). $($devices[0].Hint)" }
            throw (New-WdbError 'Wdb.Timeout' "timed out after $TimeoutSec s waiting for state '$State' (last: $last)")
        }
        Start-Sleep -Seconds 2
    }
}

# ---------- MTP ----------

function Get-WdbMtpPhone {
    $shell = New-Object -ComObject Shell.Application
    foreach ($item in $shell.NameSpace(17).Items()) {
        if ($item.Name -match 'Windows [Pp]hone|Lumia' -or $item.Type -eq 'Mobile Phone') { return $item }
    }
    return $null
}

function Get-WdbStorage {
    [CmdletBinding()] param()
    $phone = Get-WdbMtpPhone
    if ($null -eq $phone) { return @() }
    foreach ($store in $phone.GetFolder.Items()) {
        $cap = $store.ExtendedProperty('System.Capacity')
        $free = $store.ExtendedProperty('System.FreeSpace')
        [pscustomobject]@{
            Name       = $store.Name
            TotalBytes = $(if ($null -ne $cap) { [int64]$cap } else { $null })
            FreeBytes  = $(if ($null -ne $free) { [int64]$free } else { $null })
        }
    }
}

# Copies a file into the phone's Documents folder over MTP. Returns $true when it landed.
function Copy-WdbToDocuments {
    [CmdletBinding()] param([Parameter(Mandatory)][string]$Path)
    $phone = Get-WdbMtpPhone
    if ($null -eq $phone) { throw (New-WdbError 'Wdb.NoMtp' 'No phone in This PC. Unlock the phone, set USB to file transfer, and replug.') }
    $find = {
        param($folder, $name)
        foreach ($child in $folder.Items()) { if ($child.Name -eq $name) { return $child } }
        return $null
    }
    $inner = & $find $phone.GetFolder 'Phone'
    if ($null -eq $inner) { $inner = $phone }
    $docs = & $find $inner.GetFolder 'Documents'
    if ($null -eq $docs) { throw (New-WdbError 'Wdb.NoMtp' 'No Documents folder on the phone.') }
    $docs.GetFolder.CopyHere($Path, 16)
    $name = Split-Path $Path -Leaf
    for ($i = 0; $i -lt 10; $i++) {
        Start-Sleep -Seconds 1
        # MTP listings may hide the extension.
        if ((& $find $docs.GetFolder $name) -or (& $find $docs.GetFolder ([System.IO.Path]::GetFileNameWithoutExtension($name)))) { return $true }
    }
    return $false
}

# ---------- info ----------

function Get-WdbDeviceInfo {
    [CmdletBinding()]
    param([string]$Serial, [switch]$NoStorage, [switch]$Full, $Device)
    $dev = Resolve-WdbTarget -Device $Device -Serial $Serial
    $get = {
        param($p)
        try { Invoke-WdbPortal -Device $dev -Path $p -TimeoutSec 8 } catch { $null }
    }
    $os = & $get '/api/os/info'
    $family = & $get '/api/os/devicefamily'
    $battery = & $get '/api/power/battery'
    $perf = & $get '/api/resourcemanager/systemperf'
    $net = & $get '/api/networking/ipconfig'
    # The phone takes ~4 s to build the package list, so counts are opt-in (-Full).
    $packages = @()
    if ($Full) { $packages = @(Get-WdbPackage -Device $dev -All) }
    $info = ConvertTo-WdbInfo -Os $os -Family $family -Battery $battery -Perf $perf -Net $net

    $storage = @()
    if (-not $NoStorage -and $dev.Transport -eq 'usb') {
        try { $storage = @(Get-WdbStorage) } catch { $storage = @() }
    }
    [pscustomobject]@{
        PSTypeName     = 'Restoria.Wdb.DeviceInfo'
        Serial         = $dev.Serial
        Guid           = $dev.Guid
        Model          = $dev.Model
        State          = $dev.State
        Transport      = $dev.Transport
        Address        = $dev.Address
        Portal         = $dev.Portal
        UsbId          = $(if ($dev.Vid) { "$($dev.Vid):$($dev.Pid)" } else { $null })
        MachineName    = $info.MachineName
        OsVersion      = $info.OsVersion
        OsBuild        = $info.OsBuild
        OsRelease      = $info.OsRelease
        Arch           = $info.Arch
        Family         = $info.Family
        Edition        = $info.Edition
        Language       = $info.Language
        BatteryPercent = $info.BatteryPercent
        Charging       = $info.Charging
        RamMB          = $info.RamMB
        Gpu            = $info.Gpu
        WifiAddress    = $info.WifiAddress
        WifiMac        = $info.WifiMac
        PackageCount   = $(if ($Full) { $packages.Count } else { $null })
        XapCount       = $(if ($Full) { @($packages | Where-Object { $_.IsXap }).Count } else { $null })
        UserAppCount   = $(if ($Full) { @($packages | Where-Object { $_.CanUninstall }).Count } else { $null })
        Storage        = $storage
    }
}

# ---------- packages ----------

function Get-WdbPackage {
    [CmdletBinding()]
    param([string]$Serial, [switch]$All, $Device)
    $dev = Resolve-WdbTarget -Device $Device -Serial $Serial
    $payload = Invoke-WdbPortal -Device $dev -Path '/api/app/packagemanager/packages' -TimeoutSec 20
    $packages = @(ConvertTo-WdbPackage -Payload $payload)
    if (-not $All) { $packages = @($packages | Where-Object { $_.CanUninstall }) }
    $packages
}

function Find-WdbPackage {
    param([string]$Serial, [Parameter(Mandatory)][string]$Name, $Device)
    $all = @(Get-WdbPackage -Serial $Serial -Device $Device -All)
    $needle = $Name.Trim('{', '}').ToLower()
    $exact = @($all | Where-Object { $_.ProductId -eq $needle -or $_.FullName.ToLower() -eq $needle -or $_.Name.ToLower() -eq $needle })
    if ($exact.Count -eq 0) { $exact = @($all | Where-Object { $_.Name.ToLower().Contains($needle) -or $_.FullName.ToLower().StartsWith($needle) }) }
    if ($exact.Count -eq 0) { throw (New-WdbError 'Wdb.NoPackage' "no installed package matches '$Name'. Run: wdb packages -All") }
    if ($exact.Count -gt 1) { throw (New-WdbError 'Wdb.Ambiguous' ("'$Name' matches {0} packages: {1}" -f $exact.Count, (($exact | ForEach-Object { $_.Name }) -join ', '))) }
    $exact[0]
}

function ConvertTo-WdbBase64([string]$Text) { [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($Text)) }

function Start-WdbApp {
    [CmdletBinding()] param([Parameter(Mandatory)][string]$Name, [string]$Serial, $Device)
    $dev = Resolve-WdbTarget -Device $Device -Serial $Serial
    $pkg = Find-WdbPackage -Device $dev -Name $Name
    $q = 'appid={0}&package={1}' -f [uri]::EscapeDataString((ConvertTo-WdbBase64 $pkg.RelativeId)), [uri]::EscapeDataString((ConvertTo-WdbBase64 $pkg.FullName))
    Invoke-WdbPortal -Device $dev -Path "/api/taskmanager/app?$q" -Method Post | Out-Null
    $pkg
}

function Stop-WdbApp {
    [CmdletBinding()] param([Parameter(Mandatory)][string]$Name, [string]$Serial, $Device)
    $dev = Resolve-WdbTarget -Device $Device -Serial $Serial
    $pkg = Find-WdbPackage -Device $dev -Name $Name
    $q = 'package={0}&forcestop=yes' -f [uri]::EscapeDataString((ConvertTo-WdbBase64 $pkg.FullName))
    Invoke-WdbPortal -Device $dev -Path "/api/taskmanager/app?$q" -Method Delete | Out-Null
    $pkg
}

function Remove-WdbApp {
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param([Parameter(Mandatory)][string]$Name, [string]$Serial, $Device)
    $dev = Resolve-WdbTarget -Device $Device -Serial $Serial
    $pkg = Find-WdbPackage -Device $dev -Name $Name
    if (-not $pkg.CanUninstall) { throw (New-WdbError 'Wdb.Protected' "'$($pkg.Name)' is an inbox app and cannot be uninstalled.") }
    if ($PSCmdlet.ShouldProcess("$($pkg.Name) on $($dev.Serial)", 'Uninstall')) {
        $q = 'package=' + [uri]::EscapeDataString($pkg.FullName)
        Invoke-WdbPortal -Device $dev -Path "/api/app/packagemanager/package?$q" -Method Delete | Out-Null
    }
    $pkg
}

function Wait-WdbPackage {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ProductId, [string]$Version, [string]$Serial, [int]$TimeoutSec = 120, $Device)
    $needle = $ProductId.Trim('{', '}').ToLower()
    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSec)
    $Device = Resolve-WdbTarget -Device $Device -Serial $Serial
    while ($true) {
        $hit = @(Get-WdbPackage -Device $Device -All | Where-Object { $_.ProductId -eq $needle }) | Select-Object -First 1
        if ($hit -and (-not $Version -or $hit.Version -eq $Version)) { return $hit }
        if ([DateTime]::UtcNow -ge $deadline) { throw (New-WdbError 'Wdb.Timeout' "timed out after $TimeoutSec s waiting for package $needle $Version") }
        Start-Sleep -Seconds 3
    }
}

# ---------- install ----------

# usb: AppDeployCmd (WP 8.1 CoreCon). mtp: copy into Documents; the person installs it with PacMan on the phone.
# auto: usb, then mtp. auto skips usb while the phone's Wi-Fi is on, because CoreCon then times out.
function Install-WdbXap {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Xap,
        [ValidateSet('auto', 'usb', 'mtp')][string]$Method = 'auto',
        [int]$TimeoutSec = 40,
        [string]$Serial,
        [switch]$Wait,
        [int]$WaitTimeoutSec = 120
    )
    if (!(Test-Path $Xap)) { throw (New-WdbError 'Wdb.BadXap' "Missing XAP: $Xap") }
    $manifest = Get-WdbXapManifest -Path $Xap
    $dev = Select-WdbDevice -Serial $Serial
    $messages = New-Object System.Collections.ArrayList
    $result = [ordered]@{
        Ok = $false; Method = $null; ExitCode = 1; ProductId = $manifest.ProductId; Title = $manifest.Title
        Version = $manifest.Version; Installed = $null; Device = $dev.Serial; Messages = $messages
    }

    $skipUsb = $false
    if ($Method -eq 'auto' -and $dev.State -eq 'device') {
        try {
            $info = Get-WdbDeviceInfo -Device $dev -NoStorage
            if ($info.WifiAddress) {
                $skipUsb = $true
                [void]$messages.Add("usb: skipped. The phone's Wi-Fi is on ($($info.WifiAddress)), so AppDeployCmd times out (0x89731B01). Turn airplane mode on and retry, or pass -Method usb to try anyway.")
            }
        } catch { }
    }

    if ($Method -in 'auto', 'usb' -and -not $skipUsb) {
        $exe = Get-WdbTool AppDeploy
        if (-not $exe) {
            [void]$messages.Add("usb: AppDeployCmd not found.")
            $result.ExitCode = 1
        }
        else {
            # Unlocked screen required. 0x8973180F = locked. 0x89731810 = no phone seen (stale device entries).
            # 0x89731B01 = connection timeout; on the Lumia 950 turn airplane mode on (Wi-Fi off).
            [void]$messages.Add("usb: Lumia 950 needs Developer Mode on, airplane mode on, screen unlocked.")
            [void]$messages.Add("usb: installing with AppDeployCmd (gives up after $TimeoutSec s)...")
            $run = Invoke-WdbProcess -File $exe -Arguments @('/installlaunch', $manifest.Path, '/targetdevice:de') -TimeoutSec $TimeoutSec
            foreach ($line in $run.Output) { [void]$messages.Add($line) }
            if ($run.TimedOut) { [void]$messages.Add("usb: no result after $TimeoutSec s; stopped AppDeployCmd.") }
            $result.ExitCode = $run.ExitCode
            if ($run.ExitCode -eq 0) {
                $result.Ok = $true; $result.Method = 'usb'
            }
        }
        if ($Method -eq 'usb' -or $result.Ok) {
            return [pscustomobject]$result
        }
        [void]$messages.Add("usb install failed ($($result.ExitCode)); copying over MTP instead.")
    }

    $landed = $false
    try { $landed = Copy-WdbToDocuments -Path $manifest.Path }
    catch {
        [void]$messages.Add($_.Exception.Message)
        return [pscustomobject]$result
    }
    if (-not $landed) {
        [void]$messages.Add("Copy did not finish for $(Split-Path $manifest.Path -Leaf).")
        return [pscustomobject]$result
    }
    $result.Method = 'mtp'
    $result.Ok = $true
    $result.ExitCode = 0
    [void]$messages.Add("copied=Documents\$(Split-Path $manifest.Path -Leaf)")
    [void]$messages.Add('next: on the phone open CMD Injector PacMan (or Interop Tools), pick that XAP, install, then open the app.')

    if ($Wait -and $dev.State -eq 'device') {
        try {
            $pkg = Wait-WdbPackage -ProductId $manifest.ProductId -Version $manifest.Version -Device $dev -TimeoutSec $WaitTimeoutSec
            $result.Installed = $true
            [void]$messages.Add("installed=$($pkg.Name) $($pkg.Version)")
        }
        catch {
            $result.Installed = $false
            [void]$messages.Add($_.Exception.Message)
        }
    }
    [pscustomobject]$result
}

# ---------- doctor ----------

function Test-WdbHost {
    [CmdletBinding()] param()
    $checks = New-Object System.Collections.ArrayList
    $add = {
        param($name, $status, $detail)
        [void]$checks.Add([pscustomobject]@{ Check = $name; Status = $status; Detail = $detail })
    }
    $svc = Get-Service -Name IpOverUsbSvc -ErrorAction SilentlyContinue
    if ($svc -and $svc.Status -eq 'Running') { & $add 'ip-over-usb-service' 'ok' 'IpOverUsbSvc is running' }
    elseif ($svc) { & $add 'ip-over-usb-service' 'fail' "IpOverUsbSvc is $($svc.Status). Start it: Start-Service IpOverUsbSvc (administrator)." }
    else { & $add 'ip-over-usb-service' 'fail' 'IpOverUsbSvc is not installed. Install the Windows 10 SDK (IP over USB Transport).' }

    $wad = Get-WdbTool WinAppDeploy
    if ($wad) { & $add 'winappdeploycmd' 'ok' $wad } else { & $add 'winappdeploycmd' 'fail' 'WinAppDeployCmd.exe not found under Windows Kits\10\bin. Install the Windows 10 SDK.' }
    $ad = Get-WdbTool AppDeploy
    if ($ad) { & $add 'appdeploycmd' 'ok' $ad } else { & $add 'appdeploycmd' 'warn' 'AppDeployCmd.exe (WP 8.1 SDK) not found. Only the mtp install method will work.' }

    $devices = @(Get-WdbDevice)
    if ($devices.Count -eq 0) {
        & $add 'device' 'fail' 'No phone found. Connect the USB cable and unlock the phone.'
    }
    foreach ($d in $devices) {
        $label = "device $($d.Serial) ($($d.Model))"
        if ($d.State -eq 'device') {
            & $add $label 'ok' "state=device transport=$($d.Transport) portal=$($d.Portal)"
            $wifi = $null
            try { $wifi = (Get-WdbDeviceInfo -Device $d -NoStorage).WifiAddress } catch { }
            if ($wifi) { & $add 'usb-install' 'warn' "Phone Wi-Fi is on ($wifi): AppDeployCmd will time out (0x89731B01). Turn airplane mode on, or use the mtp method." }
            else { & $add 'usb-install' 'ok' 'Phone Wi-Fi is off: AppDeployCmd should connect over USB.' }
        }
        else { & $add $label 'fail' "state=$($d.State). $($d.Hint)" }
    }
    $mtp = $null
    try { $mtp = Get-WdbMtpPhone } catch { }
    if ($mtp) { & $add 'mtp' 'ok' "visible as '$($mtp.Name)'; usable for Documents copy" }
    else { & $add 'mtp' 'warn' 'Phone not visible in This PC. Set USB to file transfer if you need the mtp install method.' }
    $checks
}

Export-ModuleMember -Function @(
    'Get-WdbDevice', 'Select-WdbDevice', 'Wait-WdbDevice', 'Get-WdbDeviceInfo',
    'Get-WdbPackage', 'Find-WdbPackage', 'Start-WdbApp', 'Stop-WdbApp', 'Remove-WdbApp', 'Wait-WdbPackage',
    'Install-WdbXap', 'Test-WdbHost', 'Get-WdbStorage', 'Get-WdbXapManifest',
    'ConvertFrom-WdbDeployList', 'Resolve-WdbState', 'ConvertTo-WdbPackage', 'ConvertTo-WdbInfo'
)
