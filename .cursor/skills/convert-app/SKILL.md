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
| `license` | `{ spdx, file, class, confirmed }`, see the license gate below |
| `inspected` | files read |

Verdict rules:

- `port-xap`: every `portNow` behavior is screens plus `Http` and `LocalStore` only.
- `blocked-uwp`: needs EdgeHTML or a modern web engine. Wait for roadmap phase 4.
- `blocked-phase`: the needed capability belongs to a later phase.
- `not-a-fit`: native renderer, OpenGL, NDK, or hardware APIs the bridge lacks.

### License gate

Restoria copies the source, modifies it, and publishes the result (source and XAP) as a standalone repo. Do this check before anything else in recon. Read the license file in the clone, not the GitHub badge. Record it in `recon.json`:

```json
"license": { "spdx": "MIT", "file": "LICENSE", "class": "permissive", "confirmed": false }
```

| `class` | Licenses | What happens |
| --- | --- | --- |
| `permissive` | MIT, Apache-2.0, BSD-2/3-Clause, ISC, 0BSD, Zlib, Unlicense, CC0-1.0 | Allowed. The upstream `LICENSE` is copied into the conversion. |
| `copyleft` | MPL-2.0, LGPL, GPL, AGPL | Allowed only if the user accepts publishing the conversion with source under the same license. Ask with `AskQuestion`. Set `confirmed: true` only after they say yes. |
| `blocked` | `NONE` (no license file), `PROPRIETARY`, any `-NC` or `-ND` license, or a permissive text with a Commons Clause or similar restriction | Verdict must be `not-a-fit`. No scaffold. |
| `unreviewed` | Any SPDX id not listed above (EUPL, CC-BY-SA, custom text) | Verdict must be `not-a-fit`. Tell the user which license it is and let them decide. |

A repo with no license file is `NONE`: copyright law then reserves everything, so do not convert it. Dual licenses, per-directory licenses, and bundled assets (icons, fonts, art) under other terms need the user's review. Put those assets in `notNow` unless their license is also allowed.

Then run the proof. It reads `sources\<slug>`, checks the commit, and fails when the license file does not match the declared `spdx`:

```powershell
.\tools\Test-License.ps1 -ReconPath recon.json
```

`Test-Recon.ps1` enforces the policy (class vs verdict). `Test-License.ps1` checks the claim against the files. `New-Conversion.ps1` runs both and refuses to scaffold if either fails.

If the verdict is not `port-xap`, write a blocked `COVERAGE.md` (see `tools/fixtures/coverage-blocked.md`), run `Test-Coverage.ps1`, and stop.

## 2. Scaffold

```powershell
.\tools\New-Conversion.ps1 -ReconPath recon.json
```

This creates `..\restoria-conversions\<slug>\` with a copy of the bridge, `build.ps1`, `COVERAGE.md` (with a `License:` line), `recon.json`, the upstream `LICENSE`, and its own `git init`. Keep that `LICENSE` in the conversion. The folder is outside this repo (`RESTORIA_CONVERSIONS` changes the parent); never put a conversion inside it. Pick the next app from `CANDIDATES.md`.

## 3. Port

Change only `portNow`. Rebuild the screens in XAML with the Windows Phone design language: black or system theme, Segoe WP, a Pivot or Panorama for sections, an ApplicationBar for actions, portrait first. Replace Android calls with `Restoria.Bridge` calls. A call the bridge lacks is a coverage row, not new bridge code, unless roadmap phase 6 is current.

## 4. Build

```powershell
cd ..\restoria-conversions\<slug>
.\build.ps1
```

Fix compiler errors at their cause. Do not loop the same build.

## 5. Record and stop

Set `Package:` to the XAP path. Mark built behaviors `partial` with `build:` evidence. Everything else stays `untested`. Run:

```powershell
..\..\restoria\tools\Test-Coverage.ps1 -Path COVERAGE.md
```

Run `tools\wdb.ps1 get-state`. If a phone is ready, run `tools\wdb.ps1 install <xap> -Wait`; otherwise relay the `hint` from `tools\wdb.ps1 devices`. Tell the user what `wdb` did and ask them to report what the app does. Stop. Device results go through the `device-check` skill.
