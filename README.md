<p align="center">
  <img src="assets/banner.svg" alt="Restoria: an Android head built from Windows Phone panes" width="720">
</p>

<p align="center">
  <b>Bring open-source Android apps back to Windows Phone.</b><br>
  An agent-driven harness that converts Android, Kotlin, Java, and Capacitor repositories into a<br>
  Windows Phone 8.1 Silverlight XAP, then installs it on a Lumia 950 with <code>wdb</code>.
</p>

---

## Contents

- [What Restoria is](#what-restoria-is)
- [Why a Silverlight XAP](#why-a-silverlight-xap)
- [How a conversion works](#how-a-conversion-works)
- [Requirements](#requirements)
- [Quick start](#quick-start)
- [Converting an app](#converting-an-app)
- [The bridge](#the-bridge)
- [COVERAGE.md: the honest record](#coveragemd-the-honest-record)
- [wdb: the Windows Debug Bridge](#wdb-the-windows-debug-bridge)
- [Phone setup](#phone-setup)
- [Scripts](#scripts)
- [Repository layout](#repository-layout)
- [Working with the agent](#working-with-the-agent)
- [Windows 10 UWP](#windows-10-uwp)
- [Roadmap and status](#roadmap-and-status)
- [Troubleshooting](#troubleshooting)
- [Logo](#logo)

## What Restoria is

Restoria is a toolchain and a set of agent rules. You point an agent at an open-source app's git repository. It reads the source, records what it finds, and **reimplements the screens it can** as a native Windows Phone app that calls a small bridge library.

Each result is a standalone folder, **outside this repo** (default `..\restoria-conversions\<slug>\`, its own git repository), that you can put on GitHub by itself. It has its own copy of the bridge, a `build.ps1`, and a `COVERAGE.md` that says what was converted, what was only built, and what was left out.

What Restoria is **not**:

- It is not an Android emulator or compatibility layer. No Android runtime runs on the phone.
- It is not a transpiler. Kotlin and Java are read and rewritten by an agent, one behavior at a time.
- It does not promise that an app converts. A repository that needs OpenGL, the NDK, or hardware APIs the bridge lacks gets a `not-a-fit` verdict, and the work stops with a written reason.

## Why a Silverlight XAP

The target package is a **Windows Phone 8.1 Silverlight XAP**. One file runs on both:

| Phone | Runs the XAP |
| --- | --- |
| Lumia 950 (Windows 10 Mobile) | yes |
| Windows Phone 8.1 devices | yes |

The XAP path uses the Windows Phone 8.1 SDK and 32-bit MSBuild 14, targets `Release|ARM`, and avoids `AppxManifest.xml`. Silverlight 8.1 `WebClient` and `IsolatedStorageSettings` are the only network and storage stacks the bridge uses.

## How a conversion works

```mermaid
flowchart LR
    A[Git repo] --> B[Recon]
    B -->|recon.json + Test-Recon.ps1<br/>+ license gate| C{Verdict}
    C -->|port-xap| D[Scaffold]
    C -->|blocked-uwp / blocked-phase / not-a-fit| X[Blocked COVERAGE.md, stop]
    D --> E[Port portNow behaviors]
    E --> F[build.ps1]
    F --> G[COVERAGE.md<br/>partial, build evidence]
    G --> H[wdb install]
    H --> I[Person tests on phone]
    I -->|device-check skill| J[COVERAGE.md<br/>works, device evidence]
```

1. **Recon** the source repository and write `recon.json`. `tools/Test-Recon.ps1` validates it and gives a verdict. The license is checked first: `tools/Test-License.ps1` proves the declared license against the repo's license file (see [License gate](#license-gate)).
2. **Scaffold** a conversion only when the verdict is `port-xap` (`tools/New-Conversion.ps1`).
3. **Port** only the behaviors named in `portNow`.
4. **Build** with the conversion's `build.ps1` (32-bit MSBuild 14).
5. **Record** the result in `COVERAGE.md` and run `tools/Test-Coverage.ps1`.
6. **Confirm on a phone.** A behavior is `works` only after a person confirms it on a device. A successful build is `partial` with `build:` evidence.

The agent stops after step 6's install. Device results come back through the [`device-check`](.cursor/skills/device-check/SKILL.md) skill.

## Requirements

On the PC:

- Windows 10 or 11.
- Windows Phone 8.1 SDK, which provides 32-bit MSBuild 14 and `AppDeployCmd.exe`.
- Windows 10 SDK, which provides `WinAppDeployCmd.exe` and the IP over USB transport (`IpOverUsbSvc`) that `wdb` uses to talk to the phone.
- PowerShell 5.1 or later.

On the phone:

- A Lumia 950 or a Windows Phone 8.1 device, connected over USB with the screen unlocked.
- Developer mode on. See [Phone setup](#phone-setup).

Check the PC:

```powershell
.\tools\Test-Toolchain.ps1
```

Example output on a ready machine. `uwp-build` and `uwp` stay `missing` until [phase 4](#windows-10-uwp).

```text
msbuild14=ready
wp81=ready
appdeploy=ready
uwp-sdk=ready
uwp-build=missing
uwp=missing
winappdeploy=C:\Program Files (x86)\Windows Kits\10\bin\10.0.17763.0\x86\WinAppDeployCmd.exe
defaultTarget=silverlight-xap
```

## Quick start

Prove the toolchain end to end with the fixture app before converting anything:

```powershell
# 1. Check the harness (builds the fixture and runs every offline check). Must print harness-ok.
.\tools\Test-Harness.ps1

# 2. Build the fixture XAP.
.\tools\Build-Xap.ps1

# 3. Is the phone ready?
.\tools\wdb.ps1 doctor
.\tools\wdb.ps1 devices

# 4. Install and wait until the phone lists the app.
.\tools\wdb.ps1 install shell\Restoria.Shell\dist\Restoria.Shell_Release_ARM.xap -Wait
.\tools\wdb.ps1 launch restoria
```

The shell fixture writes a value with `LocalStore`, reads it back, and shows `shell ok  bridge 1` when the bridge works.

## Converting an app

Ask the agent:

> Convert https://github.com/org/app

The agent follows the [`convert-app`](.cursor/skills/convert-app/SKILL.md) skill. Run by hand, the same steps look like this:

```powershell
git clone https://github.com/org/app sources\app
git -C sources\app rev-parse HEAD                # the commit goes into recon.json

# Write recon.json, then validate it and read the verdict.
.\tools\Test-Recon.ps1 -Path recon.json

# Only for verdict "port-xap":
.\tools\New-Conversion.ps1 -ReconPath recon.json

cd ..\restoria-conversions\app
.\build.ps1
..\..\restoria\tools\Test-Coverage.ps1 -Path COVERAGE.md
```

### `recon.json`

| Field | Rule |
| --- | --- |
| `source`, `commit`, `slug`, `displayName` | Where it came from and what to call it |
| `kind` | `capacitor`, `kotlin`, `java`, `mixed`, `unknown` |
| `verdict` | `port-xap`, `blocked-uwp`, `blocked-phase`, `not-a-fit` |
| `reason` | 20 to 600 characters, names the evidence |
| `portNow` | 1 to 12 behaviors for `port-xap`; empty otherwise |
| `notNow` | Behaviors left out |
| `target` | `silverlight-xap`, `uwp`, `phase-N`, or `none` |
| `phase` | Only with `blocked-phase`, 2 to 6 |
| `license` | `{ spdx, file, class, confirmed }`, see [License gate](#license-gate) |
| `inspected` | Files that were read |

### License gate

A conversion is a modified copy of the source, published as a standalone repo with its XAP. The source's license must allow that.

| `class` | Licenses | Result |
| --- | --- | --- |
| `permissive` | MIT, Apache-2.0, BSD-2/3-Clause, ISC, 0BSD, Zlib, Unlicense, CC0-1.0 | Allowed. The upstream `LICENSE` is copied into the conversion |
| `copyleft` | MPL-2.0, LGPL, GPL, AGPL | Allowed only after the user agrees to publish the conversion with source under the same license (`confirmed: true`) |
| `blocked` | No license file (`NONE`), proprietary, `-NC` or `-ND`, or a Commons Clause style restriction | Verdict must be `not-a-fit` |
| `unreviewed` | Any other license | Verdict must be `not-a-fit` until the user reviews it |

`Test-Recon.ps1` enforces the policy. `Test-License.ps1 -ReconPath recon.json` proves the claim: the clone is at the recon commit, the declared file exists and reads as the declared SPDX license, and no other license file or restriction text is present. `New-Conversion.ps1` runs it and refuses to scaffold on failure. `COVERAGE.md` records `License: <spdx> <class>`. Dual licenses and bundled assets under other terms need the user's review. This is a policy check, not legal advice.

### Verdicts

| Verdict | Meaning | What happens |
| --- | --- | --- |
| `port-xap` | Every `portNow` behavior is screens plus `Http` and `LocalStore` only | Scaffold, port, build |
| `blocked-uwp` | Needs EdgeHTML or a modern web engine | Wait for roadmap phase 4 |
| `blocked-phase` | The needed capability belongs to a later phase | Wait for that phase |
| `not-a-fit` | Native renderer, OpenGL, NDK, or hardware APIs the bridge lacks | Stop |

A non-`port-xap` verdict produces a blocked `COVERAGE.md` (see `tools/fixtures/coverage-blocked.md`) and nothing else.

### Porting style

Screens are rebuilt in XAML with the Windows Phone design language: black or system theme, Segoe WP, a Pivot or Panorama for sections, an ApplicationBar for actions, portrait first. Android calls are replaced with `Restoria.Bridge` calls. A call the bridge lacks becomes a coverage row, not new bridge code, unless roadmap phase 6 is current.

## The bridge

`bridge/silverlight/` is a small C# library. `New-Conversion.ps1` copies its sources into each conversion's `Bridge/` folder, so converted apps build without this repo and **must not** reference `bridge/`. There is no NuGet package.

| Type | Members | Backed by |
| --- | --- | --- |
| `Restoria.Bridge.BridgeInfo` | `Version` (const string) | n/a |
| `Restoria.Bridge.Http` | `GetStringAsync(url)`, `PostStringAsync(url, body, contentType)`, both `Task<string>` | `WebClient` |
| `Restoria.Bridge.LocalStore` | `Set(key, value)`, `Get(key)` | `IsolatedStorageSettings` |

```csharp
using Restoria.Bridge;

try
{
    string json = await Http.GetStringAsync("https://example.com/api/items");
    LocalStore.Set("items", json);
    status.Text = "loaded " + json.Length + " chars";
}
catch (Exception ex)
{
    status.Text = ex.Message;   // the Task faults; show the error text
}
```

Rules for the bridge:

- Apps call only these types. Anything else is a coverage row.
- A method is added only when roadmap phase 6 is current, a coverage row names it, and the app under conversion calls it. One method per change.
- `Http` uses the phone's `WebClient` stack. Whether it handles HTTPS on the Lumia 950 is judged in phase 2. No second TLS client is added before that device result exists.

More detail: [bridge/README.md](bridge/README.md).

## COVERAGE.md: the honest record

Every conversion carries a `COVERAGE.md`. `tools/Test-Coverage.ps1` validates it.

| Status | Meaning | Evidence must start with |
| --- | --- | --- |
| `works` | A person confirmed it on a phone | `device:` |
| `partial` | Built, or seen by tooling, but not confirmed | `build:` or `device:` |
| `unsupported` | Cannot be done with the current bridge | the reason |
| `untested` | Not tried | n/a |

```markdown
| Area | Status | Evidence |
| --- | --- | --- |
| package | partial | build: dist/App_Release_ARM.xap |
| item list | partial | device: wdb saw the package; launch succeeded |
| login | works | device: Lumia 950, 2026-12-12, user report |
```

Only a person's report moves a row to `works`. A passing build is `partial`. `wdb` seeing the package, or `launch` succeeding, is also only `partial` evidence. The validator rejects `works` without `device:` evidence, and `partial` evidence that starts with anything other than `build:` or `device:`. The header's `Device:` line becomes `verified <model>, <date>` when at least one device box is ticked.

## wdb: the Windows Debug Bridge

`tools/wdb.ps1` is the `adb` of this repo. It tells you whether a phone is attached and ready, what it is, what is on it, and it installs, launches, stops, and removes apps. Scripts and agents use it instead of calling `AppDeployCmd`, `WinAppDeployCmd`, or Device Portal directly, because `wdb` already knows their failure modes.

```powershell
.\tools\wdb.ps1 help
```

### Commands

| Command | What it does |
| --- | --- |
| `devices [-Long]` | List attached phones with serial, state, transport, and model. `-Long` adds GUID, USB IDs, and portal URL |
| `get-state` | Print the selected device's state. Exits 0 only when it is `device`; otherwise exits 3 and prints the fix on stderr |
| `info [-Full]` | Model, OS build, battery, RAM, GPU, Wi-Fi, storage. `-Full` adds app counts and is about 5 s slower |
| `wait-for-device` | Block until a phone is ready (`-TimeoutSec`, default 60) |
| `packages [-All]` | Installed user apps. XAP apps carry `xap`. `-All` adds inbox apps |
| `install <xap> [-Method auto\|usb\|mtp] [-Wait]` | Deliver a XAP. `-Wait` polls until the phone lists it (default 120 s) |
| `launch <name\|productId>` | Start an installed app |
| `stop <name\|productId>` | Force-stop an app |
| `uninstall <name\|productId>` | Remove a user app |
| `doctor` | Check the PC and the phone; every problem comes with a fix |

Options: `-Serial <serial|model>` (or env `WDB_SERIAL`) selects a phone when more than one is attached. `-Json` switches any command to machine-readable output. `-TimeoutSec <n>` overrides the wait.

### Example session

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

> .\tools\wdb.ps1 install shell\Restoria.Shell\dist\Restoria.Shell_Release_ARM.xap -Wait
...
install-ok method=usb product={7C2A9E10-4B6F-4E2A-9C11-8F0D6B3A1E47} version=1.0.0.0
```

### Device states

`wdb` combines four sources: USB identity (PnP), the Windows 10 SDK's IP over USB device list, Device Portal over USB (`127.0.0.1:10080`, no login), and MTP.

| State | Meaning | Fix |
| --- | --- | --- |
| `device` | Ready | none |
| `usb-only` | On USB as file transfer, but the developer transport is not visible | Unlock the phone, turn on Developer mode, replug |
| `no-portal` | Visible over IP over USB, Device Portal off | Developer mode on and Device Portal on (Settings, Update & security, For developers) |
| `unauthorized` | Device Portal asked for credentials | Over USB it needs none; for a network address, pair it in For developers |
| `offline` | Windows reports the USB device in a bad state | Replug the cable and unlock the phone |
| `absent` | No phone found | Connect the USB cable and unlock the phone |

Each non-`device` state carries a `hint`. Relay it instead of retrying.

### Installing: `usb` or `mtp`

Device Portal installs `.appx` only, so a **XAP** is delivered one of two ways:

| Method | How | Needs |
| --- | --- | --- |
| `usb` | `AppDeployCmd /installlaunch` over USB | Developer mode, screen unlocked, **phone Wi-Fi off** |
| `mtp` | Copies the XAP to the phone's `Documents` folder | The phone visible in This PC; you then install it on the phone with CMD Injector PacMan |

`-Method auto` (the default) tries `usb`, skips it when the phone's Wi-Fi is on (it would time out with `0x89731B01`), and falls back to `mtp`. On the Lumia 950 turn airplane mode on before a `usb` install; that was verified on the shell fixture. After an `mtp` install, `-Wait` still detects the app once you finish installing it on the phone.

`tools/Deploy-Xap.ps1` is a thin wrapper over `wdb install` with the same behavior.

### `wdb doctor`

```text
> .\tools\wdb.ps1 doctor
OK     ip-over-usb-service: IpOverUsbSvc is running
OK     winappdeploycmd: C:\Program Files (x86)\Windows Kits\10\bin\10.0.17763.0\x86\WinAppDeployCmd.exe
OK     appdeploycmd: C:\Program Files (x86)\Microsoft SDKs\Windows Phone\v8.1\Tools\AppDeploy\AppDeployCmd.exe
OK     device 5100... (Lumia 950 (RM-1104)): state=device transport=usb portal=http://127.0.0.1:10080
WARN   usb-install: Phone Wi-Fi is on (192.168.1.20): AppDeployCmd will time out (0x89731B01). Turn airplane mode on, or use the mtp method.
OK     mtp: visible as 'Lumia 950'; usable for Documents copy
```

It checks the IP over USB service, both deploy tools, each attached phone, whether the `usb` install method can work (`usb-install`), and whether MTP is visible. It exits 1 if any check is `FAIL`.

### Exit codes

| Code | Meaning |
| --- | --- |
| 0 | OK |
| 1 | Failed |
| 2 | Usage error |
| 3 | No ready device |

### Using `wdb` from a script

```powershell
.\tools\wdb.ps1 devices -Json | ConvertFrom-Json

Import-Module .\tools\Wdb.psm1
$device = Get-WdbDevice | Select-Object -First 1
Get-WdbDeviceInfo
Install-WdbXap -Xap .\dist\App_Release_ARM.xap -Wait
```

Exported functions: `Get-WdbDevice`, `Select-WdbDevice`, `Wait-WdbDevice`, `Get-WdbDeviceInfo`, `Get-WdbPackage`, `Find-WdbPackage`, `Start-WdbApp`, `Stop-WdbApp`, `Remove-WdbApp`, `Wait-WdbPackage`, `Install-WdbXap`, `Test-WdbHost`, `Get-WdbStorage`, `Get-WdbXapManifest`, plus parsing helpers used by the tests.

### Testing `wdb`

After changing `tools/Wdb.psm1` or `tools/wdb.ps1`:

```powershell
.\tools\Test-Wdb.ps1           # offline, against tools/fixtures/wdb
.\tools\Test-Wdb.ps1 -Live     # also talks to the attached phone (read-only)
```

## Phone setup

1. Settings, Update & security, **For developers**, turn on **Developer mode**.
2. Turn on **Device Portal** if it is offered.
3. Connect USB and keep the screen unlocked.
4. For `usb` installs, turn **airplane mode on** so Wi-Fi is off.
5. Run `.\tools\wdb.ps1 doctor`.

For the `mtp` method, set the USB connection to file transfer so the phone shows up in This PC. Then install the copied XAP on the phone with CMD Injector PacMan in Deployment mode.

## Scripts

| Script | Purpose |
| --- | --- |
| `Test-Harness.ps1` | Builds the fixture and runs the harness checks. Prints `harness-ok` |
| `Test-Toolchain.ps1` | Reports which toolchains are ready (`msbuild14`, `wp81`, `appdeploy`, `uwp`) |
| `Test-Recon.ps1` | Validates `recon.json`, including the license policy, and prints the verdict |
| `Test-License.ps1` | Proves `recon.json`'s `license` claim against the license file in `sources/<slug>` |
| `Test-Coverage.ps1` | Validates a `COVERAGE.md` |
| `New-Conversion.ps1` | Validates the recon, then scaffolds `..\restoria-conversions\<slug>\` and runs `git init` there |
| `Build-Xap.ps1` | Builds a XAP with 32-bit MSBuild 14, `Release|ARM`. Defaults to the shell fixture |
| `wdb.ps1`, `Wdb.psm1` | The [Windows Debug Bridge](#wdb-the-windows-debug-bridge) |
| `Deploy-Xap.ps1` | Wrapper over `wdb install` |
| `Test-Wdb.ps1` | Tests `wdb` offline; `-Live` adds the attached phone |

`Test-Harness.ps1` must pass before a harness change is finished. A conversion is finished when its XAP exists and `Test-Coverage.ps1` passes.

## Repository layout

| Path | Role |
| --- | --- |
| `assets/` | Logo and banner (SVG source, PNG renders) and `Render-Logo.ps1` |
| `bridge/silverlight/` | The only library converted apps call |
| `shell/Restoria.Shell/` | Fixture that proves the toolchain |
| `sources/<slug>/` | Clone of the app being converted (git-ignored) |
| `..\restoria-conversions\<slug>\` | Standalone converted app, outside this repo, its own git repository |
| `CANDIDATES.md` | Reference list of simple Android apps queued for conversion |
| `tools/` | PowerShell scripts for build, deploy, `wdb`, and checks |
| `tools/fixtures/` | Sample recon, coverage, and `wdb` data for the offline tests |
| `.cursor/rules/` | Rules the agent follows |
| `.cursor/skills/` | The `convert-app` and `device-check` skills |
| `AGENTS.md` | Agent instructions |
| `ROADMAP.md` | Phased plan; do the current phase only |

A converted app is copied so that it builds without this repo. Do not add a project reference from a conversion back to `bridge/`.

## Working with the agent

Restoria is designed to be driven by a coding agent. Its behavior comes from three places:

| File | What it enforces |
| --- | --- |
| [`AGENTS.md`](AGENTS.md) | The loop, the commands, and where code goes |
| [`.cursor/rules/`](.cursor/rules) | `recon-first` (search before adding), `build-loop` (one build path, no retry loops), `coverage` (what `works` means), `device-access` (use `wdb`) |
| [`.cursor/skills/`](.cursor/skills) | `convert-app` (recon to a built XAP) and `device-check` (your phone report to `COVERAGE.md`) |

Typical conversation:

1. You: *Convert https://github.com/org/app*.
2. The agent clones, writes `recon.json`, builds, installs with `wdb`, and tells you what `wdb` saw.
3. You open the app on the phone and report what happened.
4. The agent updates `COVERAGE.md` through `device-check` and picks the next single fix.

Two guardrails matter most: the agent does only the **current roadmap phase**, and it never marks a row `works` from its own evidence.

## Windows 10 UWP

A Windows 10 UWP package (EdgeHTML WebView) stays closed until `tools/Test-Toolchain.ps1` prints `uwp=ready`. Modern Capacitor bundles need it, because an IE-based WebBrowser host cannot run ES modules, `fetch`, or optional chaining. This is roadmap phase 4.

## Roadmap and status

The current phase is recorded at the top of [ROADMAP.md](ROADMAP.md).

| Phase | Goal | Exit |
| --- | --- | --- |
| 0 | Harness: skill, bridge, shell fixture, `Test-Harness.ps1` | `Test-Harness.ps1` exits 0 |
| 1 | First Silverlight conversion using only `Http` and `LocalStore` | `Device: verified` and `Test-Coverage.ps1` passes |
| 2 | HTTPS on the Lumia 950 | Coverage row `works` with `device:` evidence |
| 3 | Local web host for IE-capable bundles | One app opens its start screen on the Lumia 950 |
| 4 | Windows 10 UWP for Capacitor bundles | One Capacitor app installs and opens on the Lumia 950 |
| 5 | List, detail, HTTP port of a Kotlin or Java app | Those rows are `works` with `device:` evidence |
| 6 | One bridge gap at a time | A row names the method and the app calls it |

Phase 0 is complete. The `usb` install path is verified on the Lumia 950 with the shell fixture. Phase 1 is in progress: no conversion has been device-verified yet.

## Troubleshooting

| Symptom | Next step |
| --- | --- |
| `wdb` state is not `device` | Read the `hint` from `.\tools\wdb.ps1 devices` and follow it |
| `0x8973180F` | The screen is locked. Unlock and retry |
| `0x89731B01` | Connection timeout. Developer mode on, **airplane mode on**, unlocked, retry |
| `0x89731810` | Phone not seen. Replug and unlock. If it persists, remove stale Lumia entries in Device Manager |
| `usb: skipped` in install output | Phone Wi-Fi is on. Turn on airplane mode, or accept the `mtp` fallback |
| XAP copied but not installed | Open CMD Injector PacMan on the phone and install it from `Documents`, then rerun with `-Wait` |
| Install rejected | Confirm the XAP has `WMAppManifest.xml` and no `AppxManifest.xml` |
| App opens and closes | Send the first line of the error; the agent will recon that call |
| HTTPS fails | Keep the `Http` call. Roadmap phase 2 owns the fix |
| `msbuild14` or `wp81` not `ready` | Install the Windows Phone 8.1 SDK; the build must use the 32-bit MSBuild 14 |
| `IpOverUsbSvc` not running | `Start-Service IpOverUsbSvc` from an administrator shell, or install the Windows 10 SDK |

## Logo

The mark is an Android head whose dome is cut into two green panes by the cross of a Windows Phone window, with two blue panes beneath as its body. Android green is `#3DDC84`; Windows Phone blue is `#00A4EF`.

| File | Use |
| --- | --- |
| [`assets/logo.svg`](assets/logo.svg), [`logo.png`](assets/logo.png) | Square app icon, 512 x 512 |
| [`assets/banner.svg`](assets/banner.svg), [`banner.png`](assets/banner.png) | Wide header with the wordmark, 1280 x 360 |

The SVGs are the source. The wordmark is drawn as strokes, so it needs no font. After editing an SVG, regenerate the PNGs with `.\assets\Render-Logo.ps1` (headless Edge or Chrome).

Android is a trademark of Google LLC. Windows and Windows Phone are trademarks of Microsoft Corporation. Restoria is an independent project and is not affiliated with either company.
