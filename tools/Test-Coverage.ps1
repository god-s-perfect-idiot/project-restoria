param(
    [Parameter(Mandatory = $true)]
    [string]$Path
)

function Fail([string]$Message) {
    [Console]::Error.WriteLine($Message)
    exit 1
}

if (!(Test-Path $Path)) { Fail "Missing coverage: $Path" }

$text = [System.IO.File]::ReadAllText($Path)
$lines = $text -split "`r?`n"

function Field([string]$Name) {
    $match = $lines | Where-Object { $_ -match "^${Name}:\s*(.+)$" } | Select-Object -First 1
    if (-not $match) { return $null }
    return ($match -replace "^${Name}:\s*", "").Trim()
}

$source = Field "Source"
$commit = Field "Commit"
$package = Field "Package"
$target = Field "Target"
$device = Field "Device"
$license = Field "License"
if ($license -notmatch '^\S+ (permissive|copyleft|blocked|unreviewed)$') { Fail "License must be '<spdx> <permissive|copyleft|blocked|unreviewed>'" }
if (-not $source) { Fail "missing Source" }
if ($commit -notmatch '^[0-9a-f]{7,40}$') { Fail "Commit must be 7-40 hex characters" }
if ($package -notmatch '^(none|pending|.+\.xap)$') { Fail "Package must be none, pending, or a .xap path" }
if (-not $target) { Fail "missing Target" }
if ($device -ne "unverified" -and $device -notmatch '^verified .+') { Fail "Device must be unverified or verified with a note" }

$heading = ""
$sections = @{}
$buffer = New-Object System.Collections.Generic.List[string]
foreach ($line in $lines) {
    if ($line -match '^##\s+(.+)$') {
        if ($heading) { $sections[$heading] = @($buffer) }
        $heading = $Matches[1].Trim()
        $buffer = New-Object System.Collections.Generic.List[string]
    }
    elseif ($heading) {
        $buffer.Add($line)
    }
}
if ($heading) { $sections[$heading] = @($buffer) }

foreach ($required in @("Verdict", "What works", "Not converted", "Device check")) {
    if (-not $sections.ContainsKey($required)) { Fail "missing section: $required" }
}

$verdictLines = @($sections["Verdict"] | Where-Object { $_.Trim() -ne "" })
if ($verdictLines.Count -lt 2) { Fail "Verdict needs the verdict word and a reason" }
$verdict = $verdictLines[0].Trim()
if ($verdict -notin @("port-xap", "blocked-uwp", "blocked-phase", "not-a-fit")) { Fail "unknown verdict: $verdict" }

if ($verdict -eq "port-xap") {
    if ($package -eq "none") { Fail "port-xap cannot use Package: none" }
    if ($target -ne "silverlight-xap") { Fail "port-xap Target must be silverlight-xap" }
    if ($license -match ' (blocked|unreviewed)$') { Fail "port-xap cannot use a $($Matches[1]) license" }
}
else {
    if ($package -ne "none") { Fail "$verdict requires Package: none" }
}

$rows = @()
foreach ($line in $sections["What works"]) {
    if ($line -notmatch '^\|') { continue }
    $cells = @($line.Trim().Trim('|') -split '\|' | ForEach-Object { $_.Trim() })
    if ($cells.Count -ne 3) { Fail "table row needs 3 cells: $line" }
    if ($cells[0] -eq "Area" -or $cells[0] -match '^-+$') { continue }
    $rows += [pscustomobject]@{ Area = $cells[0]; Status = $cells[1]; Evidence = $cells[2] }
}

if ($rows.Count -lt 1) { Fail "What works needs at least the package row" }
$packageRow = $rows | Where-Object { $_.Area -eq "package" } | Select-Object -First 1
if (-not $packageRow) { Fail "What works must include a package row" }

$allowed = @("works", "partial", "unsupported", "untested")
foreach ($row in $rows) {
    if ($row.Status -notin $allowed) { Fail "bad status '$($row.Status)' on $($row.Area)" }
    switch ($row.Status) {
        "works" {
            if ($row.Evidence -notmatch 'device:') { Fail "$($row.Area) is works without device: evidence" }
            if ($device -eq "unverified") { Fail "$($row.Area) is works while Device is unverified" }
        }
        "partial" {
            if ($row.Evidence -notmatch '^(build|device): .+') { Fail "$($row.Area) partial evidence must start with build: or device:" }
        }
        "unsupported" {
            if ($row.Evidence.Length -lt 8) { Fail "$($row.Area) unsupported evidence is too short" }
        }
        "untested" {
            if ($row.Evidence.Length -lt 3) { Fail "$($row.Area) untested evidence is too short" }
        }
    }
}

if ($verdict -ne "port-xap") {
    $claimed = @($rows | Where-Object { $_.Status -in @("works", "partial") })
    if ($claimed.Count -gt 0) { Fail "$verdict coverage cannot claim works or partial" }
}

$leftOut = @($sections["Not converted"] | Where-Object { $_.Trim() -ne "" })
if ($leftOut.Count -lt 1) { Fail "Not converted must list items or say None." }

$checks = @($sections["Device check"] | Where-Object { $_ -match '^- \[[ x]\] ' })
if ($checks.Count -lt 1) { Fail "Device check needs at least one checkbox" }
if ($device -match '^verified ' -and -not ($checks | Where-Object { $_ -match '^- \[x\] ' })) {
    Fail "verified Device needs a checked box"
}

Write-Output "coverage-ok=$Path"
exit 0
