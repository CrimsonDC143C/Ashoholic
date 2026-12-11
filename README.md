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
  icon-only mode; **Settings > Dashboard > Tabs & Views** moves it left or right.
  Position belongs to the active profile; icon-only mode is local across profiles.
  Hover an icon for its name
  and, except on Raids & Dungeons, alert count, a short explanation, and where
  to look. Currency cards resize with the available page width. The account
  filter sits beside Settings. The chevron hides currency cards independently
  for each dashboard tab and remembers each tab's choice locally.
- **Roster:** saved character basics, run Ash/Shards, and account currency
  cards. The Soul Ash card adds the current account's known spendable Ash
  and its characters' last-observed Run Ash; unknown amounts are omitted
  without an asterisk. Other currency cards show spendable balances. The Soul
  Ash tooltip also totals each visible account's Run Ash separately; `*`
  marks a partial tooltip total.
  Equipped item level updates from the logged-in character's gear and also
  uses newer Call Board observations; offline characters retain their last
  observation. Hover a character name for observation ages and exact values.
  When the old-information reminder is enabled, `*` beside **Last seen**
  marks characters whose saved information is at least seven days old.
  Hover that value for an explanation; log in to the character to refresh.
  Time-based roster information and reminders are checked every 30 seconds,
  including while the dashboard is closed, without recopying unchanged items.
  **Settings > Dashboard > Tabs & Views** can indent character rows beneath account headers.
  **Settings > Dashboard > Roster Columns** lists selected columns in display order; use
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
  and letters or coin icons for gold. The default is compact display with
  three decimal places, coin icons, and silver and copper hidden in the Roster.
  Balances under one gold then show zero gold. Hover a value for its exact
  amount; formatting does not change saved balances or sorting.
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
  Raid expansion totals count all bosses in raids with at least one watched
  encounter; dungeon expansions do not claim individual boss loot status.
  Selection is saved across reloads. Above each account's characters, **Dng**
  shows the last-observed hourly dungeon count and limit; hover for the next
  observed slot expiry and observation age. An asterisk reminds you that later
  activity may not be included. Ashoholic requests updates at login, on dungeon
  entry or exit, after observed dungeon tracker changes, and after confirmed
  instance resets. Opening the game's **Raid Info** also requests an update.
  Dungeon headers show the last-observed Normal dungeon save when its English
  server name matches the catalogue unambiguously, including known map-name
  variations. The shared Blackrock Spire name is displayed as Upper Blackrock
  Spire, based on the observed Ebonhold entrance; the server does not report a
  separate wing. Lower Blackrock Spire is not offered in the watchlist.
  **Not saved** means the
  last complete reply listed no saved Normal dungeons; Unknown does not mean
  unsaved. The current character's live instance tracker can mark observed
  dungeon bosses **Slayed** while inside the dungeon; these observations are
  temporary and are not synced. Other dungeon boss rows
  still say **Tracked**, a planning reference, not a kill or loot claim. These
  snapshots can be outdated after a reset or further activity.
  **Dungeon widget** toggles a small floating counter for the current account,
  even when the dashboard is closed. Drag it to move it; right-click to lock
  or unlock it. Its position and visibility are
  saved locally. The countdown runs locally, but new activity requires a fresh
  Dungeon Info reply; hover for the observation time. The widget also lists
  the current character's last-observed Normal dungeon saves and boss counts.
  Use the +/- button to hide or show those dungeon rows. The next three
  observed slot timers are shown on the widget; hover for every active timer.
  Its opacity can be adjusted under **Appearance > Customize Theme > Layout**.
  **Encounter widget** opens a separate draggable watchlist for the current
  character. Click its filter to show both categories, raids, or dungeons;
  click a category or instance to expand or collapse it. It follows the
  watchlist's **Group by expansion** setting. The **I** button enables instance
  focus: inside a dungeon or raid it shows all bosses in that instance,
  overriding the filter and watchlist until you leave. Unknown instance names
  show a notice rather than a guessed match. Focus is saved locally and starts
  off for older settings. Raid statuses are loot locks; individual dungeon deaths are
  shown only while observed live in the current dungeon. Right-click the widget background to lock or
  unlock its position; drag its bottom-right corner to resize it, or right-click
  the corner to restore its default width and automatic height. The top-left
  stays fixed when its contents change; long lists scroll with the mouse wheel.
  The +/- button switches between normal rows and shorter compact rows with
  abbreviated statuses; hover entries for their full details. Its opacity
  can be adjusted separately under **Appearance > Customize Theme > Layout**. Both widget
  sliders affect the background and border, not the text.
  Nearby automatic refreshes are combined and spaced at least five seconds
  apart; the last observation remains visible until a complete reply arrives.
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
Open the Warband Bank to observe its items. Inventory and Search All show the
last observed contents once per account; Inventory sync shares that snapshot.
One bag and Categories show one quantity total per item ID across the selected
locations, including Extended and Warband Bank. These totals do not imply
matching item variants; mixed or incomplete variants cannot provide an exact
link or preview. Search All combines quantities per item ID, character and
location, while equipped slots remain separate.
Inventory offers category, combined, and physical-container layouts. Bags shows
the backpack and carried bags; All bags includes the keyring and observed bank
locations. The physical-container layout displays occupied items and reports
free slots per container without showing empty-slot icons. Its initially expanded,
collapsible sections are Carried bags, Personal Bank, Extended Bank and
Warband Bank, with used/total slot counts. The keyring follows the carried
containers without a separate location button. Settings > Inventory > Inventory can hide
keyring items from Inventory and Search All without changing saved data or
ownership totals. Container icons show compact free counts; hover them for names and
capacity, or section headings for observation times. In the category
layout, create custom groups and drag saved icons or an item already
on the game cursor onto a group; real items are not moved. Right-click a custom
heading to rename or delete it, or an assigned item to restore its automatic
category. Empty custom categories and folders appear only in Settings until
they contain matching items. These choices are local to UI profiles, not
character-data sync.
Settings > Inventory > Item Groups provides a two-pane editor, also accessible through
Manage groups in Inventory's Categories view. Use Insert to create an item
category or a parent-only folder. Custom names carry a `(*)` marker in the
collapsible category tree. Click a move icon, then click the new position;
Shift-click a parent to nest inside it, or press Escape to cancel. The Parent
group dropdown also changes nesting. Built-ins can be moved and nested, but
their names and automatic expressions remain protected.
Each row has an eye toggle for hiding/showing that category in Inventory's
Categories layout. Hidden names are dimmed and marked Hidden; descendants of a
hidden parent are marked Parent hidden. They remain editable in Settings.
This does not change assignments, observations, slot totals, One bag, By bag
or Search All. Visibility belongs to the local profile and group exports.
The Items grid contains only manually assigned item IDs, with native-style
icons, hover highlighting and modified clicks, never automatic rule matches
or stack quantities. Holding a real item shows a large plus; drop or click
in Items to assign it; the game cursor is cleared and the real item returns
to its original location.
Right-click an icon to remove its assignment, or use the Items clear button.
An item ID/link can also be entered below the grid. New parent folders have no
Items or Search section; existing mixed groups retain their items and rules.
Deleting a custom group requires confirmation, moves
its subgroups up one level, and returns its manual assignments to automatic
grouping. Built-in item categories can receive manual assignments; parent-only
folders cannot.

