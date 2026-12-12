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
- For sideloading: a Lumia 950 or WP 8.1 phone connected over USB, screen unlocked, developer mode on. On the Lumia 950 also turn airplane mode on, or the USB install times out (verified on the shell fixture).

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

Check the phone, then sideload:

```powershell
.\tools\wdb.ps1 devices
.\tools\wdb.ps1 install conversions\<slug>\dist\<Name>_Release_ARM.xap -Wait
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
| `wdb.ps1` | Windows Debug Bridge, the adb for this repo: `devices`, `get-state`, `info`, `wait-for-device`, `packages`, `install`, `launch`, `stop`, `uninstall`, `doctor`. `-Json` for scripts |
| `Deploy-Xap.ps1` | Wrapper over `wdb install`. Tries AppDeployCmd over USB (needs the phone's Wi-Fi off), else copies the XAP to the phone's Documents folder; install it there with CMD Injector PacMan |
| `Test-Wdb.ps1` | Tests `wdb` offline against fixtures; `-Live` also checks the attached phone |

## wdb

`wdb` detects the phone and reads its state before you deploy. It combines USB identity (PnP), the Windows 10 SDK's IP over USB list, Device Portal over USB (`127.0.0.1:10080`, no login), and MTP.

```text
> .\tools\wdb.ps1 devices
List of devices attached
51000000A7CB4A100000000000000000   device       usb      Lumia 950 (RM-1104)

> .\tools\wdb.ps1 info
model:       Lumia 950 (RM-1104)
state:       device (usb, http://127.0.0.1:10080)
os:          Windows 10 Mobile 1709 build 15254.603 arm (Windows.Mobile, MobileCoreProd)
battery:     27% charging=True
storage:     Phone 14.2 GB free of 29.1 GB
```

States: `device` (ready), `usb-only` (file transfer only; turn on Developer mode), `no-portal` (turn on Device Portal), `unauthorized`, `offline`. Each non-ready state prints a fix. Select a phone with `-Serial` or `WDB_SERIAL` when more than one is attached.

Limits: Device Portal installs `.appx` only, so a XAP goes by AppDeployCmd over USB or an MTP copy plus PacMan. AppDeployCmd needs the phone's Wi-Fi off; `wdb doctor` reports this as `usb-install`.

## Windows 10 UWP

A Windows 10 UWP package (EdgeHTML WebView) stays closed until `tools/Test-Toolchain.ps1` prints `uwp=ready`. Modern Capacitor bundles need that package, because an IE WebBrowser host cannot run them. This is roadmap phase 4.

## Status

See [ROADMAP.md](ROADMAP.md). Phase 0 is the harness; later phases add the first conversion, HTTPS on the Lumia 950, a local web host, UWP, and larger Kotlin/Java ports.
