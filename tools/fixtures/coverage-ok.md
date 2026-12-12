# Sample coverage

Source: https://example.com/fixture.git
Commit: 0123456789abcdef
Package: pending
Target: silverlight-xap
License: MIT permissive
Device: unverified

## Verdict

port-xap

Harness sample.

## What works

| Area | Status | Evidence |
| --- | --- | --- |
| package | partial | build: dist/Sample_Release_ARM.xap |
| shell screen | untested | not opened on device |

## Not converted

- network — left for a later pass

## Device check

- [ ] Installs on the Lumia 950
- [ ] shell screen