Manual assignments always win. Otherwise, the first matching custom group
wins: siblings follow your order and subgroups are checked before their parent.
Each group can have several independently enabled alternative rules. Within
a rule, all populated criteria must match; comma-separated values within a
criterion are alternatives. Rules support name contains, class/subclass,
quality, item-level bounds and item IDs. Unknown required details do not match;
the editor does not request item details automatically. Built-in expressions
include Reagents, Trade Goods, Recipes, Bag, Quiver, Keys, Junk and
Miscellaneous (`NOT gear`). More specific automatic categories precede this
broad Miscellaneous fallback, regardless of visual placement. Hearthstone
requires its name to contain "hearthstone" and observed unique and soulbound
flags to both be true. Carried, personal-bank and equipment slot tooltips can
establish binding; generic bank links cannot. Older or unresolved observations
keep missing flags unknown. Unique metadata may be reused for a matching link;
instance binding is never copied between matching links or item IDs.
Other contains items that do not match any category, including items whose
details are still unknown.

Export a single group, a branch with its subgroups, or all groups using an
ASHG1 copy-and-paste code. Imports preview the hierarchy, rules and item IDs;
review conflicts individually or use Keep all / Replace all. Clicking a group
conflict cycles Keep, Replace and Rename; item conflicts offer Keep or Replace.
Nothing is changed until Apply import, and cancellation leaves settings intact.
These codes retain folder types and category placement, but contain only
configuration, never character inventories. Existing
flat groups and profiles remain compatible. Limits are 64 custom groups,
eight nesting levels, 16 rules per group and 1000 manual assignments; export
codes also use the existing bounded data-only codec. The Settings section list
scrolls when needed so every section remains accessible at minimum size.
Search All includes equipped items and offers auction-style item classes,
item-level range and minimum-quality filters. Expandable item classes have
disclosure markers and indented subclasses. Ctrl-click classes or subclasses to
combine filters; a normal click selects only that class.
Inventory and Equipment use the same account-grouped character picker and select
one character at a time; Search All has an independent,
account-grouped character checklist and a multi-location filter. Long dropdowns
can be scrolled with the mouse wheel or their scrollbar. Warband Bank
is included once per selected account. All characters also includes any
account-only bank snapshot; selecting no characters, locations or item classes
shows no results and explains which selection is needed. The All characters
and All locations choices toggle their complete selections. Clear filters restores
all selections, while opening a result and returning preserves them for the
session. Expanded search-result details close when leaving Search All.
Use Tab or Shift+Tab to move between Search All's name and item-level fields.
Items missing filter information
appear separately as unresolved. Ownership tooltip counts use saved observations
and can be enabled independently inside Ashoholic or on game-wide item tooltips
from the Items page or Settings > Inventory > Inventory.
Shift-click and Control-click use complete item links when available; bank
snapshots with incomplete variants cannot provide an exact link or preview.
Bank refreshes preserve resolved metadata for matching links, including
removal/re-addition through a bounded session-only metadata cache. Load details also
authorizes paced loading of newly observed bank items until logout, with bounded
retries and a 1000-link session limit. Stop this session in Settings > Inventory > Inventory;
unresolved items can still be retried manually. Inventory/Search All provide
an Equipment button, maximize/restore and dropdown choices for layouts, sorting
and search filters. Equipment opened from Inventory shows its selected character.
Equipment provides an Inventory button, follows the Character Pane slot order,
and shows a faded class icon rather than an inaccurate offline character model.
Bottom equipment affixes use separate columns; hover an item to see its full
affix if the available space truncates its label.
Observed empty slots use the game's native slot artwork; unobserved equipment
uses question marks. Clicking an equipped item with missing details requests
the same bounded item-cache lookup used by Inventory.
Character stats are last-observed values and can include temporary effects.
The chevron above the equipment panel collapses or expands the stats panel without
rearranging equipment. The window shrinks or grows on the right; if it is
maximized, the collapsed panel leaves empty space instead.
The Defenses section uses Ebonhold's Versatility and Mastery ratings; older
observations show these as unknown until refreshed or synced from updated addons.
Custom sync requires matching data schema versions on both installations.
For Full sync, an updated installation can import older snapshots, but an older
installation cannot import the newer schema; update both for two-way sharing.
All four Inventory and Equipment resize corners provide drag/reset tooltips and
right-click size reset. Unequipped zero-slot bag positions are hidden in By bag.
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

