---
name: device-check
description: Records a person's Lumia 950 or Windows Phone result in a conversion's COVERAGE.md and chooses the next fix. Use when the user reports what happened on the phone after installing a XAP, such as crashes, blank screens, install errors, or confirmed working behavior.
---

# Device check

Only the user's report moves a row to `works`.

## Update coverage

1. Open `..\restoria-conversions\<slug>\COVERAGE.md` (conversions live outside this repo).
2. For each behavior the user confirmed, set `works` with `device: <model>, <date>, user report`. Tick its Device check box.
3. For each behavior that failed, set `partial` with `device: <symptom>` or `unsupported` with the reason.
4. Set `Device: verified <model>, <date>` when at least one box is ticked.
5. Run `tools\Test-Coverage.ps1 -Path ..\restoria-conversions\<slug>\COVERAGE.md`.

## Look before you ask

Run `.\tools\wdb.ps1 doctor` first. It reports whether the phone is attached, its state, and whether the `usb` install method can work (`usb-install`). `.\tools\wdb.ps1 packages` shows whether the XAP is on the phone, and `.\tools\wdb.ps1 info` gives the OS build and battery for the report. Quote these as `wdb:` evidence; they are `partial`, never `works`.

## Failed install or launch

| Symptom | Next step |
| --- | --- |
| `wdb` state is not `device` | Read the `hint` from `wdb devices`; relay it to the user. |
| `0x8973180F` | Screen is locked. Ask the user to unlock and retry. |
| `0x89731B01` | Connection timeout on the Lumia 950. Developer Mode on, airplane mode on (Wi-Fi off), unlocked, retry. Verified: USB install worked with airplane mode on. `wdb doctor` shows `usb-install: warn` while Wi-Fi is on. |
| `0x89731810` | Phone not seen. Replug and unlock. If it persists, remove stale Lumia entries in Device Manager. |
| Deploy-Xap fell back to MTP | The XAP is in the phone's Documents folder. Install it with CMD Injector PacMan, Deployment mode. Rerun with `.\tools\wdb.ps1 install <xap> -Wait` to detect the install. |
| Install rejected | Confirm the XAP has `WMAppManifest.xml` and no `AppxManifest.xml`. |
| Opens then closes | Ask for the first line of the error. Recon the page code for that call. |
| HTTPS fails | Keep the `Http` call. Roadmap phase 2 owns the fix. |

Fix one cause per change. Rebuild, rerun `Test-Coverage.ps1`, and ask for another device check.
