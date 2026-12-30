# Ashoholic: More Details

For installation and everyday use, start with the [user guide](USER_GUIDE.md).

## Sync and privacy

- **Full sync** shares all supported account data. **Custom** shares only the
  selected categories in both directions. Unselected data already received
  on the other account is not deleted.
- Sync shares the current account's observations and applicable chosen account
  aliases. It does not share profiles or automatically detected login names.
  Only trust characters you know.
- **Imported** means you received the other account's snapshot. **Import
  confirmed** means the other character confirmed receiving yours. Check both
  directions; finishing a send alone does not confirm an import.
- Cancelling stops local work, but cannot undo completed imports. The other
  character may still be sending if cancellation cannot be confirmed.
- Custom sync requires matching data schema versions. Updating both
  installations to the same addon version is recommended.
- Removing a saved account removes local trust for characters uniquely
  associated with it. Shared or unknown identities stay trusted, and other
  installations are unchanged.
- An Online badge based on an addon reply can remain visible until the picker
  closes, even if the peer goes offline.

## Inventory and item groups

Inventory and Search All use saved observations. Open the relevant bank to
refresh its contents; use **Load details** when item details are missing.

In **Settings > Inventory > Item Groups**, you can assign items manually or
set automatic rules. Assigning an item changes its Ashoholic group; it does not
move the real item. Manual assignments take priority over automatic rules.
Item Group import codes can include pasted spaces or line breaks.

## Encounters

Raid statuses describe the last received loot information, not whether a
character can enter a raid. Dungeon **Tracked** is a watchlist entry;
**Slayed** is a temporary observation from the current dungeon's live tracker.
**Last seen dead** is session-only history for the current character, with an
observation time; it does not identify a run. Fresh alive reports replace prior
sightings, and a confirmed reset clears that dungeon's history. Nothing is saved
or synced, and matching live rosters take precedence over history.
Dungeon counts are last-observed server information and can become outdated.
Violet Hold uses First and Second Prisoner; Zul'Farrak lists Nekrum and
Sezz'ziz separately. Existing watchlists and presets upgrade automatically:
an old Violet Hold prisoner selection selects both slots.

The Encounter widget follows **Group by expansion** in Raids & Dungeons.
Its **I** button temporarily focuses on the current instance; leaving restores
the watched list.

## Profiles and settings

Profiles can include appearance and other settings, including Item Groups.
Use **Settings > Accounts & Sharing > Profiles & Sharing** to export or import
a profile. Window positions stay local, and account-data sync does not share
profiles.

**Reset section** resets the selected Settings section after confirmation.
For **Customize Theme**, it resets the entire theme, including colors, fonts,
and layout.

## Diagnostics

For Russian labels, Ashoholic includes PT Sans Narrow under the SIL Open Font
License (see `Ashoholic/Fonts/OFL-1.1.txt`). When updating, copy the complete
addon folder, including `Fonts`, and fully restart the game to load new fonts.
WoW's chat and tooltip fonts are separate; check client fonts if they still
show question marks.

If you need help, use **Settings > Help > Troubleshooting** to generate a
diagnostics report. It is not sent automatically; review it before sharing.
Character names, account names, balances, notes, and packet contents are
excluded.

For installation and Swap problems, see [FastSwap setup](USER_GUIDE.md#fastswap-setup).
