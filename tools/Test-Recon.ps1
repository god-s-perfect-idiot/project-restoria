param(
    [Parameter(Mandatory = $true)]
    [string]$Path
)

function Fail([string]$Message) {
    [Console]::Error.WriteLine($Message)
    exit 1
}

function Prop($Object, [string]$Name) {
    if ($Object.PSObject.Properties.Name -contains $Name) {
        return $Object.$Name
    }
    return $null
}

function As-Array($Value) {
    if ($null -eq $Value) {
        $empty = @()
        return , $empty
    }
    if ($Value -is [System.Array]) { return , $Value }
    return , @($Value)
}

if (!(Test-Path $Path)) { Fail "Missing recon: $Path" }

try {
    $recon = [System.IO.File]::ReadAllText($Path) | ConvertFrom-Json
}
catch {
    Fail "recon.json is not JSON: $Path"
}

$source = [string](Prop $recon "source")
$commit = [string](Prop $recon "commit")
$slug = [string](Prop $recon "slug")
$displayName = [string](Prop $recon "displayName")
$kind = [string](Prop $recon "kind")
$verdict = [string](Prop $recon "verdict")
$reason = [string](Prop $recon "reason")
$target = [string](Prop $recon "target")
$portNow = As-Array (Prop $recon "portNow")
$notNow = As-Array (Prop $recon "notNow")
$inspected = As-Array (Prop $recon "inspected")
$phase = Prop $recon "phase"

if ($source -notmatch '^https?://') { Fail "source must be an http(s) git URL" }
if ($commit -notmatch '^[0-9a-f]{7,40}$') { Fail "commit must be 7-40 hex characters" }
if ($slug -notmatch '^[a-z0-9-]{1,40}$') { Fail "slug must be lowercase letters, numbers, and hyphens" }
if ($displayName -notmatch '^[\p{L}\p{N}][\p{L}\p{N} ._-]{0,49}$') { Fail "displayName has unsupported characters or length" }
if ($kind -notin @("capacitor", "kotlin", "java", "mixed", "unknown")) { Fail "kind is not a known value" }
if ($verdict -notin @("port-xap", "blocked-uwp", "blocked-phase", "not-a-fit")) { Fail "verdict is not a known value" }
if ($reason.Length -lt 20 -or $reason.Length -gt 600) { Fail "reason must be 20-600 characters" }
if ($inspected.Count -lt 1 -or $inspected.Count -gt 30) { Fail "inspected must list 1-30 files" }
if ($portNow.Count -gt 12) { Fail "portNow is capped at 12 behaviors" }
if ($notNow.Count -gt 40) { Fail "notNow is capped at 40 entries" }

foreach ($item in @($portNow + $notNow + $inspected)) {
    $text = [string]$item
    if ($text.Length -lt 1 -or $text.Length -gt 120) { Fail "list entry length is out of range" }
    if ($text -match '[|\r\n]') { Fail "list entries cannot contain pipes or newlines" }
}

switch ($verdict) {
    "port-xap" {
        if ($target -ne "silverlight-xap") { Fail "port-xap target must be silverlight-xap" }
        if ($portNow.Count -lt 1) { Fail "port-xap requires 1-12 portNow behaviors" }
        if ($null -ne $phase) { Fail "port-xap cannot set phase" }
    }
    "blocked-uwp" {
        if ($target -ne "uwp") { Fail "blocked-uwp target must be uwp" }
        if ($portNow.Count -ne 0) { Fail "blocked-uwp cannot list portNow" }
        if ($null -ne $phase) { Fail "blocked-uwp cannot set phase" }
    }
    "blocked-phase" {
        $phaseNumber = 0
        if (-not [int]::TryParse([string]$phase, [ref]$phaseNumber)) { Fail "blocked-phase requires phase 2-6" }
        if ($phaseNumber -lt 2 -or $phaseNumber -gt 6) { Fail "blocked-phase requires phase 2-6" }
        if ($target -ne "phase-$phaseNumber") { Fail "blocked-phase target must be phase-N" }
        if ($portNow.Count -ne 0) { Fail "blocked-phase cannot list portNow" }
    }
    "not-a-fit" {
        if ($target -ne "none") { Fail "not-a-fit target must be none" }
        if ($portNow.Count -ne 0) { Fail "not-a-fit cannot list portNow" }
        if ($null -ne $phase) { Fail "not-a-fit cannot set phase" }
    }
}

Write-Output "recon-ok=$Path"
exit 0
