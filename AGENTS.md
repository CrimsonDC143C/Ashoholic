# Repository Guide

## Project

Ashoholic is a World of Warcraft addon for Project Ebonhold on WotLK 3.3.5. Its addon manifest targets interface version 30300, so keep addon Lua compatible with Lua 5.1.

## Start Here

- `AddOns/` contains the active addon sources. `AddOns/Ashoholic/` is the main Ashoholic addon; implement new functionality there.
- `AddOns/Ashoholic/Ashoholic.toc` is the active load manifest and shows the main Lua load order.
- `UI/Widgets.lua`, `UI/Theme.lua`, `UI/Model.lua` and `UI/Window.lua` provide the live dashboard's shared widgets, appearance, data adapter and window. Each tab and Settings section has its own file. `UI/Dashboard.lua` coordinates lifecycle and updates.
- `AddOns/Ashoholic/Data/Schema.lua` defines the approved saved-data contract; the `Data/Store*.lua` family initializes, reads, writes, validates, and merges the database. `Data/Encounters.lua` provides dungeon names and expansion mappings. Collectors save basics, run and account currencies, Ebonhold progression and contracts, complete raid loot, Call Board observations, and Trials. All companion access stays in `Integrations/ProjectEbonhold.lua`.
- `AddOns/Ashoholic/Sync/` holds the bounded data-only codec and trusted in-game sharing; imports always go through the public `Data` API implemented by `Data/Store*.lua`.
- `Archive/` contains the old Ashoholic implementation, offline merge, and design preview. They are references, not part of the active addon.
- `vendor/Altoholic/` and `vendor/AdiBags/` are reference sources for inventory and UI behavior, not runtime dependencies. Like `Archive/`, they are excluded from source ZIP exports and release packages.
- `AddOns/FastSwap/` is a separate addon and character-selection hook. Keep its installation helper separate from character-data syncing.

## Live Addon Architecture

Build the live addon to match the approved design preview, but do not package or load preview Lua or sample data in the addon. Keep `AddOns/Ashoholic/` as one addon with one SavedVariables table, `AshoholicDB`; do not split it into DataStore-style addons.

Use these internal layers as files are added or moved:

- `Core/`: startup, events, and slash commands.
- `Data/`: field definitions, saved data, migrations, and the read/write API.
- `Collectors/`: reads WoW and ProjectEbonhold data, then saves it through `Data/`.
- `Sync/`: in-game sharing; writes only through `Data/`.
- `UI/`: main window, shared widgets, and one file per tab.

Data flows Game -> Collectors -> Data -> UI. UI code must not read game data or `AshoholicDB` directly. Only `AddOns/Ashoholic/Data/Store*.lua` modules may create or change `AshoholicDB` records; they share private runtime state, while all callers use the public `Data.*` API. Collectors and Sync must not write `AshoholicDB` except through `Data/`.

Store character records as Account -> Realm -> Character -> information plus last-updated time, regardless of whether data came from logging in or in-game sharing.

`AddOns/Ashoholic/Data/Schema.lua` is the approved data contract: saved layout, field sources, account vs character scope, and rules. Read it before changing saved data, and update it (raising `Schema.VERSION` with a migration when the layout changes) in the same change. Key rules: unknown values are `nil`, never 0; every data group has its own `updatedAt` from `time()` (never save `GetTime()`); merges keep the newer group, not the whole character.

Run currencies, contracts, Echo builds, and raid loot have independent freshness. Raid snapshots are saved only after a complete companion reply, including all chunks; each lock retains its server-reported end time. Dungeon entries show Tracked for catalogue/planning only, never a kill or loot claim. Torment access is account-wide: merge observed unlock evidence across its characters and imports without inventing lower tiers. Only selected Torment difficulty is character-specific. Prestige stores complete server replies, never a mixture of a new result count and an old reward.

Call Board and Trials data are passive observations. The roster shows the newer of the equipped-gear and Call Board item-level observations, with its source timestamp. Sync exports only the current account's character data plus explicitly chosen shared aliases; it never exports settings or a detected login name. Imports validate the full packet and merge each group by timestamp while protecting character GUID changes.

