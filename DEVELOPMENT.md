# Development

Ashoholic targets WoW 3.3.5 and Lua 5.1. The active addon is in
`AddOns\Ashoholic`; `Data\Schema.lua` documents its saved-data contract.

Run these checks from the repository root:

```powershell
python tools\check_lua.py
python tools\check_package.py
```

The first checks addon and test Lua syntax; the second checks manifest paths
and package contents. CI also runs the default entry point of each mocked Lua
suite in `tools`; for example, `lua tools\test_data_layer.lua`. These checks do
not replace in-game testing.

Stable releases are published after CI succeeds for a push to `main`. The
version is read from `Ashoholic.toc`. Existing version tags are not replaced;
choose a new version for each release. The workflow asks GitHub to tag the
CI-tested commit when publishing the release with its ZIP, rather
than pushing the tag before the upload. If publishing fails, check for a
leftover draft or an existing tag before retrying. Use **Package addon → Run
workflow** on `main` to retry. It requires a successful CI run from a push
for the exact commit still on `main`. If the tag already exists without a
published release, verify its commit and complete the release manually.

PTR runs package and Lua syntax checks before publishing. For an existing PTR
release, the ZIP upload must succeed before moving `ptr-latest`. If a later
tag or metadata update fails, rerun the workflow to bring them back in sync.
