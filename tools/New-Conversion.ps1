param(
    [Parameter(Mandatory = $true)]
    [string]$ReconPath,
    [string]$OutDir,
    [switch]$Fixture
)

$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent

& (Join-Path $PSScriptRoot "Test-Recon.ps1") -Path $ReconPath
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$recon = [System.IO.File]::ReadAllText((Resolve-Path $ReconPath)) | ConvertFrom-Json
if ($recon.verdict -ne "port-xap") {
    [Console]::Error.WriteLine("New-Conversion only scaffolds verdict port-xap. This recon is $($recon.verdict).")
    exit 1
}

# -Fixture is for the harness only: its recon has no source clone to read a license from.
if (-not $Fixture) {
    & (Join-Path $PSScriptRoot "Test-License.ps1") -ReconPath $ReconPath
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
$licenseLine = "$($recon.license.spdx) $($recon.license.class)"

function As-Array($Value) {
    if ($null -eq $Value) {
        $empty = @()
        return , $empty
    }
    if ($Value -is [System.Array]) { return , $Value }
    return , @($Value)
}

function Get-Identifier([string]$Slug) {
    $parts = @($Slug.Split('-') | Where-Object { $_ -ne '' })
    $name = ($parts | ForEach-Object { $_.Substring(0, 1).ToUpperInvariant() + $_.Substring(1) }) -join ''
    if ($name -match '^[0-9]') { $name = "App$name" }
    return $name
}

function Xml-Escape([string]$Value) {
    return (($Value -replace '&', '&amp;') -replace '<', '&lt;') -replace '"', '&quot;'
}

$slug = [string]$recon.slug
$ident = Get-Identifier $slug
$display = Xml-Escape ([string]$recon.displayName)
if (-not $OutDir) {
    # Conversions live outside this repo, each as its own git repository.
    $outRoot = $env:RESTORIA_CONVERSIONS
    if (-not $outRoot) { $outRoot = Join-Path (Split-Path $root -Parent) "restoria-conversions" }
    $OutDir = Join-Path $outRoot $slug
}
if (Test-Path $OutDir) {
    [Console]::Error.WriteLine("Refusing to overwrite $OutDir")
    exit 1
}

$shell = Join-Path $root "shell\Restoria.Shell"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Get-ChildItem $shell -Force | Where-Object { $_.Name -notin @("Bin", "obj", "dist") } | ForEach-Object {
    Copy-Item $_.FullName (Join-Path $OutDir $_.Name) -Recurse -Force
}

$bridgeDir = Join-Path $OutDir "Bridge"
New-Item -ItemType Directory -Force -Path $bridgeDir | Out-Null
Copy-Item (Join-Path $root "bridge\silverlight\*.cs") $bridgeDir

$csprojPath = Join-Path $OutDir "$ident.csproj"
Rename-Item (Join-Path $OutDir "Restoria.Shell.csproj") $csprojPath
$csproj = [System.IO.File]::ReadAllText($csprojPath)
$localBridge = @"
    <!-- BRIDGE_SOURCES -->
    <Compile Include="Bridge\BridgeInfo.cs" />
    <Compile Include="Bridge\Http.cs" />
    <Compile Include="Bridge\LocalStore.cs" />
    <!-- /BRIDGE_SOURCES -->
"@
$csproj = [regex]::Replace($csproj, '(?s)<!-- BRIDGE_SOURCES -->.*?<!-- /BRIDGE_SOURCES -->', $localBridge.TrimEnd())
[System.IO.File]::WriteAllText($csprojPath, $csproj)

$productId = [guid]::NewGuid().ToString("B").ToUpperInvariant()
$publisherId = [guid]::NewGuid().ToString("B").ToUpperInvariant()
$projectId = [guid]::NewGuid().ToString("B").ToUpperInvariant()
$assemblyId = [guid]::NewGuid().ToString("B").ToUpperInvariant()

$files = Get-ChildItem $OutDir -Recurse -File | Where-Object {
    $_.Extension -in @(".cs", ".xaml", ".xml", ".csproj") -and $_.FullName -notmatch '\\(Bin|obj|dist)\\'
}
foreach ($file in $files) {
    $text = [System.IO.File]::ReadAllText($file.FullName)
    $text = $text.Replace("Restoria.Shell", $ident)
    $text = $text.Replace("{7C2A9E10-4B6F-4E2A-9C11-8F0D6B3A1E47}", $productId)
    $text = $text.Replace("{C1A0E5B2-7D44-4F18-9A60-2E8B7C5D9F01}", $publisherId)
    $text = $text.Replace("{3E91C4A8-6D20-4B77-8F55-1A2C9D0E4B63}", $projectId)
    $text = $text.Replace("{9B7E2C41-5A83-4D16-B0F2-6C8A1E3D7F90}", $assemblyId)
    $text = $text.Replace('Title="restoria"', "Title=""$display""")
    $text = $text.Replace("<Title>restoria</Title>", "<Title>$display</Title>")
    $text = $text.Replace("<BackTitle>restoria</BackTitle>", "<BackTitle>$display</BackTitle>")
    $text = $text.Replace('Text="restoria"', "Text=""$display""")
    $text = $text.Replace('TokenID="RestoriaShellToken"', "TokenID=""${ident}Token""")
    $text = $text.Replace('Description="Restoria shell"', "Description=""$display""")
    [System.IO.File]::WriteAllText($file.FullName, $text)
}

Copy-Item (Join-Path $PSScriptRoot "Build-Xap.ps1") (Join-Path $OutDir "build.ps1")
Copy-Item (Resolve-Path $ReconPath) (Join-Path $OutDir "recon.json")
if (-not $Fixture) {
    # The conversion is a modified copy of the source, so it carries the upstream license text.
    Copy-Item (Join-Path $root "sources\$slug\$($recon.license.file)") (Join-Path $OutDir "LICENSE")
}

$portNow = As-Array $recon.portNow
$notNow = As-Array $recon.notNow
$table = @("| package | untested | not built |")
foreach ($item in $portNow) {
    $table += "| $item | untested | not opened on device |"
}
$left = @()
if ($notNow.Count -eq 0) { $left += "None." }
foreach ($item in $notNow) { $left += "- $item" }
$checks = @("- [ ] Installs on the Lumia 950")
foreach ($item in $portNow) { $checks += "- [ ] $item" }

$coverage = @"
# $($recon.displayName) coverage

Source: $($recon.source)
Commit: $($recon.commit)
Package: pending
Target: silverlight-xap
License: $licenseLine
Device: unverified

## Verdict

port-xap

$($recon.reason)

## What works

| Area | Status | Evidence |
| --- | --- | --- |
$($table -join "`n")

## Not converted

$($left -join "`n")

## Device check

$($checks -join "`n")
"@
[System.IO.File]::WriteAllText((Join-Path $OutDir "COVERAGE.md"), $coverage.Trim() + "`r`n")

$licenseNote = "Keep the copyright notice and LICENSE with every copy."
if ($recon.license.class -eq "copyleft") {
    $licenseNote = "This is a modified copy, so it stays under $($recon.license.spdx): publish the source with every XAP you share."
}

$readme = @"
# $($recon.displayName)

Windows Phone 8.1 Silverlight XAP. Runs on Windows 10 Mobile and Windows Phone 8.1.

Source: $($recon.source) @ $($recon.commit)

License: $($recon.license.spdx), as the upstream project. See LICENSE. $licenseNote

Build with build.ps1 in this folder. The package is written to dist. What was converted is recorded in COVERAGE.md.
"@
[System.IO.File]::WriteAllText((Join-Path $OutDir "README.md"), $readme.Trim() + "`r`n")

[System.IO.File]::WriteAllText((Join-Path $OutDir ".gitignore"), "Bin/`r`nobj/`r`n")
if (Get-Command git -ErrorAction SilentlyContinue) {
    # An independent repository, so the folder can be pushed to GitHub on its own. No commit is made.
    git -C $OutDir init --quiet
}

& (Join-Path $PSScriptRoot "Test-Coverage.ps1") -Path (Join-Path $OutDir "COVERAGE.md")
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Output "conversion=$OutDir"
exit 0
