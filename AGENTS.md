# Restoria

Agents convert open-source Android, Kotlin, Java, and Capacitor apps into a Windows Phone 8.1 Silverlight XAP. That XAP is the package a Lumia 950 (Windows 10 Mobile) and a WP 8.1 phone both install.

## Loop

Read `ROADMAP.md` and do only the current phase.

1. Recon the source. Check its license allows the port (`license` block in `recon.json`). Write `recon.json`. Run `tools/Test-Recon.ps1` and `tools/Test-License.ps1`. A repo with no license, or a non-commercial, no-derivatives, or unreviewed one, is `not-a-fit`. Copyleft needs the user's yes.
2. Scaffold only when the verdict is `port-xap`.
3. Change only the behaviors named in `portNow`.
4. Build with the conversion's `build.ps1` (32-bit MSBuild 14).
5. Update `COVERAGE.md` and run `tools/Test-Coverage.ps1`.
6. Stop. Device results come back through the device-check skill.

A behavior is `works` only after a person confirms it on a phone. Build success is `partial` with `build:` evidence.

## Commands

```powershell
.\tools\Test-Harness.ps1
.\tools\Test-Toolchain.ps1
.\tools\Build-Xap.ps1
.\tools\wdb.ps1 devices
.\tools\wdb.ps1 install shell\Restoria.Shell\dist\Restoria.Shell_Release_ARM.xap -Wait
```

`Test-Harness.ps1` must pass before a harness change is finished. A conversion is finished when its XAP exists and `Test-Coverage.ps1` passes.

## Phone access

`tools/wdb.ps1` (Windows Debug Bridge) is the adb for this repo. It reports whether a phone is attached and ready (`devices`, `get-state`), what it is (`info`), what is installed (`packages`), and delivers and launches apps (`install`, `launch`, `stop`, `uninstall`). `doctor` explains what to fix. Use it instead of calling `AppDeployCmd`, `WinAppDeployCmd`, or Device Portal directly. The rule is `.cursor/rules/device-access.mdc`; `tools/Deploy-Xap.ps1` wraps `wdb install`.

## Where code goes

| Path | Role |
| --- | --- |
| `bridge/silverlight/` | The only library converted apps call |
| `shell/Restoria.Shell/` | Fixture that proves the toolchain |
| `sources/<slug>/` | Clone of the app being converted |
| `..\restoria-conversions\<slug>\` | Standalone app, outside this repo, its own git repository (`RESTORIA_CONVERSIONS` overrides the parent) |
| `CANDIDATES.md` | Reference list of simple Android apps queued for conversion |
| `.cursor/skills/convert-app/` | The conversion skill |
| `.cursor/skills/device-check/` | The phone-result skill |
| `tools/wdb.ps1`, `tools/Wdb.psm1` | Device detection and deploy (adb-style CLI and module) |

Converted apps are copied so they build without this repo. Do not add a project reference from a conversion back to `bridge/`.
