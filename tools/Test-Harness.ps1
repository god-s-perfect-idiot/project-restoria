$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root

function Fail([string]$Message) {
    [Console]::Error.WriteLine($Message)
    exit 1
}

function Run-Ok([string]$File, [hashtable]$Named) {
    & $File @Named
    if ($LASTEXITCODE -ne 0) { Fail "$File failed ($LASTEXITCODE)" }
}

function Run-Fail([string]$File, [hashtable]$Named) {
    & $File @Named 2>$null
    if ($LASTEXITCODE -eq 0) { Fail "$File should have failed" }
}

function Assert-Xap([string]$Path, [string]$Dll) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [System.IO.Compression.ZipFile]::OpenRead((Resolve-Path $Path).Path)
    try {
        $names = @($zip.Entries | ForEach-Object { $_.FullName.Replace('\', '/') })
        foreach ($need in @("WMAppManifest.xml", $Dll)) {
            $hit = @($names | Where-Object { $_ -eq $need -or $_.EndsWith("/$need") })
            if ($hit.Count -eq 0) { Fail "XAP missing ${need}: $Path" }
        }
        foreach ($banned in @("AppxManifest.xml", "MDILProjectFiles.xml")) {
            if ($names -contains $banned) { Fail "XAP must not contain ${banned}: $Path" }
        }
        $entry = $zip.GetEntry("WMAppManifest.xml")
        $reader = New-Object System.IO.StreamReader($entry.Open())
        $manifest = $reader.ReadToEnd()
        $reader.Dispose()
        if ($manifest -notmatch 'windowsphone/2012/deployment' -or $manifest -notmatch 'AppPlatformVersion="8\.0"') {
            Fail "XAP manifest is not the 8.0 schema AppDeployCmd accepts: $Path"
        }
        if ($manifest -match 'SDOptOut|BackUpOptOut') { Fail "XAP manifest has 8.1-only attributes: $Path" }
    }
    finally {
        $zip.Dispose()
    }
}

& (Join-Path $PSScriptRoot "Test-Toolchain.ps1") -RequireWp81
if ($LASTEXITCODE -ne 0) { Fail "WP 8.1 toolchain is not ready" }

$required = @(
    "AGENTS.md",
    "ROADMAP.md",
    "bridge\README.md",
    "bridge\silverlight\Http.cs",
    "bridge\silverlight\LocalStore.cs",
    "bridge\silverlight\BridgeInfo.cs",
    ".cursor\skills\convert-app\SKILL.md",
    ".cursor\skills\device-check\SKILL.md",
    ".cursor\rules\recon-first.mdc",
    ".cursor\rules\build-loop.mdc",
    ".cursor\rules\coverage.mdc",
    ".cursor\rules\device-access.mdc",
    "tools\License.psm1",
    "tools\Test-License.ps1",
    "tools\Wdb.psm1",
    "tools\wdb.ps1",
    "tools\Test-Wdb.ps1"
)
foreach ($rel in $required) {
    if (!(Test-Path (Join-Path $root $rel))) { Fail "missing $rel" }
}

$first = Get-Content (Join-Path $root "ROADMAP.md") -TotalCount 1
if ($first -notmatch '^current: \d+$') { Fail "ROADMAP.md must start with 'current: N'" }

$skill = Get-Content (Join-Path $root ".cursor\skills\convert-app\SKILL.md") -Raw
if ($skill -notmatch 'name:\s*convert-app') { Fail "convert-app skill name missing" }

$fx = Join-Path $PSScriptRoot "fixtures"
Run-Ok (Join-Path $PSScriptRoot "Test-Recon.ps1") @{ Path = (Join-Path $fx "recon-ok.json") }
Run-Ok (Join-Path $PSScriptRoot "Test-Recon.ps1") @{ Path = (Join-Path $fx "recon-uwp.json") }
Run-Ok (Join-Path $PSScriptRoot "Test-Recon.ps1") @{ Path = (Join-Path $fx "recon-phase.json") }
Run-Fail (Join-Path $PSScriptRoot "Test-Recon.ps1") @{ Path = (Join-Path $fx "recon-bad.json") }

# License gate: policy (Test-Recon) and proof against the source's license file (Test-License).
$recon = Join-Path $PSScriptRoot "Test-Recon.ps1"
$lic = Join-Path $PSScriptRoot "Test-License.ps1"
Run-Ok $recon @{ Path = (Join-Path $fx "recon-license-gpl-ok.json") }
Run-Ok $recon @{ Path = (Join-Path $fx "recon-license-none-blocked.json") }
Run-Fail $recon @{ Path = (Join-Path $fx "recon-license-gpl.json") }
Run-Fail $recon @{ Path = (Join-Path $fx "recon-license-none.json") }
Run-Ok $lic @{ ReconPath = (Join-Path $fx "recon-license-mit.json"); SourceDir = (Join-Path $fx "license\mit") }
Run-Fail $lic @{ ReconPath = (Join-Path $fx "recon-license-mit.json"); SourceDir = (Join-Path $fx "license\commons") }
Run-Fail $lic @{ ReconPath = (Join-Path $fx "recon-license-mit.json"); SourceDir = (Join-Path $fx "license\bare") }
Run-Fail $lic @{ ReconPath = (Join-Path $fx "recon-license-apache.json"); SourceDir = (Join-Path $fx "license\mit") }
Run-Fail $lic @{ ReconPath = (Join-Path $fx "recon-license-none-blocked.json"); SourceDir = (Join-Path $fx "license\mit") }
Run-Ok $lic @{ ReconPath = (Join-Path $fx "recon-license-none-blocked.json"); SourceDir = (Join-Path $fx "license\bare") }

Run-Ok (Join-Path $PSScriptRoot "Test-Coverage.ps1") @{ Path = (Join-Path $fx "coverage-ok.md") }
Run-Ok (Join-Path $PSScriptRoot "Test-Coverage.ps1") @{ Path = (Join-Path $fx "coverage-blocked.md") }
Run-Fail (Join-Path $PSScriptRoot "Test-Coverage.ps1") @{ Path = (Join-Path $fx "coverage-bad.md") }

# Device layer, offline (fixtures). Live phone checks: tools\Test-Wdb.ps1 -Live
Run-Ok (Join-Path $PSScriptRoot "Test-Wdb.ps1") @{}

& (Join-Path $PSScriptRoot "Build-Xap.ps1")
if ($LASTEXITCODE -ne 0) { Fail "shell build failed" }
$shellXap = Join-Path $root "shell\Restoria.Shell\dist\Restoria.Shell_Release_ARM.xap"
if (!(Test-Path $shellXap)) { Fail "shell XAP missing" }
Assert-Xap $shellXap "Restoria.Shell.dll"

$out = Join-Path $env:TEMP ("restoria-harness-" + [guid]::NewGuid().ToString("N"))
& (Join-Path $PSScriptRoot "New-Conversion.ps1") -ReconPath (Join-Path $fx "recon-ok.json") -OutDir $out -Fixture
if ($LASTEXITCODE -ne 0) { Fail "scaffold failed" }
& (Join-Path $out "build.ps1")
if ($LASTEXITCODE -ne 0) { Fail "scaffold build failed: $out" }
$fixtureXap = Join-Path $out "dist\HarnessFixture_Release_ARM.xap"
if (!(Test-Path $fixtureXap)) { Fail "fixture XAP missing: $out" }
Assert-Xap $fixtureXap "HarnessFixture.dll"
Remove-Item $out -Recurse -Force

Write-Output "harness-ok"
exit 0