In **Settings > Accounts & Sharing > Accounts**, choose **Characters** beside an account to see its
saved members. Use **Remove** beside an offline character on the current account
to delete its saved Ashoholic record after confirmation. This does not delete
the WoW character or remove trust. The deletion travels with that account's
next sync; older snapshots cannot restore it. Playing the
character again creates a fresh record. To remove a character from another
account, log in to that account first.

Removing another account also removes trust for characters uniquely associated
with it. Trust is preserved for identities also present on another saved
account and for trusted characters whose account is unknown. A later sync can
import the removed account again.

Use **Note** beside a character to write or clear a note of up to 256
characters on the current account, or view notes from other accounts. Notes
are shared with trusted sync partners. They
remain saved if a character is removed and return for the same character
identity. Hover a roster row to read its full note; the **Notes** column
shows a short preview and can be hidden in **Settings > Dashboard > Roster Columns**.

Settings groups related pages into sidebar categories with tabs. Search still
finds options across every category, and Reset section resets only the active
tab. In **Appearance > Customize Theme**, use the Colors, Fonts and Layout tabs.
Colors are grouped into collapsible Windows & Panels, Buttons, Text & Accents,
Roster, Tabs and Alerts sections. Advanced text styling contains individual
font roles. Layout includes separate background and border opacity sliders for
Settings, Inventory and Equipment, the main window's border opacity, and
independent widget opacity. Window, panel and button border thicknesses can
also be adjusted separately; window thickness includes both floating widgets.
The font dropdowns preview each font
by name. Scroll the list with the mouse wheel or its scrollbar; enable
SharedMedia for its additional fonts. Role fonts can also inherit the global
font. Themes do not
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
default size while keeping its placement and normal scale. The default height
fits the Settings sidebar; the minimum remains 900 x 600. The window stays within the
available screen space using its existing automatic screen-fit scale.
Sidebar buttons and search make room for the scrollbar only when needed.
Settings maximize fills the available screen at that same scale, and Restore
returns to the previous custom size and position. Corners are inactive while
maximized. Normal Settings geometry is saved locally, separately from
profiles and theme strings. Larger account/search lists and scroll areas show
more content; the theme gallery gains columns as it gets wider. Short control
groups retain their existing readable widths. Other windows are not resizable.
Ashoholic's vertical scrollbars match the themed horizontal bars and appear
only when there is more content to scroll.

