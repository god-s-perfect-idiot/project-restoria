---
name: device-check
description: Records a person's Lumia 950 or Windows Phone result in a conversion's COVERAGE.md and chooses the next fix. Use when the user reports what happened on the phone after installing a XAP, such as crashes, blank screens, install errors, or confirmed working behavior.
---

# Device check

Only the user's report moves a row to `works`.

## Update coverage

1. Open `conversions/<slug>/COVERAGE.md`.
2. For each behavior the user confirmed, set `works` with `device: <model>, <date>, user report`. Tick its Device check box.
3. For each behavior that failed, set `partial` with `device: <symptom>` or `unsupported` with the reason.
4. Set `Device: verified <model>, <date>` when at least one box is ticked.
5. Run `tools\Test-Coverage.ps1 -Path conversions\<slug>\COVERAGE.md`.

## Failed install or launch

| Symptom | Next step |
| --- | --- |
| `0x8973180F` | Screen is locked. Ask the user to unlock and retry. |
| Install rejected | Confirm the XAP has `WMAppManifest.xml` and no `AppxManifest.xml`. |
| Opens then closes | Ask for the first line of the error. Recon the page code for that call. |
| HTTPS fails | Keep the `Http` call. Roadmap phase 2 owns the fix. |

Fix one cause per change. Rebuild, rerun `Test-Coverage.ps1`, and ask for another device check.
