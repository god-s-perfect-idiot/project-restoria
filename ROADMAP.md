current: 1

# Roadmap

Do the current phase only. When its exit line is true, add one to `current` and stop. Do not start the next phase in the same change.

## 0 — Harness

The repo has the skill, the bridge, the shell fixture, and `tools/Test-Harness.ps1`.

Exit: `tools/Test-Harness.ps1` exits 0.

## 1 — First Silverlight conversion

Convert one git repo whose recon verdict is `port-xap`, using only `Http` and `LocalStore`.

Exit: `<conversions root>/<slug>/COVERAGE.md` (outside this repo, default `..\restoria-conversions`) has `Device: verified` and `tools/Test-Coverage.ps1` passes for that file.

## 2 — HTTPS on the Lumia 950

Call the existing `Http.GetStringAsync` on one https URL that the phase-1 app needs. If the phone fails, change `Http` only.

Exit: that coverage row is `works` with `device:` evidence.

## 3 — Local web host

Add a WebBrowser host only for a bundle the recon shows is IE-capable (no ES modules, no `fetch`, no optional chaining).

Exit: one such app opens its start screen on the Lumia 950 (`device:` evidence).

## 4 — Windows 10 UWP

Start only after `tools/Test-Toolchain.ps1` prints `uwp=ready`. This is the EdgeHTML path for Capacitor bundles phase 3 cannot run.

Exit: one Capacitor app installs and opens on the Lumia 950.

## 5 — List, detail, HTTP

Port one Kotlin or Java app whose screens are a list, a detail page, and HTTP. No transpiler.

Exit: those rows are `works` with `device:` evidence.

## 6 — One gap at a time

Add a bridge method only when a coverage row names it and the app under conversion calls it. One method per change.