Keep live tab data adapters separate from the dashboard widgets. Update the `.toc` load order with each move. Local profiles/theme strings must not enter character-data sync. FastSwap may warn when its Glue hook is not detected, but must not block a swap on that check alone; launcher updates can overwrite `ebonhold_glue.lua`, so `Sync-FastSwapGlue.ps1` restores it.

## Working Style

- Ask the user before implementing new ideas, features, or design changes that have not already been approved.
- Prioritize user-friendliness and a working, polished product over implementation convenience. Before changing code, consider usability, clarity, empty states, existing behavior, and the likely in-game result.
- Write beginner-friendly Lua with clear names and many explanatory comments, including file purpose, data flow, WoW event timing, and non-obvious logic. Prioritize correct, working code when readability and correctness conflict.
- Keep `USER_GUIDE.md` lightweight, short, and beginner-friendly. Put implementation, automation, and release-process details in `DEVELOPMENT.md` or `TECHNICAL_REFERENCE.md`, not the user guide.

## Branches and Pull Requests

- For each new, independent implementation task, automatically create a local task branch before editing; the user does not need to request or name it. Use one branch per coherent task, not per message or file. Continue related follow-ups on the existing unmerged task branch; after it is merged, use a new branch for further changes.
- Before creating or switching branches, inspect the current branch and working tree. If unrelated uncommitted changes exist, stop and ask how to proceed. Never silently stash, discard, move, or commit them.
- Default to `main` as the base and PR target. Use `PTR-main` only when the task explicitly targets PTR. Fetch the chosen base from `origin` and create the task branch from its up-to-date remote-tracking ref, without tracking the base as the task branch's upstream. If the base cannot be fetched, stop and report the problem rather than silently using a stale ref.
- Name branches `<type>/<short-description>` using lowercase, hyphen-separated words. Use `feature/`, `fix/`, `docs/`, or `chore/`; for example, `feature/inventory-search` or `fix/raid-lockout-expiry`. Include an existing issue number when applicable, such as `fix/123-raid-lockout-expiry`; do not create an issue just to name a branch. Never reset or overwrite an existing branch to reuse its name.
- Automatic local branch creation does not authorize commits, pushes, or opening PRs. Obtain authorization for those actions; a request such as "implement this and open a PR" covers the necessary commits, branch push, and PR creation without separate prompts for each step. It does not authorize merging or publication.
- Remind the user to commit; they are new to Git and want small commits that keep related changes together. Offer a commit, with a suggested short message, as soon as one coherent change works (ideally after their in-game test), and before starting unrelated work on the same branch. Do not let several features pile up uncommitted. A reminder is not authorization to commit.
- When work is ready, summarize the changes and testing status and prepare a focused PR description. Existing local-check permission and in-game testing rules still apply. CI runs automatically on PRs targeting `main` or `PTR-main`.
- Use squash merge by default for short-lived task PRs, but merge only with explicit user approval. Follow the stable release approval procedure separately. Do not automatically delete branches or change the local checkout after merging or publishing.

## ProjectEbonhold Dependency

`vendor/ProjectEbonhold/` is source for the companion in-game addon, not the Ebonhold server backend. Ashoholic calls into its client-side APIs and server request protocol. Work in Ashoholic's own call sites first; inspect the companion source only when an issue depends on an API or protocol detail that cannot be established locally. Do not modify the companion source unless the task explicitly asks for it.

Never call `ProjectEbonhold.onEventReceived` from Ashoholic: it stores one handler per server message ID, so a second registration replaces ProjectEbonhold's own handler. Read its public state and functions, use its `OnChanged` listener APIs, or `hooksecurefunc` its public functions instead. When a needed server reply is handled only privately, `Integrations/ProjectEbonhold.lua` may read it passively with Ashoholic's own `CHAT_MSG_ADDON` listener, ignoring unrecognized layouts. It may also read text shown in ProjectEbonhold's named frames, but only when the meaning is certain (Rule 5 e in `Data/Schema.lua`). Server requests are limited to the exceptions in Rule 5 of `Data/Schema.lua`; item windows may initiate ordinary client item-cache queries only on explicit user action, including limited retries in a user-started batch.
## Versioning and Publishing

