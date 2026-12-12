param(
    [Parameter(Mandatory = $true)]
    [string]$ReconPath,
    [string]$SourceDir
)

function Fail([string]$Message) {
    [Console]::Error.WriteLine($Message)
    exit 1
}

# Checks recon.json's license claim against the license files in the cloned source repo.
# Test-Recon.ps1 checks that the claim is allowed; this checks that the claim is true.

& (Join-Path $PSScriptRoot "Test-Recon.ps1") -Path $ReconPath
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Import-Module (Join-Path $PSScriptRoot "License.psm1") -Force

$recon = [System.IO.File]::ReadAllText((Resolve-Path $ReconPath)) | ConvertFrom-Json
if (-not $SourceDir) { $SourceDir = Join-Path (Split-Path $PSScriptRoot -Parent) "sources\$($recon.slug)" }
if (!(Test-Path $SourceDir -PathType Container)) { Fail "Missing source clone: $SourceDir" }
$sourceRoot = (Resolve-Path $SourceDir).Path

if (Test-Path (Join-Path $sourceRoot ".git")) {
    $head = (& git -C $sourceRoot rev-parse HEAD 2>$null)
    if ($LASTEXITCODE -ne 0) { Fail "git rev-parse failed in $sourceRoot" }
    if (-not ([string]$head).StartsWith([string]$recon.commit)) {
        Fail "source is at $head but recon.json commit is $($recon.commit). The license was read at a different commit"
    }
}

$spdx = [string]$recon.license.spdx
$class = [string]$recon.license.class
$found = @(Get-ChildItem $sourceRoot -File | Where-Object { $_.Name -match '^(LICEN[SC]E|COPYING|UNLICENSE)([._-].*)?$' })

if ($spdx -eq "NONE") {
    if ($found.Count -gt 0) { Fail "recon says license NONE but the repo has $($found[0].Name). Read it and fix recon.json" }
    Write-Output "license-ok=NONE blocked"
    exit 0
}

$declared = Join-Path $sourceRoot ([string]$recon.license.file)
if (-not ([System.IO.Path]::GetFullPath($declared)).StartsWith($sourceRoot)) { Fail "license.file must stay inside the source repo" }
if (!(Test-Path $declared -PathType Leaf)) { Fail "license.file not found in source: $($recon.license.file)" }

$others = @($found | Where-Object { $_.FullName -ne (Resolve-Path $declared).Path })
if ($others.Count -gt 0) {
    Fail "repo also has $($others[0].Name). Dual or per-directory licenses need a person's review; list the governing file in license.file"
}

if ($class -in @("permissive", "copyleft")) {
    $text = [System.IO.File]::ReadAllText($declared)
    foreach ($pattern in (Get-LicenseFingerprint $spdx)) {
        if ($text -notmatch "(?is)$pattern") { Fail "$($recon.license.file) does not read as $spdx (missing: $pattern)" }
    }
    $restriction = [regex]::Match($text, (Get-LicenseRestrictionPattern), 'IgnoreCase')
    if ($restriction.Success) {
        Fail "$($recon.license.file) contains '$($restriction.Value)'. That restricts use or redistribution; set class blocked or have a person review it"
    }
}

Write-Output "license-ok=$spdx $class"
exit 0
