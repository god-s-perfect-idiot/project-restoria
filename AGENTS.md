# Restoria

Agents convert open-source Android, Kotlin, Java, and Capacitor apps into a Windows Phone 8.1 Silverlight XAP. That XAP is the package a Lumia 950 (Windows 10 Mobile) and a WP 8.1 phone both install.

## Loop

Read `ROADMAP.md` and do only the current phase.

1. Recon the source. Write `recon.json`. Run `tools/Test-Recon.ps1`.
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
.\tools\Deploy-Xap.ps1 -Xap shell\Restoria.Shell\dist\Restoria.Shell_Release_ARM.xap
```

`Test-Harness.ps1` must pass before a harness change is finished. A conversion is finished when its XAP exists and `Test-Coverage.ps1` passes.

## Where code goes

| Path | Role |
| --- | --- |
| `bridge/silverlight/` | The only library converted apps call |
| `shell/Restoria.Shell/` | Fixture that proves the toolchain |
| `sources/<slug>/` | Clone of the app being converted |
| `conversions/<slug>/` | Standalone app the user can put on GitHub |
| `.cursor/skills/convert-app/` | The conversion skill |
| `.cursor/skills/device-check/` | The phone-result skill |

Converted apps are copied so they build without this repo. Do not add a project reference from a conversion back to `bridge/`.
