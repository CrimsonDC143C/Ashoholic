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

## Task branches

Use short-lived branches for independent tasks, based on the latest `origin/main`.
Explicit PTR tasks instead branch from and target `PTR-main`. The AI creates
local task branches automatically and keeps related follow-ups on the same
unmerged branch; a new conversation message does not require a new branch.

Names use `feature/`, `fix/`, `docs/`, or `chore/` followed by a short lowercase,
hyphenated description, optionally prefixed with an existing issue number:
`feature/inventory-search`, `fix/123-raid-lockout-expiry`.

The AI stops before switching if there are unrelated uncommitted changes.
Committing, pushing, and opening a PR require authorization, which can be
given together, such as "implement this and open a PR." Merge approval is
separate; squash merge is the default for task PRs. Publication requires its
own approval below. No automatic post-merge branch cleanup or checkout changes.
See `AGENTS.md` for the complete AI branch-handling rules.

## Stable releases

Stable publication requires explicit user approval after merging. Approving
a merge or choosing a version does not approve publication.

1. Before merging, agree on the exact version in `Ashoholic.toc`, confirm the
   user's in-game testing, and review the intended package contents.
2. After CI succeeds for a push to `main`, **Package addon** automatically
   builds `Ashoholic.zip` and creates or updates a **draft** release for that
   exact commit. It does not publish. GitHub-generated release notes are a
   starting point: the AI reviews and edits them into an accurate player-facing
   summary before asking for approval. Retrying preparation for the same commit
   preserves edited notes; a new commit refreshes them.
3. The AI checks CI, the draft's commit and ZIP, and its release notes, then
   shows the user the version, commit, check results, release notes, and a
   separate short Discord announcement. Ask once whether to publish this
   specific release. Wait for explicit approval; if the commit or release
   content changes, obtain fresh approval.
4. After approval, run **Publish stable release -> Run workflow** on `main`.
   Enter the approved version without `v` and the full 40-character commit SHA.
   The workflow requires successful push CI for that exact commit, verifies
   that it is still on `main`, and publishes only its existing prepared draft.
   It does not rebuild or overwrite a published release.
5. Wait for verification of the published tag's commit and the public download
   matching the prepared ZIP. Then provide the release link and approved Discord
   announcement for the user to copy/paste. Do not post to Discord automatically.
   Leave branches and the local checkout untouched; no automatic cleanup or PTR
   synchronization.

To dispatch publication from an approved AI session or the command line:

```powershell
gh workflow run publish.yml --ref main -f version="<approved-version>" -f commit="<approved-full-sha>"
```

For preparation failures, use **Package addon -> Run workflow** on `main` to
retry. It requires successful push CI for the exact current commit. Existing
version tags are never replaced: choose a new version for each release.
If publication fails, inspect the release and tag first; publication may have
succeeded before verification failed. Do not blindly retry or delete tags.
If a tag exists without a published release, verify its commit and resolve the
partial release manually.

An active AI session follows this checklist and asks for approval. Repository
instructions do not start an AI session when someone merges independently:
GitHub still prepares the draft, and the approval conversation resumes when
the user next engages the AI.

### Discord announcement style

Use a short version heading, a few concrete player-facing change bullets, a
version-specific download link, and a brief invitation to report bugs. Follow
the user's casual, direct wording rather than marketing copy or a commit log.
Do not invent features, testing results, or promises. Show the exact text for
approval alongside the release notes; deliver the final copy/paste text only
after publication has been verified.

Always give the text in a fenced code block so it can be copied as written.
Put links inside named text, with `< >` around the URL so Discord shows no
preview.

```text
**Ashoholic <version> is out!**

- <Player-facing change included in this release.>
- <Another relevant change, if any.>

Direct download: [Ashoholic v<version>](<https://github.com/CrimsonDC143C/Ashoholic/releases/download/v<version>/Ashoholic.zip>)

Let me know if you stumble upon any bugs.
```

## PTR releases

PTR runs package and Lua syntax checks before publishing. For an existing PTR
release, the ZIP upload must succeed before moving `ptr-latest`. If a later
tag or metadata update fails, rerun the workflow to bring them back in sync.