- Before pushing a release-bound change or publishing a release, read the current branch and `## Version:` in `AddOns/Ashoholic/Ashoholic.toc`. Raise the version question early enough to include any approved bump in a release-bound commit or PR merge.
- Ask the user whether to bump the addon version and which exact version to use; suggest a branch-appropriate next version. Wait for their answer before proceeding unless they already explicitly chose a version or confirmed no bump for this publication. Do not bump automatically or ask again for an already confirmed publication.
- The manifest version is manual and is not changed automatically by package builds. When handing off a push for the user to perform, include the version reminder if it has not been resolved.
- Before merging addon changes into `main`, update the version so it is part of the merge. Suggest it by size: a bigger update raises the middle number and drops the last (`1.2.2` to `1.3`); a small update raises the last number (`2.1.4` to `2.1.5`, or `3.1` to `3.1.1`). The user confirms the size and number.
- The version to edit is `## Version:` in `AddOns/Ashoholic/Ashoholic.toc`; the package and publish workflows read it from there. `AddOns/FastSwap/FastSwap.toc` has its own version, raised only when FastSwap changes. Before editing, search for any other place that has gained a hardcoded addon version.
- Before merging development work into `main` for a stable release, confirm the final version and review manifests and package entries for files that are not intended for the release.
- Confirm the user's in-game testing before a stable release. After a merge to `main`, follow the draft-first procedure in `DEVELOPMENT.md`: inspect CI and the prepared draft for the exact merged commit, review its ZIP and release notes, and prepare a short Discord announcement. Do not treat merge approval or version approval as publication approval.
- Show the user the version, commit, check results, release notes, and exact Discord announcement; explicitly ask whether to publish. Never publish or dispatch `publish.yml` without approval for that release and commit. If the commit or release content changes, ask again. Do not ask again for an unchanged release that already has explicit publication approval.
- After approval, run `Publish stable release` on `main` with the approved version and full commit SHA. Wait for its result and verify the published tag, release, and public ZIP before reporting success. On failure, inspect what succeeded before retrying; never overwrite a published version or assume a failed run means nothing was published.
- After successful publication, give the user the release link and approved Discord text to copy/paste. Do not send it to Discord automatically. Leave branches and the user's local checkout alone: no post-release switching, pulling, branch deletion, or PTR synchronization unless separately requested.
- Discord release posts should follow the user's examples: a short heading such as "**Ashoholic 3.1 is out!**", a few concrete player-facing change bullets, a version-specific download link, and a simple closing such as "Let me know if you stumble upon any bugs." Keep the tone casual and direct, without marketing language, generic AI-style introductions, exaggerated claims, or invented changes. Do not copy the longer introductory addon overview into every release post; use only the changes actually included in that release.
- Always give Discord text in a fenced code block, with links embedded in text and `< >` around the URL so no preview shows: `Direct download: [Ashoholic v3.2](<https://github.com/CrimsonDC143C/Ashoholic/releases/download/v3.2/Ashoholic.zip>)`.

## Validation

- The user performs testing in-game by default. After implementing a change, provide concise in-game verification steps and wait for the user's results.
- Ask for explicit permission before running tests or validation checks, including syntax checks, package checks, and ad hoc or mocked test scripts. Do not run them unless the user approves or explicitly requests them.
- Report checks as not run when permission has not been granted; do not imply that in-game behavior has been verified without the user's confirmation.

Available checks, to run only with the user's permission:

- `python tools/check_lua.py` parses tracked Ashoholic Lua files with a Lua 5.1 compiler, excluding vendored companion source. It checks syntax, not runtime behavior, and requires `luac5.1` or a Lua 5.1 `luac` on PATH.
- `python tools/check_package.py` checks tracked addon manifests, referenced files, and package contents.

When changing load behavior, check the relevant `.toc` file and preserve its ordering and referenced paths.
