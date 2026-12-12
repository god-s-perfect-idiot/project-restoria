param(
    [string]$Project,
    [ValidateSet("Debug", "Release")]
    [string]$Configuration = "Release",
    [ValidateSet("ARM")]
    [string]$Platform = "ARM"
)

$ErrorActionPreference = "Stop"

function Save-Mark {
    param([string]$Path, [int]$Width, [int]$Height)
    if (Test-Path $Path) { return }
    $dir = Split-Path $Path
    if (!(Test-Path $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }
    $bitmap = New-Object System.Drawing.Bitmap $Width, $Height
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.Clear([System.Drawing.Color]::FromArgb(255, 17, 17, 17))
    $brush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 27, 161, 226))
    $side = [Math]::Max(8, [int]($Width / 6))
    $graphics.FillRectangle($brush, [int](($Width - $side) / 2), [int](($Height - $side) / 2), $side, $side)
    $bitmap.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    $brush.Dispose()
    $graphics.Dispose()
    $bitmap.Dispose()
}

if (-not $Project) {
    $beside = @(Get-ChildItem -Path $PSScriptRoot -Filter *.csproj)
    if ($beside.Count -eq 1) {
        $Project = $beside[0].FullName
    }
    else {
        $Project = Join-Path $PSScriptRoot "..\shell\Restoria.Shell\Restoria.Shell.csproj"
    }
}

$Project = (Resolve-Path $Project).Path
$projectDir = Split-Path $Project
Add-Type -AssemblyName System.Drawing
Save-Mark (Join-Path $projectDir "Assets\ApplicationIcon.png") 100 100
Save-Mark (Join-Path $projectDir "Assets\Tiles\FlipCycleTileSmall.png") 159 159
Save-Mark (Join-Path $projectDir "Assets\Tiles\FlipCycleTileMedium.png") 336 336
Save-Mark (Join-Path $projectDir "Assets\Tiles\FlipCycleTileLarge.png") 691 336

# Overrides.targets rejects 64-bit MSBuild. This path is the x86 binary.
$msbuild = Join-Path ${env:ProgramFiles(x86)} "MSBuild\14.0\Bin\MSBuild.exe"
if (!(Test-Path $msbuild)) {
    [Console]::Error.WriteLine("MSBuild 14 x86 not found: $msbuild")
    exit 1
}

& $msbuild $Project "/p:Configuration=$Configuration" "/p:Platform=$Platform" /t:Rebuild /v:minimal
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

$builtDir = Join-Path $projectDir "Bin\$Platform\$Configuration"
$built = @(Get-ChildItem $builtDir -Filter *.xap -ErrorAction SilentlyContinue)
if ($built.Count -ne 1) {
    [Console]::Error.WriteLine("Expected one XAP in $builtDir")
    exit 1
}

$dist = Join-Path $projectDir "dist"
New-Item -ItemType Directory -Force -Path $dist | Out-Null
$out = Join-Path $dist $built[0].Name
Copy-Item $built[0].FullName $out -Force

# MSBuild 14 writes an 8.1-schema manifest and no AppxManifest.xml, and AppDeployCmd
# rejects that ("package does not contain the expected manifest file"). The classic
# 8.0 schema installs through AppDeployCmd and still runs on WP 8.1 and Windows 10 Mobile.
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::Open($out, [System.IO.Compression.ZipArchiveMode]::Update)
try {
    $entry = $zip.GetEntry("WMAppManifest.xml")
    if ($null -eq $entry) {
        [Console]::Error.WriteLine("XAP has no WMAppManifest.xml: $out")
        exit 1
    }
    $reader = New-Object System.IO.StreamReader($entry.Open())
    $manifest = $reader.ReadToEnd()
    $reader.Dispose()
    $manifest = $manifest.Replace("schemas.microsoft.com/windowsphone/2014/deployment", "schemas.microsoft.com/windowsphone/2012/deployment")
    $manifest = $manifest.Replace('AppPlatformVersion="8.1"', 'AppPlatformVersion="8.0"')
    $manifest = [regex]::Replace($manifest, '\s+(SDOptOut|BackUpOptOut)="[^"]*"', '')
    $entry.Delete()
    $fresh = $zip.CreateEntry("WMAppManifest.xml")
    $writer = New-Object System.IO.StreamWriter($fresh.Open(), (New-Object System.Text.UTF8Encoding($false)))
    $writer.Write($manifest)
    $writer.Dispose()
    foreach ($name in @("AppxManifest.xml", "AppxBlockMap.xml", "AppxSignature.p7x", "[Content_Types].xml", "MDILProjectFiles.xml")) {
        $stale = $zip.GetEntry($name)
        if ($null -ne $stale) { $stale.Delete() }
    }
}
finally {
    $zip.Dispose()
}

Write-Output "xap=$out"
exit 0
