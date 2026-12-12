# Ashoholic User Guide

This guide covers the essentials. For more information, use **Settings > Help**
in-game or see the [detailed reference](TECHNICAL_REFERENCE.md).

## Getting started

1. Download Ashoholic from the [main page](README.md) and extract the ZIP into
   your game's `Interface\AddOns` folder.
2. Enable **ProjectEbonhold** and **Ashoholic**, then log in.
3. On a new WoW account, choose a language and preview a theme in the setup
   window. Select **Install** to save both choices and reload the UI.
4. Type `/ash` or left-click the minimap icon to open the dashboard.
5. Log in to your other characters so Ashoholic can observe their data.

Setup is once per WoW account, not per character. If you close it before
selecting **Install**, it returns on your next login. Existing users skip
setup. To change the language at any time, open **Settings > Language**.
If you postpone the reload, the choice takes effect on your next reload or login.
For Russian labels, Ashoholic includes its own Cyrillic-capable PT Sans Narrow
font, licensed under the SIL Open Font License (see `Ashoholic/Fonts/OFL-1.1.txt`).
When updating, copy the complete addon folder, including `Fonts`, then fully
restart the game so it can discover newly installed font files.
WoW's own chat and tooltip fonts are separate; if those still show question
marks, check your client fonts.

Ashoholic shows the **last observed** information. Offline characters may have
older data, and **Unknown** means a value has not been observed—not zero.
Hover values for more details and observation times.

**Total Gold** shows the current account's character pockets and Warband gold.
The tooltip includes an all-account total (even hidden accounts), plus a
breakdown of visible accounts. An asterisk marks a total with missing balances.
Hold **Shift** while hovering any currency card to show explanations and
observation times, including **Balance updated** and **Updated**.

## Find your way around

Use the sidebar to switch pages. Some useful places to start:

- **Roster:** compare characters and click one for more details.
- **Items:** open Inventory, Equipment, or Search All to find saved items.
  Visit a bank on the relevant character to update its observed contents.
- **Progression:** see account-wide Torment access and Prestige information.
- **Activities:** open the Call Board on each character to update its snapshot.
- **Trials:** see observed records and use the leaderboard's **Refresh** button
  for a newer leaderboard snapshot.
- **Raids & Dungeons:** select encounters in the watchlist to compare
  characters and open the floating widgets.

### Raid and dungeon statuses

- **Looted** means a raid boss has an observed loot lock; it does not prevent
  entering or killing the boss. **Available** does not guarantee raid access.
- **Tracked** is a dungeon watchlist entry, not proof of a kill.
  **Slayed** means the live tracker reported that boss dead in the current
  character's dungeon. This observation is temporary and is not synced.
- Dungeon counts and cleared status come from the last observed server reply
  and may be outdated after more activity or a reset.
  Boss rows follow Ebonhold's encounters rather than every possible WoW boss:
  Violet Hold uses First and Second Prisoner, while Zul'Farrak lists Nekrum
  and Sezz'ziz separately. Existing watchlists and presets are upgraded
  automatically; an old Violet Hold prisoner selection selects both slots.

The **Dungeon widget** shows observed dungeon information for the current
account. The **Encounter widget** shows the current character's watchlist.
Its **I** button focuses on the current dungeon or raid, even if it is not
watched; after leaving, the widget returns to the watched list. Unknown
instance names show a notice.

## Customize and share profiles

Open Settings with `/ash settings` or by right-clicking the minimap icon.
Use its search field to find an option.

- **Appearance:** choose or customize a theme.
- **Dashboard:** change roster columns, number formats, and other view options.
- **Inventory > Item Groups:** organize items into custom groups.
- **Accounts & Sharing > Profiles & Sharing:** save, import, or export profiles
  and themes.

Profile sharing is separate from account-data sync: profiles contain settings,
not character data, and account sync does not copy profiles.

## Share data between accounts

Both accounts need to be online with compatible Ashoholic versions. Using the
same version on both is recommended.

1. On **each account**, open **Settings > Accounts & Sharing > Sync**.
2. Enter the other online character's name and click **Trust**. Use
   `Character-Realm` when needed. Trust is configured separately on each side.
3. On either account, click **Choose characters...** and select the trusted
   recipient.
4. Choose **Full sync** or **Custom**, review the exchange summary, and click
   **Start sync**. Custom exchanges the selected categories in both directions.
5. Keep both characters online until sending and receiving finish. Use
   **Open monitor** to see progress and import confirmations. Chat also shows
   transfer starts, received imports, and confirmations from the other character.

Only trust people you know. Sync shares the current account's selected
observations and applicable explicitly chosen account aliases—not profiles or
automatically detected login names. Custom sync requires matching current
schema versions; update both installations if it is unavailable.
Cancelling a sync does not undo imports that have already completed.

Removing another saved account removes local trust for characters uniquely
associated with that account. Shared or unknown identities stay trusted, and
other installations are not changed.

## FastSwap setup

FastSwap is included in the download, but its character-selection hook needs
to be installed separately in each game installation:

1. Close WoW and the Ebonhold launcher.
2. Open `Interface\AddOns\FastSwap` in that game installation.
3. Double-click `Repair-FastSwap.cmd` and follow the instructions.
4. Start Ebonhold with FastSwap enabled and try **Swap**.

Ebonhold updates can replace the hook. If Swap stops at character selection,
close the game and launcher and repeat these steps.

## Troubleshooting

- **A value is Unknown or old:** log in to that character and open the relevant
  source, such as the Call Board, bank, or game's Raid Info. Hover the value
  for its observation time when available.
- **A sync won't start:** check that both characters are online, trust each
  other, and have compatible versions. Review the Sync page and monitor for
  the reported problem. An absent Online badge does not prove a peer is offline.
  A badge based on an addon reply can remain visible until the picker closes,
  even if that peer goes offline.
- **Swap stops at character selection:** repeat the [FastSwap setup](#fastswap-setup).
- **Need help?** Open **Settings > Help > Troubleshooting** to generate a
  diagnostics report. Review it before sharing; it is not sent automatically.

## Commands

| Command | Action |
| --- | --- |
| `/ash` | Open or close the dashboard |
| `/ashoholic`, `/ash roster` | Also open or close the dashboard |
| `/ash settings` | Open Settings |
| `/ash inventory` | Open Inventory |
| `/ash equipment` | Open Equipment |
| `/ash search` | Open Search All |
| `/ash sync [all\|character]` | Sync with all trusted peers or one named peer |
| `/ash sync trust <character>`, `/ash sync remove <character>`, `/ash sync list` | Manage trusted peers |
| `/ash help` | Show available commands |

For additional sync, item-group, and settings details, see
[More Details](TECHNICAL_REFERENCE.md).
