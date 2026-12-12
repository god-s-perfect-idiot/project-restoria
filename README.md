# Restoria

Restoria turns an open-source Android, Kotlin, Java, or Capacitor git repository into a Windows Phone app. Each converted app lives in its own folder and can be hosted on GitHub separately.

The package is a **Windows Phone 8.1 Silverlight XAP**. Windows 10 Mobile (Lumia 950) runs that XAP, and so does Windows Phone 8.1. Restoria does not emulate Android. An agent reads the source, records what it finds, and reimplements the screens the recon names.

## How it works

1. **Recon** the source repository and write `recon.json`. `tools/Test-Recon.ps1` checks it and gives a verdict.
2. **Scaffold** a conversion only when the verdict is `port-xap`.
3. **Port** only the behaviors named in `portNow`.
4. **Build** with the conversion's `build.ps1` (32-bit MSBuild 14).
5. **Record** the result in `COVERAGE.md` and run `tools/Test-Coverage.ps1`.
6. **Confirm on a phone.** A behavior is `works` only after a person confirms it on a device. A successful build is `partial` with `build:` evidence.

## Bridge

`bridge/silverlight/` is a small C# library that is copied into each converted app. It provides:

- `Http`: HTTP through `WebClient`.
- `LocalStore`: key/value storage through isolated storage.

Converted apps carry their own copy so they build without this repo. They must not reference `bridge/`.

## Repository layout

| Path | Role |
| --- | --- |
| `bridge/silverlight/` | The only library converted apps call |
| `shell/Restoria.Shell/` | Fixture that proves the toolchain |
| `sources/<slug>/` | Clone of the app being converted (git-ignored) |
| `conversions/<slug>/` | Standalone converted app (git-ignored) |
| `tools/` | PowerShell scripts for build, deploy, and checks |
| `.cursor/skills/` | The `convert-app` and `device-check` skills |
| `.cursor/rules/` | Rules the agent follows |
| `AGENTS.md` | Agent instructions |
| `ROADMAP.md` | Phased plan; do the current phase only |

## Requirements

- Windows with the Windows Phone 8.1 SDK and MSBuild 14 (32-bit).
- For sideloading: a Lumia 950 or WP 8.1 phone connected over USB, screen unlocked, developer mode on.

Check your setup:

```powershell
.\tools\Test-Toolchain.ps1
```

## Usage

Ask the agent to convert a repository:

> Convert https://github.com/org/app

You get `conversions/<slug>/` with the source, `COVERAGE.md`, and `build.ps1`. That folder is the app repository. `COVERAGE.md` records what works, what is partial, and what was left out.

Validate the harness and build the fixture:

```powershell
.\tools\Test-Harness.ps1
.\tools\Build-Xap.ps1
```

Sideload to the phone:

```powershell
.\tools\Deploy-Xap.ps1 -Xap conversions\<slug>\dist\<Name>_Release_ARM.xap
```

Then say what happened on the phone. The coverage file is updated from that report.

## Scripts

| Script | Purpose |
| --- | --- |
| `Test-Harness.ps1` | Builds the fixture and runs the harness checks |
| `Test-Toolchain.ps1` | Reports which toolchains are ready (including `uwp=ready`) |
| `Test-Recon.ps1` | Validates `recon.json` and gives a verdict |
| `Test-Coverage.ps1` | Validates a `COVERAGE.md` |
| `New-Conversion.ps1` | Scaffolds `conversions/<slug>/` |
| `Build-Xap.ps1` | Builds a XAP |
| `Deploy-Xap.ps1` | Installs a XAP on a connected phone |

## Windows 10 UWP

A Windows 10 UWP package (EdgeHTML WebView) stays closed until `tools/Test-Toolchain.ps1` prints `uwp=ready`. Modern Capacitor bundles need that package, because an IE WebBrowser host cannot run them. This is roadmap phase 4.

## Status

See [ROADMAP.md](ROADMAP.md). Phase 0 is the harness; later phases add the first conversion, HTTPS on the Lumia 950, a local web host, UWP, and larger Kotlin/Java ports.
