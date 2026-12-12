---
name: convert-app
description: Converts an open-source Android, Kotlin, Java, or Capacitor git repository into a standalone Windows Phone 8.1 Silverlight XAP with a COVERAGE.md. Use when the user asks to convert, port, or bridge a git project or repo URL to Windows 10 Mobile, Windows Phone, Lumia, Silverlight, or a XAP.
---

# Convert an app

Read `ROADMAP.md` first. Convert only what the current phase allows.

## 1. Recon

```powershell
git clone <url> sources\<slug>
git -C sources\<slug> rev-parse HEAD
```

Read the manifest, build files, and entry screens. Search before assuming. Write `recon.json` (fields below) and run:

```powershell
.\tools\Test-Recon.ps1 -Path recon.json
```

| Field | Rule |
| --- | --- |
| `source`, `commit`, `slug`, `displayName`, `kind` | `kind`: capacitor, kotlin, java, mixed, unknown |
| `verdict` | `port-xap`, `blocked-uwp`, `blocked-phase`, `not-a-fit` |
| `reason` | 20-600 chars, names the evidence |
| `portNow` | 1-12 behaviors for `port-xap`; empty otherwise |
| `notNow` | behaviors left out |
| `target` | `silverlight-xap`, `uwp`, `phase-N`, or `none` |
| `phase` | only with `blocked-phase`, 2-6 |
| `inspected` | files read |

Verdict rules:

- `port-xap`: every `portNow` behavior is screens plus `Http` and `LocalStore` only.
- `blocked-uwp`: needs EdgeHTML or a modern web engine. Wait for roadmap phase 4.
- `blocked-phase`: the needed capability belongs to a later phase.
- `not-a-fit`: native renderer, OpenGL, NDK, or hardware APIs the bridge lacks.

If the verdict is not `port-xap`, write a blocked `COVERAGE.md` (see `tools/fixtures/coverage-blocked.md`), run `Test-Coverage.ps1`, and stop.

## 2. Scaffold

```powershell
.\tools\New-Conversion.ps1 -ReconPath recon.json
```

This creates `conversions\<slug>\` with a copy of the bridge, `build.ps1`, `COVERAGE.md`, and `recon.json`.

## 3. Port

Change only `portNow`. Rebuild the screens in XAML with the Windows Phone design language: black or system theme, Segoe WP, a Pivot or Panorama for sections, an ApplicationBar for actions, portrait first. Replace Android calls with `Restoria.Bridge` calls. A call the bridge lacks is a coverage row, not new bridge code, unless roadmap phase 6 is current.

## 4. Build

```powershell
cd conversions\<slug>
.\build.ps1
```

Fix compiler errors at their cause. Do not loop the same build.

## 5. Record and stop

Set `Package:` to the XAP path. Mark built behaviors `partial` with `build:` evidence. Everything else stays `untested`. Run:

```powershell
..\..\tools\Test-Coverage.ps1 -Path COVERAGE.md
```

Run `tools\wdb.ps1 get-state`. If a phone is ready, run `tools\wdb.ps1 install <xap> -Wait`; otherwise relay the `hint` from `tools\wdb.ps1 devices`. Tell the user what `wdb` did and ask them to report what the app does. Stop. Device results go through the `device-check` skill.