In **Settings > Accounts & Sharing > Accounts**, use **Rename** beside any account to choose an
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
and Escape behavior. **Alerts** groups reminder toggles under their destination
tabs, with notification style and the test button below. It supports chat,
center-screen or silent tab badges from saved cache/Prestige readiness and
snapshots at least seven days old. Watched raid loot and server-reported lock expiry can still announce
reminders, but do not show a sidebar badge. These are reminders from saved
evidence, not live guarantees about offline characters.
The test alert is identified separately in the Roster sidebar tooltip and its
badge clears after `/reload`.

**Profiles & Sharing** creates, selects, copies and deletes local profiles,
assigned to this character or this account. Changes save automatically.
Choose profiles and copy sources from scrollable lists; copying requires
confirmation before replacing the active profile's settings. Character
assignments override the account default. Editing a shared profile affects
other characters assigned to that same profile on this installation.
Export/import `ASHT1:` theme strings to share appearance, or `ASHP1:` profile
strings to share profile settings, including item groups, sidebar position and
minimap visibility. Importing creates and applies a newly named profile; it
does not overwrite an existing one. Window positions and the temporary
bank-detail loading session remain local and are not included. Account-data sync
intentionally does not copy profiles or other UI preferences. Older theme
strings can still be imported, but their icon choices are ignored. Update
other installations before sharing account data or new theme strings with them.
The larger theme export window keeps the complete string selected for Ctrl+C.
Drag its title bar to move it; use the text area's scrollbar or mouse wheel
to review the string.

Left-click the minimap icon to toggle the roster, right-click for Settings, or
Shift-left-click for Search All. Shift-right-click toggles Equipment, and
Alt-left-drag moves the icon. **Swap** is shown
only for characters on the current account and calls the separate FastSwap addon
only for another character on the current realm. **Settings > Dashboard > Tabs & Views**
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
the steps under **Settings > Accounts & Sharing > Sync**: on **each** account, enter the other online
character's name and click **Trust**, then start the exchange on one account.
Use `Character-Realm` when necessary (realm spaces are removed); a plain name
means the current realm. Same-realm whispers use bare names, including peers
previously saved with a realm suffix. Use **Choose characters** to select one,
several, or all trusted characters, then review the summary and click **Start
sync**.
The picker marks characters **Online** when the client's friend or guild
roster reports them online. Opening the picker refreshes these existing roster
observations and checks them again while it remains open. For other trusted
characters, the picker sends a small availability check at most once per
character every ten seconds while open. A compatible, mutually trusted
Ashoholic client can reply without starting a sync. The **Online** badge from
a reply remains until the picker closes, even if the character logs off in the
meantime. Closing also cancels unsent checks and ignores outstanding replies.
The matching "player not found" chat message is hidden for ten seconds after
an availability check, including if you manually whisper the same character
during that time.
An unmarked character may still be online; addon
whispers, mutual trust or compatible versions may be unavailable. Presence is
session-only and is not included in account snapshots. Ashoholic does not use
`/who` or request friend or guild roster updates.
Keep both characters online until receiving has finished and sending has been
confirmed.

Choose **Full sync** to exchange all supported shared data, or **Custom** to
show category checkboxes. Custom exchanges the selected categories in **both
directions**.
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
format (Full uses sync protocol 2; Custom negotiates selective protocol 4
and requires matching current schema versions). Snapshots over 256 KiB or
50,000 entries use negotiated batches and require updated addons on both accounts.
Snapshots above 2 MiB require both addons to support the newer 4 MiB limit. Updated
peers also negotiate compressed transfers for larger snapshots, processing small
blocks across frames. If compression is unsupported or does not reduce the wire
size, the existing uncompressed transfer is used instead; for an older peer,
fallback waits 10 seconds after the compression check is sent. The complete
snapshot is validated before import; an incomplete or invalid transfer never
partially imports. The total limit is 4 MiB of raw data and 400,000 entries,
with additional bounds on queued and incoming wire data. Larger snapshots are
rejected explicitly. Compression can reduce the number of chunks but does not
increase the sending rate, and its real-world benefit and frame-time impact
depend on the data and client. If one side cannot prepare
its snapshot, it tells the requesting character instead of letting it wait
silently. Each group retains its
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
