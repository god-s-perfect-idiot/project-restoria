$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root

function Fail([string]$Message) {
    [Console]::Error.WriteLine($Message)
    exit 1
}

function Run-Ok([string]$File, [string[]]$ToolArgs) {
    & $File @ToolArgs
    if ($LASTEXITCODE -ne 0) { Fail "$File $($ToolArgs -join ' ') failed ($LASTEXITCODE)" }
}

function Run-Fail([string]$File, [string[]]$ToolArgs) {
    & $File @ToolArgs 2>$null
    if ($LASTEXITCODE -eq 0) { Fail "$File $($ToolArgs -join ' ') should have failed" }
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
    ".cursor\rules\coverage.mdc"
)
foreach ($rel in $required) {
    if (!(Test-Path (Join-Path $root $rel))) { Fail "missing $rel" }
}

$first = Get-Content (Join-Path $root "ROADMAP.md") -TotalCount 1
if ($first -notmatch '^current: \d+$') { Fail "ROADMAP.md must start with 'current: N'" }

$skill = Get-Content (Join-Path $root ".cursor\skills\convert-app\SKILL.md") -Raw
if ($skill -notmatch 'name:\s*convert-app') { Fail "convert-app skill name missing" }

$fx = Join-Path $PSScriptRoot "fixtures"
Run-Ok (Join-Path $PSScriptRoot "Test-Recon.ps1") @("-Path", (Join-Path $fx "recon-ok.json"))
Run-Ok (Join-Path $PSScriptRoot "Test-Recon.ps1") @("-Path", (Join-Path $fx "recon-uwp.json"))
Run-Ok (Join-Path $PSScriptRoot "Test-Recon.ps1") @("-Path", (Join-Path $fx "recon-phase.json"))
Run-Fail (Join-Path $PSScriptRoot "Test-Recon.ps1") @("-Path", (Join-Path $fx "recon-bad.json"))

Run-Ok (Join-Path $PSScriptRoot "Test-Coverage.ps1") @("-Path", (Join-Path $fx "coverage-ok.md"))
Run-Ok (Join-Path $PSScriptRoot "Test-Coverage.ps1") @("-Path", (Join-Path $fx "coverage-blocked.md"))
Run-Fail (Join-Path $PSScriptRoot "Test-Coverage.ps1") @("-Path", (Join-Path $fx "coverage-bad.md"))

& (Join-Path $PSScriptRoot "Build-Xap.ps1")
if ($LASTEXITCODE -ne 0) { Fail "shell build failed" }
$shellXap = Join-Path $root "shell\Restoria.Shell\dist\Restoria.Shell_Release_ARM.xap"
if (!(Test-Path $shellXap)) { Fail "shell XAP missing" }
Assert-Xap $shellXap "Restoria.Shell.dll"

$out = Join-Path $env:TEMP ("restoria-harness-" + [guid]::NewGuid().ToString("N"))
& (Join-Path $PSScriptRoot "New-Conversion.ps1") -ReconPath (Join-Path $fx "recon-ok.json") -OutDir $out
if ($LASTEXITCODE -ne 0) { Fail "scaffold failed" }
& (Join-Path $out "build.ps1")
if ($LASTEXITCODE -ne 0) { Fail "scaffold build failed: $out" }
$fixtureXap = Join-Path $out "dist\HarnessFixture_Release_ARM.xap"
if (!(Test-Path $fixtureXap)) { Fail "fixture XAP missing: $out" }
Assert-Xap $fixtureXap "HarnessFixture.dll"
Remove-Item $out -Recurse -Force

Write-Output "harness-ok"
exit 0
