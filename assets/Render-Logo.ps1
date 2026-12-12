# Renders assets\logo.svg and assets\banner.svg to PNG with headless Edge or Chrome.
# The SVGs are the source of truth; run this only after editing them.
$ErrorActionPreference = "Stop"
$browser = @(
    "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
    "$env:ProgramFiles\Google\Chrome\Application\chrome.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $browser) { [Console]::Error.WriteLine("Edge or Chrome not found."); exit 1 }

function Render([string]$Svg, [string]$Png, [int]$W, [int]$H) {
    $url = ([Uri](Join-Path $PSScriptRoot $Svg)).AbsoluteUri
    $out = Join-Path $PSScriptRoot $Png
    & $browser --headless --disable-gpu --hide-scrollbars --default-background-color=00000000 `
        --window-size="$W,$H" --screenshot="$out" $url | Out-Null
    if (!(Test-Path $out)) { [Console]::Error.WriteLine("Render failed: $Png"); exit 1 }
    "$Png ${W}x$H"
}

Render "logo.svg" "logo.png" 512 512
Render "banner.svg" "banner.png" 1280 360
