# Development

Ashoholic targets WoW 3.3.5 and Lua 5.1. The active addon is in
`AddOns\Ashoholic`; `Data\Schema.lua` documents its saved-data contract.

Run these checks from the repository root:

```powershell
python tools\check_lua.py
python tools\check_package.py
```

The first checks addon and test Lua syntax; the second checks manifest paths
and package contents. Neither replaces in-game testing. Additional mocked tests
are in `tools`.

Stable releases are published after CI succeeds for a push to `main`. The
version is read from `Ashoholic.toc`. Existing version tags are not replaced;
choose a new version for each release. If publication fails after creating the
tag, investigate and complete the release manually.
