# Conversions

Converted apps are **not** stored in this repo. `tools/New-Conversion.ps1` writes each one to a folder beside it:

```text
projects/
  restoria/                  this repo
  restoria-conversions/
    <slug>/                  its own git repository, ready to push to GitHub
```

Set `RESTORIA_CONVERSIONS` to use a different parent folder, or pass `-OutDir` for a single run. Each conversion folder holds a copy of the bridge sources, `build.ps1`, `COVERAGE.md`, a `LICENSE`, and a fresh `git init` (no commit is made).

`COVERAGE.md` in that folder is the record of what was converted.

Anything left under `conversions/` in this repo is git-ignored.
