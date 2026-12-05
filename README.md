# 🍷 Ashoholic - Ebonhold Roster

[![Download latest PTR build](https://img.shields.io/badge/Download-latest%20PTR%20build-blue?style=for-the-badge)](https://github.com/CrimsonDC143C/Ashoholic/releases/download/ptr-latest/Ashoholic-PTR.zip)

The rolling PTR prerelease is refreshed automatically after successful pushes to `PTR-main`.

## Setting up Swap

Swap requires the included FastSwap addon and its character-selection hook in
each game installation. Close WoW and the Ebonhold launcher, open the installed
`Interface\AddOns\FastSwap` folder, and double-click `Repair-FastSwap.cmd`.
Follow its instructions and read the result. Alternatively, open PowerShell in
that folder and run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Sync-FastSwapGlue.ps1 -Force
```

Restart WoW with FastSwap enabled. Ebonhold updates can replace the hook; if
Swap stops at character selection, close WoW and repeat the steps above. See
**Settings > Help** in Ashoholic for diagnostics and these instructions. Hook
detection is only a hint: the marker may be hidden or left over from an older
session, so a detected marker does not guarantee that the current hook works.

<!-- [![Download Latest Release](https://img.shields.io/github/v/release/CrimsonDC143C/Ashoholic?label=Download&style=for-the-badge&color=blue)](https://github.com/CrimsonDC143C/Ashoholic/releases/latest/download/Ashoholic.zip)

**A highly customizable character, gold, and Soul Ash tracker for Project Ebonhold (WotLK 3.3.5).**

Tired of logging into 10 different alts just to check your gold, Soul Ash, or raid lockouts? Ashoholic gives you a beautiful, unified dashboard of your entire account's progress in one single window.

Whether you are a hardcore prestige grinder, an altoholic, or someone who multiboxes across multiple accounts, this addon was built for you.

## Special Thanks & Credits

Ashoholic was originally a fork of [Altoholic](https://www.wowace.com/projects/altoholic) by Thaoky, modified for Ebonhold by Crimson, with contributions and large UI overhaul courtesy of MarkusLastu.

## Key Features

*   **Comprehensive Character Tracking**
    *   **Soul Ash Breakdown:** Tracks your *Run*, *Unspent*, and *Committed* Soul Ash separately. Hover over the Soul Ash column to see a detailed breakdown.
    *   **World Tour Lockouts:** Instantly see if your characters are locked to 10-man or 25-man raids (Naxxramas, Obsidian Sanctum, Eye of Eternity) with clear icons and detailed tooltips.
    *   **Reset Costs & Gold:** Automatically scrapes your current Raid Reset Cost from the game client and tracks total gold across all characters.
    *   **Location & Last Seen:** Know exactly where you left your alts and how long ago you played them.
*   **Multi-Account Sync:** Share account snapshots in game with trusted characters. See all your characters, across all your accounts, in one list.
*   **Fully Customizable UI:** 
    *   15+ built-in themes.
    *   Full RGBA color picker for every element.
    *   Font choices for the title, column headers, and roster row types. 
    *   Drag-and-drop column reordering and resizing.
    *   Save your own custom themes.
*   **Prestige Automation:** Hooks into the Ebonhold Prestige Service to automatically wipe your active Soul Ash tracking the moment you prestige.

## Screenshots

![Main Roster UI](images/main-roster.jpg)

*The main dashboard with class-colored names, account grouping, and totals.*

![Theme Options](images/themes-tab.jpg)
![Customization Options](images/customize-tab.jpg)

*Pick between preset themes or customize your own, featuring full color pickers and opacity sliders.*

![Multi-Account Sync](images/sync-tab.jpg)

*The Sync tab, which explains how to set up multi-account merging.*

## Installation

1.  Download [Ashoholic.zip](https://github.com/CrimsonDC143C/Ashoholic/releases/latest/download/Ashoholic.zip) from the button above.
2.  Extract it into `Ebonhold\Interface\AddOns\`. The zip contains three addon folders: `Ashoholic`, `FastSwap`, and `SharedMedia`. Each has its own `.toc` file.
3.  Launch Ebonhold with `Ashoholic.bat` at least once to install the FastSwap character-selection hook. FastSwap will not switch characters until the hook has been synced. Launch with the batch file again after Ebonhold updates.
4.  Make sure you have the **ProjectEbonhold** addon enabled.
5.  Log in and type `/ash` or `/ashoholic`, or left-click on the minimap icon, to open the roster! -->

## Commands

### Live roster, raids and progression

Use `/ash` or `/ashoholic` to open the live window.

- **Navigation:** use the sidebar to switch pages. Its bottom button toggles
  icon-only mode; **Settings > Tabs & Views** moves it left or right. Both
  choices are remembered locally across profiles. Hover an icon for its name
  and, except on Raids & Dungeons, alert count. Currency cards resize with
  the available page width. The account filter sits beside Settings.
- **Roster:** saved character basics, run Ash/Shards, and account currency
  cards. The Soul Ash card adds the current account's known spendable Ash
  and its characters' last-observed Run Ash; unknown amounts are omitted
  without an asterisk. Other currency cards show spendable balances. The Soul
  Ash tooltip also totals each visible account's Run Ash separately; `*`
  marks a partial tooltip total.
  Equipped item level updates from the logged-in character's gear and also
  uses newer Call Board observations; offline characters retain their last
  observation. Hover a character name for observation ages and exact values.
  **Settings > Tabs & Views** can indent character rows beneath account headers.
  **Settings > Roster Columns** lists selected columns in display order; use
  the up/down arrows to reorder them. Unselected columns follow alphabetically.
  First-time users see Level, Item level, Run Ash, Run Shards, Gold, Notes,
  Location, and Last seen by default.
  You can also drag a Roster column header to the highlighted divider; the
  Character column stays first. Left-click a header to sort, right-click it
  to choose visible columns, or drag its edge to resize. Drop outside the
  headers or press Escape to cancel a move.
  Click a character for its parked-run details: offering bonus,
  offerings remaining this run, Soul Anchor, active live Echo loadout, and
  selected/highest unlocked Torment. Hover a detail row for its source and age.
- **Numbers & Currency:** choose full or compact display for each currency,
  and letters or coin icons for gold. Optionally hide silver and copper in
  the Roster; balances under one gold then show zero gold. Hover a value for
  its exact amount; formatting does not change saved balances or sorting.
- **Icons:** show or hide currency-card and class icons independently and
  choose their sizes (10-24 pixels). Defaults are 24 pixels for currency
  cards and 22 pixels for class icons across character displays. Currency
  icons sit beside the title and value, so changing their size does not
  move the text vertically.
- **Progression:** account-wide Torment unlock ladders,
  alongside account Prestige count, committed Ash progress, and the next
  server-reported Essence reward. Access is shared by all characters on the
  account; selected difficulty remains character-specific. Higher,
  instance-only Torments retain their actual names rather than being capped at X.
- **Raids & Dungeons:** select encounters in the watchlist to compare saved
  characters. Raid names, boss IDs and loot metadata come from
  ProjectEbonhold's catalogue. **Looted** means the character has an active
  boss loot lock; it does not prevent entering the raid. **Available** means
  no active loot lock was reported, not that the raid is accessible. Hover a
  status for its observation age and, when looted, remaining lock time.
  Search the selection tree by group, instance, or boss; during a search,
  selection buttons act on matches, including collapsed matches. Save named
  local watchlist presets and load them to replace the current selection.
  Clearing the watchlist or updating or deleting a preset requires confirmation. Sort order and
  optional collapsible expansion grouping are remembered across reloads.
  Selection is saved across reloads. Dungeon names come from Ashoholic's
  catalogue; **Tracked** means a planning/watchlist reference only, not a kill,
  loot, completion, accessibility or weekly-lockout claim.
- **Activities:** the latest Hero's Call Board snapshots, rewards and reset
  times, with shared objectives displayed once per account. Open the Call Board
  on each character to collect them. The overview separates free ready claims
  from completed claims that cost gold; it does not check affordability. Filter
  the overview and activity list by character, cadence, reported currency
  reward or claim cost. Select individual characters or whole accounts in the
  grouped character menu; no selection shows all characters. Selected accounts
  retain their newest shared objectives, even when observed by another
  character. The character filter also limits cache progress, weekly reward
  rails and board notices, and hides accounts without selected characters.
  Filters last for the current session. Each account groups outdated board
  warnings into one line; hover for the affected characters and resets.
  Affected objectives remain unknown until the board is opened again.
- **Trials:** saved Champion and Crusader bests, ranks and their independent
  observation ages. The **Leaderboard** view shows the current season and requests each Trial and Champion
  class the first time you select it; **Refresh** requests a newer snapshot.
  It shows the rows returned by the server and their observation age. Hover a
  row for its exact score and rank. Leaderboard snapshots are session-only and
  are not synced. The companion's leaderboard stays open if it was already open.
  Viewing a relevant board or completing a ranked Trial also updates your personal
  record. Practice runs are excluded. Team size stays Unknown if the companion
  did not provide an unambiguous value.
- **Freshness:** run currencies, offerings/anchor, Echo builds, Torment,
  Prestige and raid loot keep independent timestamps. Offline characters
  retain their last observations; missing observations display **Unknown**,
  not zero. Raid locks become available when their reported end times pass.

Ashoholic observes the companion's normal updates. The companion requests
Prestige, Torment and contracts on entering the world, and requests Echo slots
after its active-slot update. Opening the companion's Prestige panel obtains a
fresh Prestige reply. The dashboard updates automatically when observations
arrive and periodically redraws saved snapshots.
The existing once-per-session currency request on opening `/ash` is unchanged;
Trials leaderboard requests occur on the first selection of a board and when
you press its Refresh button.
Raid loot updates normally arrive at login and after a new lock; Ashoholic does
not request them. Open the game's **Raid Info** on a character to ask the
companion for a fresh update if necessary. No Prestige, offering, anchor,
difficulty or build-switch actions are performed by Ashoholic.

The Soul Anchor display uses its saved place, not the Spirit Healer's relative
"here/elsewhere" wording. **Echo build** means the active live loadout, not a
highlighted wishlist. Prestige rewards come from a complete server snapshot;
older replies without reward fields leave those values Unknown.

Schema migrations preserve existing data, including previous window options.
Warband bank gold is account-wide and remains Unknown
until an extended-bank update reports it. Torment access accumulates observed
unlocks without inventing lower tiers.
Optional Call Board, Trial and sync data fill only after their sources are
observed or imported.

### Live settings and integrations

Open **Settings** in the live window or use `/ash settings`. Themes, custom
presets, colors/alpha, fonts, density, spacing,
icons, resizable/reordered columns, two-key sorting, tabs, account colors and
collapse preferences are saved locally. Use Shift + mouse wheel to scroll
wide roster columns. Account filters exclude hidden accounts from live pages
and tooltip breakdowns. Currency and gold cards show the current account;
their tooltips also show totals across all accounts, including hidden ones.
The current character is selected on first opening each session; later clicks
keep their selection.

Use the search field above the Settings section list to find individual
options by name or keyword (for example `font`, `compact ash` or `silver`).
Select a result to open its section, scroll to the option and briefly highlight
it. If another choice is needed first, Settings highlights the next step
instead of changing that choice. X or Escape clears the search.
The muted **Search** hint is shown inside the empty field and disappears while typing.

In **Settings > Accounts**, choose **Characters** beside an account to see its
saved members. Use **Remove** beside an offline character on the current account
to delete its saved Ashoholic record after confirmation. This does not delete
the WoW character or remove trust. The deletion travels with that account's
next sync; older snapshots cannot restore it. Playing the
character again creates a fresh record. To remove a character from another
account, log in to that account first.

Use **Note** beside a character to write or clear a note of up to 256
characters on the current account, or view notes from other accounts. Notes
are shared with trusted sync partners. They
remain saved if a character is removed and return for the same character
identity. Hover a roster row to read its full note; the **Notes** column
shows a short preview and can be hidden in **Settings > Roster Columns**.

In **Customize Theme**, the font dropdowns preview each font by name. Scroll
the list with the mouse wheel or its scrollbar; enable SharedMedia for its
additional fonts. Role fonts can also inherit the global font. Themes do not
change icon, roster column, or number and currency preferences; profiles can
save those preferences as part of a complete setup. Choosing a built-in theme
restores its colors and the default font, opacity, scale and roster layout.
Alert badge backgrounds and numbers have separate colors in **Customize Theme**;
choose contrasting colors to keep the count readable.
Selection rows use themed checkboxes; a dash means only part of a group is selected.
The main dashboard and Settings are resizable. Drag any corner of the
dashboard to adjust its size without changing text scale; right-click a
corner to reset to the 1320 x 720 default, also its minimum. The diagonal
corner grips follow the window border color and brighten on hover. Extra space
expands its tab layouts and scroll areas. Their bottom edges align with the
sidebar, with footers and horizontal scrollbars below them. Footer text may
shrink to fit when a theme uses large fonts. The dashboard keeps its
window-scale preference and automatic screen fitting. Maximize fills the available screen,
and Restore returns to the previous normal size and position. On small
screens or at a large window scale, maximize may reduce the scale enough to
fit the minimum layout. Resizing a Nexus-docked dashboard first detaches it.
Normal dashboard geometry is saved locally, separately from profiles and theme
strings; older saved positions remain in use until a new geometry is saved.

In Settings, drag any corner to adjust width and
height without enlarging its text; right-click a corner to reset to the
900 x 600 default size while keeping its placement and normal scale. That
default is also the minimum for this first pass. The window stays within the
available screen space using its existing automatic screen-fit scale.
Settings maximize fills the available screen at that same scale, and Restore
returns to the previous custom size and position. Corners are inactive while
maximized. Normal Settings geometry is saved locally, separately from
profiles and theme strings. Larger account/search lists and scroll areas show
more content; the theme gallery gains columns as it gets wider. Short control
groups retain their existing readable widths. Other windows are not resizable.
Ashoholic's vertical scrollbars match the themed horizontal bars and appear
only when there is more content to scroll.

In **Settings > Accounts**, use **Rename** beside any account to choose an
alias, including accounts received through sync. Chosen aliases are shared
with trusted sync partners; automatically detected login names remain local.
The card marked **(current)** also has **Restore default** to restore its
original account name.
Use **Remove** to delete another account's saved snapshot from this installation
after confirmation. Trust and other installations are unchanged, so a later
sync can import the account again.
The color picker accepts RGB values (0-255), alpha as a percentage, and
hexadecimal RGB or RGBA. Copy and Paste share colors between Ashoholic pickers
for the current session; Class uses the current character's class color.

**Tabs & Views** also controls login opening, combat hiding, position locking
and Escape behavior. **Alerts** supports chat, center-screen or silent tab
badges from saved cache/Prestige readiness and snapshots at least seven days
old. Watched raid loot and server-reported lock expiry can still announce
reminders, but do not show a sidebar badge. These are reminders from saved
evidence, not live guarantees about offline characters.

**Profiles & Sharing** creates, selects, copies and deletes local profiles,
assigned to this character or this account. Changes save automatically.
Choose profiles and copy sources from scrollable lists; copying requires
confirmation before replacing the active profile's settings. Character
assignments override the account default. Editing a shared profile affects
other characters assigned to that same profile on this installation.
Export/import `ASHT1:` theme strings to share appearance; account-data sync
intentionally does not copy profiles or other UI preferences. Older theme
strings can still be imported, but their icon choices are ignored. Update
other installations before sharing account data or new theme strings with them.
The larger theme export window keeps the complete string selected for Ctrl+C.
Drag its title bar to move it; use the text area's scrollbar or mouse wheel
to review the string.

The minimap icon opens the roster; right-drag it to move it. **Swap** is shown
only for characters on the current account and calls the separate FastSwap addon
only for another character on the current realm. **Settings > Tabs & Views**
can hide the Swap buttons without disabling FastSwap. FastSwap's own
character-selection hook lives in `ebonhold_glue.lua` in the game folder.
**Ebonhold launcher updates replace that file with a stock
copy, which silently removes the hook**: Swap then logs out but does not pick
the character. Follow [Setting up Swap](#setting-up-swap) to restore it.
`-InstallTask` points the Ebonhold
shortcuts at a watcher that re-syncs automatically whenever `ebonhold.dll` or
`ebonhold_glue.lua` changes. The hook waits for the requested name while the
character list finishes loading and checks it again before entering. If the
character cannot be selected safely, it stops at character selection.
If Nexus is enabled, its Character Roster tab opens the live roster
beside its panel; drag the roster to detach it.

### Sharing accounts in game

Both WoW accounts must be online with compatible Ashoholic versions. Follow
the steps under **Settings > Sync**: on **each** account, enter the other online
character's name and click **Trust**, then start the exchange on one account.
Use `Character-Realm` when necessary (realm spaces are removed); a plain name
means the current realm. Same-realm whispers use bare names, including peers
previously saved with a realm suffix. Use **Choose characters** to select one,
several, or all trusted characters, then review the summary and click **Start
sync**. You can also start a single exchange from **Manage sync characters**.
Keep both characters online until receiving has finished and sending has been
confirmed.

Choose **Full sync** to exchange all supported shared data, or **Custom** to
show category checkboxes. Custom exchanges the selected categories in **both
directions**, including when starting from **Manage sync characters**.
Selecting only Character notes exchanges notes and
cleared notes without sending Call Board, raid or currency snapshots.
Full is the default when the UI is first built; these choices are session-only.
The existing slash commands start Full exchanges.

The **Exchange summary**, directly above the start button, shows the recipients,
included categories and actual outgoing explicitly chosen account names
(including names assigned to other known accounts). Full sync has an expandable
category list; longer recipient lists can also be expanded. Account groupings
in the picker use saved observations and do not prove ownership or online
status. Reset aliases are labelled as resets, never as the local default name.
The other account may return additional explicitly chosen aliases.
The summary stays in the window, not chat.

Unchecked categories are removed before encoding, reducing data chunks rather
than merely hiding received data. They do not erase copies already received.
Character exchanges still include small identity and removal/restore records;
a removed or recreated character must not inherit obsolete observations.
For matching identities, excluded groups and their observation times stay
unchanged. A newly discovered character without Character details has unknown
level, gold, location and last seen until those details are shared. Equipped
Call Board item level belongs to **Call Board**, while equipped-gear item
level belongs to **Character details**, because the board value comes
from that independently timestamped observation.

The progress area shows send and receive chunks separately for each peer.
**Open monitor** shows the same exchanges in a separate resizable window.
Both lists put exchanges actively sending or receiving chunks first, followed
by queued transfers. Other exchanges that have transferred chunks follow in
the order they most recently began transferring; exchanges that have never
transferred chunks appear alphabetically afterward. Individual chunks do not
change the order. A stopped card keeps its recency below active and queued
transfers.
Both views show elapsed time and live countdowns for peer replies, account
replies, import confirmations and cancellation confirmations. A queued version
check shows its queue position; its 10-second reply countdown begins only
after the check is sent. The receive inactivity countdown resets only when a
new chunk arrives and is shown when receiving stalls. Elapsed time stops when
the exchange has no remaining work and starts over on retry.

The send chunk count means messages were submitted for sending, not that the
other character received them. Only **Import confirmed** confirms that the
complete snapshot was received and imported.

During sending and while waiting for import confirmation, updated peers
periodically exchange small response checks.
Once a peer has responded to a check, 30 seconds without another response
pauses that peer's outgoing snapshot and shows **Peer not responding**. Other
peers continue. If the peer responds after the pause, or if its addon session
changed, the old send stops instead of resuming potentially lost chunks. If
it remains unresponsive, the send stops after 2 minutes paused. Retry sends a
fresh snapshot once remaining exchange work has finished; completed imports
are not undone. This check cannot prove the peer disconnected or confirm
individual chunks arrived.

Both installations need the updated addon for response checks. If the first
check receives no answer, Ashoholic cannot distinguish an older addon from an
unreachable peer, so it displays that checks are unavailable and retains the
existing sending behavior rather than blocking older peers.

Incomplete snapshots stay in session memory, not saved character data. After
30 seconds without a new chunk, receiving shows **Stalled - no progress** and
hides its completion estimate. A new chunk clears the stalled state and
resets the inactivity timer; duplicate chunks do not. After 2 minutes without
progress, the incomplete receive is discarded. Late chunks for that expired
transfer ID are ignored for 15 minutes. Other peers and the outgoing direction
continue independently; **Retry** becomes available once the exchange has no
remaining work. There are no automatic retries.

Cancellation and reload/logout also discard incomplete snapshots. Retrying
sends a new complete snapshot, not a continuation of the previous chunks.
Each direction imports independently only after its full snapshot is received
and validated. Completed imports are not undone. Peer version checks, account
reply waits and import-confirmation timeouts retain their existing durations.

Completion estimates are approximate and may be unavailable, especially while
waiting for a reply or import confirmation. **Cancel** stops local work for that peer
and asks an updated peer to stop its remaining work; it reports whether the
peer confirmed. An older or unreachable peer may continue sending, and an
already completed import cannot be undone. After cancelling locally, start
sync on that character to allow the peer to send again. The character that
received the cancellation accepts a fresh version check from the cancelling
character, so starting on both characters is unnecessary. Old checks and late
chunks remain blocked until a fresh exchange starts or the 15-minute block
expires.

Updated peers exchange protocol and schema versions over a separate control
prefix. Before initiating a sync, Ashoholic waits up to 10 seconds after each
peer's check is sent. A compatible reply starts that exchange immediately;
other peers are checked independently. A peer that does not reply is skipped
and can be retried. Silence may mean the peer is older, offline or not trusting
this character, not necessarily that it is offline. For an older peer, use
**Send anyway** in Full mode and confirm to start the original protocol without a reply.
Custom requires matching updated peers and never offers a Full fallback;
update both installations before using it.
Incoming requests from trusted older peers continue to work. A reported
protocol mismatch is not sent a snapshot; update the addons and retry. If an
import reports the same account ID on both sides, copied SavedVariables cannot
distinguish the accounts. Preserve backups and use separate account identities;
the guide never resets them.

**Manage sync characters** groups trusted peers and characters from other saved
account snapshots. A trusted peer without a unique
known account appears under **Unknown account**. On each account, explicitly
trust the characters you recognize; use Remove there to revoke trust. Grouping
is not proof of ownership and never automatically trusts a name. To discover a
new character, log into it first, then sync again using an already trusted
character. Both accounts must still trust each other's currently online
characters.

Equivalent commands are `/ash sync trust Character`, `/ash sync remove Character`,
`/ash sync list`, `/ash sync Character` and `/ash sync all`. Trust is local and
must be configured on both accounts. The game-provided whisper sender is the
trust boundary; this is not cryptographic authentication. Only the current
account's snapshots are shared, not settings or saved copies of other accounts.
Explicitly chosen account aliases (including for other known accounts) also
travel with Full sync, or Custom with Shared account names selected, so they
can spread between installations. Older local aliases
must be renamed again to share them; automatically detected login names are
never sent. Restoring a default sends a reset, not the local default name.
Transfers are chunked and throttled and use a compact text
format (Full uses sync protocol 2; Custom negotiates selective protocol 3
and requires matching current schema versions). Use the same updated addon on both installations. Large
accounts with many Call Board activities can still take a few minutes. An
account snapshot over 256 KiB is rejected rather than partially imported. If
one side cannot prepare its snapshot, it tells the requesting character instead
of letting it wait silently. Each group retains its
original observation time, and an older group never overwrites a newer one.
Keep the computers' clocks reasonably synchronized, since freshness comparisons
use their wall-clock times.

The old offline merge is no longer supported. Existing offline exports in
SavedVariables are preserved but ignored. When updating an existing
installation, old `OfflineMerge.ps1`, `Sync\Offline.lua`, and
`Sync\OfflineInbox.lua` files can be removed; the old inbox may contain private
account snapshots. The FastSwap installation helper remains separate.

### Redacted diagnostics

Open **Settings > Help > Troubleshooting** and click **Generate diagnostics
report...**. Review the report, click **Select all**, then press **Ctrl+C** to
copy it for a support request. Nothing is uploaded, sent to chat or synced;
generating a report does not initiate server requests or transfers. Reports
are not saved and the report window's text is cleared when closed.

The report includes addon/client versions, schema version, relevant addon
availability, FastSwap hook evidence, account/character counts, aggregate
observation age buckets and up to 20 session sync exchanges with fixed status
codes and chunk counts. Peer labels are temporary and do not identify their
accounts. A detected FastSwap marker does not prove that swapping works.
Age buckets are not proof that reset-sensitive data is still valid, and
group health only checks the presence/container/timestamp, not every field.

Character/account names, aliases, realms, IDs, notes, balances, builds, exact
observation times, raw errors and packet contents are excluded. The report is
built from approved fields, not by dumping saved data and redacting afterward.
Review the technical counts and statuses too before choosing to share them.

### Developer checks

`lua tools\test_live_dashboard.lua`, `lua tools\test_live_raids.lua` and
`lua tools\test_data_layer.lua` exercise live UI and data paths with mocked WoW
APIs. They do not validate rendering or server behavior in the game client.
`lua tools\test_live_dashboard.lua --settings-resize` covers Settings corner
resizing, size reset, maximize/restore and page reflow.
`lua tools\test_data_layer.lua --settings-window` checks its local geometry
validation and migration.
`lua tools\test_live_dashboard.lua --dashboard-resize` covers dashboard
resizing, tab viewports, maximize/restore and docking handoff.
`lua tools\test_live_dashboard.lua --scrollbars` checks themed vertical bars,
visibility, wheel scrolling and theme repainting.
`lua tools\test_data_layer.lua --dashboard-window` checks dashboard geometry
validation and migration.
`lua tools\test_data_layer.lua --selective-sync` focuses on category filtering,
identity-only imports, excluded-group preservation and two-way Custom requests.
`lua tools\test_live_dashboard.lua --sync-settings` covers the Sync controls.
`lua tools\test_live_dashboard.lua --account-cards` checks account-card
renaming, restoring the current account's default name, and list layout.
`lua tools\test_live_dashboard.lua --settings-search-profiles` covers option
search and profile selection/copying; `lua tools\test_live_dashboard.lua --dialog`
checks the shared editor's sizing and scrolling callbacks.
`lua tools\test_data_layer.lua --diagnostics` checks report redaction and
read-only collection; `lua tools\test_live_dashboard.lua --diagnostics` checks
the report window and copy controls.
The original design preview is archived as reference only and is not included
in the addon.

<!-- *   `/ash` or `/ashoholic` - Toggles the main roster window.
*   `/ash config` or `/ashoholic config` - Opens the settings menu directly.
*   `/ash memory` - Collects Lua garbage and reports addon memory before and after collection. Run between repeated test batches to check whether retained memory keeps growing; this does not measure the game client's native memory or font cache.
 -->
## Feedback & Issues

If you find any bugs, have feature requests, or want to share your custom themes, please open an **Issue** here on GitHub! 

**Hope you enjoy!** 
— ML
