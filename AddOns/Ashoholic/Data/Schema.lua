--[[
================================================================================
 Data/Schema.lua - THE DATA CONTRACT
================================================================================

 WHAT IS THIS FILE?
   This is the blueprint for everything Ashoholic saves. It describes:
     - the shape of the saved table (AshoholicDB),
     - where every value comes from (WoW, ProjectEbonhold, or a calculation),
     - which values belong to the whole account and which to one character,
     - the rules every other file must follow.
   At the bottom are small helper functions that create new, empty records in
   the right shape, so no other file has to build them by hand.

 WHO USES IT?
   Only the Data layer (the files in Data/) reads and writes saved data:

       Game -> Collectors -> Data (follows this blueprint) -> UI

   - Collectors read WoW and ProjectEbonhold, then hand values to Data/.
   - In-game Sync also hands values to Data/.
   - The UI only asks Data/ for values. It never reads AshoholicDB itself.

 WHEN IS IT LOADED?
   Stage 2 loads this file after Core/Bootstrap.lua. Data/Store.lua follows it and
   prepares AshoholicDB; Collectors/Character.lua then saves the current
   character's basic information through that Data layer.

================================================================================
 1. THE SHAPE OF AshoholicDB
================================================================================

 WoW saves AshoholicDB in
     WTF\Account\<ACCOUNT>\SavedVariables\Ashoholic.lua
 so every WoW account has its own copy. Each copy holds its own account and,
 later, copies of your other accounts received through in-game syncing.
 Text in <angle brackets> below is an example, not a real key.

 AshoholicDB = {
     schemaVersion = 53,             -- which version of this blueprint the data uses
     myAccountId   = "<random ID>",  -- the account this copy of the file belongs to
     sharedAccountNames = {          -- explicitly chosen aliases only
         [accountId] = {
             name = "<chosen alias>", -- or reset = true, with no name
             updatedAt = time(), revision = 1, origin = "<renaming account ID>",
         },
     },

     accounts = {
         ["<random ID>"] = {         -- one entry per WoW account we know about
             name       = "<alias>", -- the name shown in the UI; you can rename it
             currencies = { ... },   -- GROUP: account-wide currencies
             prestige   = { ... },   -- GROUP: account-wide Prestige progress
             torment    = { ... },   -- GROUP: account-wide unlock evidence
             warband    = { ... },   -- GROUP: account-wide Warband bank gold
             warbandItems = { ... }, -- GROUP: observed account-wide bank items
             dungeonHour = { ... },  -- GROUP: observed rolling dungeon entries
             characterRevisions = {  -- deletion/restore history, keyed by GUID
                 ["<guid>"] = { revision = 1, deleted = true, updatedAt = time() },
             },
             characterNotes = {      -- user-written notes, keyed by GUID
                 ["<guid>"] = { text = "...", revision = 1, updatedAt = time() },
             },
             realms = {
                 ["<realm name>"] = {
                     ["<character name>"] = {
                         basics     = { ... },   -- GROUP
                         equipment  = { ... },   -- GROUP: equipped item level
                         gear       = { ... },   -- GROUP: last-observed equipped item links
                         stats      = { ... },   -- GROUP: latest-observed stats
                         bags       = { ... },   -- GROUP: carried bag contents and capacity
                         keyring    = { ... },   -- GROUP: keyring contents
                         personalBank = { ... }, -- GROUP: observed personal-bank contents
                         run        = { ... },   -- GROUP
                         contracts  = { ... },   -- GROUP: offerings and Soul Anchor
                         echoBuild  = { ... },   -- GROUP: active live Echo loadout
                         torment    = { ... },   -- GROUP: character-selected tier
                         raids      = { ... },   -- GROUP
                         dungeons   = { ... },   -- GROUP: observed Normal dungeon saves
                         activities = { ... },   -- GROUP
                         questLog   = { ... },   -- GROUP
                         trials = {
                             champion = { ... }, -- GROUP
                             crusader = { ... }, -- GROUP
                         },
                     },
                 },
             },
         },
     },

     settings = {
         language = "<locale>",     -- fixed Ashoholic language, optional
         setupPending = true,       -- only present on a new account until Install
         ...                        -- other local UI preferences; never synced
     },
 }

================================================================================
 2. THE RULES
================================================================================

 Rule 1 - Unknown is nil, never 0.
   If we do not know a value, we leave it out (nil). We never write 0 as a
   guess, because 0 is a real amount and would lie to you.
   Example: right after /reload, ProjectEbonhold reports Prestige values as 0
   until the server answers. We wait until it says the value is known.

 Rule 2 - Data lives in "groups", and every group has updatedAt.
   A group is a small table of values that arrive from the same place at about
   the same time (for example "basics" or "run"). Every group has:
       updatedAt = time()   -- when the values were read from the game
   A group is missing (nil) until we have received it at least once.

   IMPORTANT: never save GetTime(). GetTime() counts seconds since the computer
   started, so it means nothing after a restart. time() is the real clock in
   seconds, which works across sessions and accounts. If ProjectEbonhold gives
   a "seconds left" value, convert it: resetAt = time() + secondsLeft.

 Rule 3 - When merging, the newer group wins, one group at a time.
   When data from another account arrives, compare each
   group's updatedAt. Keep whichever is newer. Do not replace a whole character
   at once, except when a newer basics group proves it is a different GUID.
   A copied group keeps its original updatedAt, so the UI always shows how old
   the information really is. Delayed local observations also cannot overwrite
   a group with a newer observation time.
   Exception: account Torment unlock evidence is a union of observed true
   unlocks, with the newest observation time. Observing another character's
   smaller achievement set must not erase the account's higher access.
   Character deletion and restoration revisions belong to the owning account.
   Newer updatedAt wins, with revision breaking ties in the same second;
   logging in creates a restored revision without recovering old groups.
   Character notes are manually entered, shared with the owning account, and
   retained after character removal. An empty text is a synced clear; newer
   updatedAt wins, then revision, then text as a deterministic tie-breaker.

 Rule 4 - Only Data/ writes AshoholicDB.
   Everything else hands values to Data/. This keeps all saving in one place.

 Rule 5 - Never call ProjectEbonhold.onEventReceived.
   ProjectEbonhold keeps exactly ONE handler per server message
   (vendor/ProjectEbonhold/projectebonhold.lua, line 351). If Ashoholic
   registered a handler for a message, it would silently REPLACE
   ProjectEbonhold's own handler and break that part of ProjectEbonhold.
   Instead, Collectors use, in order of preference:
     a) ProjectEbonhold's public state and functions (e.g. PrestigeService),
     b) its listener APIs (Callboard.OnChanged, Trials.OnChanged),
     c) hooksecurefunc on its public functions (runs after them safely),
     d) Ashoholic's own CHAT_MSG_ADDON listener, which reads a server reply
        that ProjectEbonhold also receives but handles privately. Reading
        never replaces a handler. Only Integrations/ProjectEbonhold.lua does
        this, and it ignores any message whose layout it does not recognize.
     e) Text that ProjectEbonhold shows in its own named frames, read only
        at a moment when its meaning is certain (the Soul Ash tree's bottom
        bar right after a successful Apply). Any unexpected text is ignored.
   Ashoholic observes and does not send server requests, except for the
   following. When the user clicks Accept, Claim or Claim all on the
   Activities page, Integrations/ProjectEbonhold.lua may call the Call
   Board's own Accept or Claim function for the logged-in character; never
   automatically. A claim that costs gold is confirmed by the user first.
   One click on Accept list may accept a saved list's contracts, and one
   click on Accept all the contracts under one heading (asking first when
   there are more than five): one request
   at a time, each after the previous answer, stopping when the server says
   the character is too far, dead or the quest log is full.
   The same page may, only on a click, abandon a contract (the quest log's
   own abandon, after confirming) or travel to its discovered waystone.
   Opening that page also asks for fresh Call Board data with the Call
   Board's own request (read only), at most once every ten seconds.
   Integrations/ProjectEbonhold.lua may also ask for the Soul Ash tree's loadout
   reply once per UI session (see the currencies group below), and may request
   a Trials leaderboard when the user first selects an uncached board or
   explicitly presses Refresh. The raid collector may request Raid Info at
   login, on dungeon entry/exit, after a dungeon tracker change, and after a
   confirmed instance reset. Requests are coalesced and at least five seconds
   apart. Leaderboard rows are temporary display data,
   not saved or synced character records.
   The Encounter widget may ask ProjectEbonhold to travel to a discovered
   waystone, only when the user clicks its waystone button.
   The item windows may also initiate ordinary client item-cache lookups when
   the user explicitly requests one item or starts a controlled batch. A batch
   may retry a limited number of times, but opening or hovering in the item
   windows must not start Ashoholic's own automatic background lookups.
   Explicitly pressing Load details (or enabling its Inventory session control)
   also authorizes paced loading of newly observed bank items until logout.
   That session has bounded distinct links and retries, can be stopped in
   Settings, and never reconstructs missing item-variant fields.
   These are client item queries, not ProjectEbonhold operation requests.

 Rule 6 - Daily and weekly data saves its reset time.
   Groups with daily or weekly counts save when they reset (resetAt, a time()
   value). Once that time has passed, the UI shows the data as reset instead
   of showing old counts as if they were current.

 Rule 7 - Calculated values are not saved.
   Totals (gold including all characters, currency totals across accounts),
   stale flags, countdowns, the highest unlocked Torment tier and
   "offerings remaining" are worked out when the UI needs them. Saving them
   would create copies that can disagree with the real values.
   Exception: the equipped item-level average is an observation of the gear
   currently worn, saved with its own time for offline characters and sync.

 Rule 8 - How accounts and characters are identified.
   ACCOUNT: WoW 3.3.5 has no account ID, so Data/ creates a random ID once
   and keeps it forever in myAccountId. The alias (name) starts as your login
   account name if WoW provides it (GetCVar("accountName")), otherwise a plain
   default name, and you can rename it in Settings > Accounts.
   CHARACTER: keyed by name (UnitName("player")) under its realm
   (GetRealmName()). The GUID is saved in basics. If a character with the same
   name has a different GUID, the old one was deleted and a new one created
   with that name, so the old record is replaced.

================================================================================
 3. EVERY GROUP, FIELD BY FIELD
================================================================================

 Units: "copper" = money in copper (1 gold = 10000 copper).
        "time"   = a time() value (real clock, seconds).

 ------------------------------------------------------------------------------
 ACCOUNT GROUPS (counted once per account, shared by all its characters)
 ------------------------------------------------------------------------------

 currencies
   Stage 5's second slice collects this group. Warband bank gold has its own
   group (warband, below) because it arrives from a different source.
   The server sends no balances at login (confirmed in-game). They reach
   Ashoholic in three ways:
     1) A server balance update after a balance changes (banking a run,
        buying a class node). Hook
        ProjectEbonhold.SkillTree.UpdateTotalSoulPoints(spendable,
        committed, pools) with hooksecurefunc.
     2) The Soul Ash tree's loadout reply. The tree asks for it when it first
        opens and handles it in a private function, so Ashoholic reads only
        its balance header with its own CHAT_MSG_ADDON listener (Rule 5 d).
        Replies are read only within 30 seconds of a loadout request. The
        optional eleventh and twelfth header fields are lifetime Soul Ash
        and a node rank cap, not balances, and are not stored here.
     3) A successful Apply in the Soul Ash tree. Its server reply only says
        "success" (confirmed in-game: the cards did not change until
        /reload). Hook ProjectEbonhold.SkillTree.OnApplyChangesResult; on
        success, read the four spendable amounts from the tree's bottom bar
        (Rule 5 e). Spending never changes banked balances, so those are
        copied from the latest server balances of this session. Nothing is
        saved if no server balances arrived this session or any amount
        cannot be read. The bar is never read while choices are unapplied,
        because it then subtracts them from the real balances.
   When /ash opens and no balances arrived in this UI session, Ashoholic asks
   for the loadout reply itself, but only if no loadout request has happened
   yet in this session. The reply also resets ProjectEbonhold's tree display
   and clears unapplied tree choices; before the tree's own first request,
   the tree has never been opened, so there is nothing to lose. A /reload
   starts a new session for both addons.
   Collectors/Currencies.lua starts watching when Ashoholic loads, keeps an
   early update pending until the database is ready, and saves each update as
   a fresh observation. Saved balances stay visible with their old age until a
   new update arrives. A decrease after spending replaces the old balance.
   Older servers send only the Soul Ash pair: the other pairs then stay nil.
   Each pair is saved complete (both values) or not at all.
   The Soul Ash and Soul Shards cards show the current account's known
   spendable balance plus its characters' corresponding known run amounts,
   without marking missing amounts. The other currency cards show the current
   account's spendable balances. Tooltips show spendable and banked totals
   across accounts; those are not added together.
     ashSpendable      number  Soul Ash you can spend on the tree right now
     ashBanked         number  Soul Ash banked (committed) on the account
     shardSpendable    number  Soul Shards you can spend
     shardBanked       number  Soul Shards banked (run shards NOT included)
     essenceSpendable  number  Soul Essence you can spend
     essenceBanked     number  Soul Essence banked
     artisanSpendable  number  Artisan Soul you can spend
     artisanBanked     number  Artisan Soul banked
     updatedAt         time    when the balance update was observed

 prestige
   Source: the complete SEND_PRESTIGE_DATA reply that feeds PrestigeService.
   The integration observes this small reply passively (Rule 5 d), rather
   than treating every PrestigeUI.Refresh as fresh data. Refresh also follows
   a Prestige result that changes only the count, leaving the old gate and
   reward until the next complete reply. Saving that mixture would be wrong.
   The companion requests data on login/reload and when its Prestige panel
   opens; Ashoholic sends no additional request. Old saved values retain
   their age until another reply arrives.
     count             number  Prestiges done so far
     gateProgress      number  committed Soul Ash counted toward the gate
     pendingShards     number  banked Shards reported in this Prestige reply
     pendingEssence    number  exact Soul Essence reward reported by the server
     updatedAt         time
   Older two/three-field replies omit both pending values; these stay nil,
   not the placeholder zero returned by GetPendingEssence before those
   fields arrive. A result message alone never changes this group.
   The gate (currently 10,771,440 Soul Ash), tier names and Torment ladder
   size are read through the integration into Data's session-only rules.
   They are not saved. The UI shows currency requirements, not a promise that
   a Prestige is allowed while dead, in combat, or under other server rules.

 warband   (Warband bank gold)
   Source: the companion's extended-bank packets. ebonhold.dll delivers every
           bank update to the companion's global function
           ExtBank_OnPacket(hex); Ashoholic reads the same packet after it
           with hooksecurefunc (Rule 5 c). The companion keeps the gold in a
           private variable, so the packet is the only readable source.
   Packets arrive only while the bank is used (opening it, moving items,
   depositing or withdrawing gold), never at login, so the group stays nil
   until this account's bank has been used with Ashoholic installed. One
   Warband bank and its gold are shared by every character of the account.
   Only the packet's tail is read: the gold (8 bytes) and the optional "open"
   byte after it. A packet from an older server without the gold, or with
   any unexpected layout, is ignored. Collectors/Currencies.lua starts
   watching when Ashoholic loads; an older companion without the extended
   bank leaves the group nil.
   Every bank packet repeats the gold. When gold and unlocked are unchanged,
   only updatedAt moves forward (a fresher confirmation) and the roster is not
   redrawn; a new value replaces the whole group.
     gold              copper  gold stored in the account's Warband bank
     unlocked          boolean true when the server reports the Warband bank
                               unlocked for this account, false when it reports
                               it locked; nil when the packet had no open byte
     updatedAt         time    when the latest bank packet was observed
   Older saved data and synced accounts without this group stay valid: absent
   means unknown, never 0 copper.

 ------------------------------------------------------------------------------
 CHARACTER GROUPS (one set per character)
 ------------------------------------------------------------------------------

 basics
   Source: WoW. Collected at login, on level-up, gold changes, zone changes
           and at logout.
     guid              string  UnitGUID("player"); detects a recreated character
     class             string  class token such as "MAGE", the same in every
                               game language (second value of UnitClass)
     level             number  UnitLevel("player")
     gold              copper  GetMoney()
     location          string  GetRealZoneText()
     updatedAt         time    also the roster's "Last played", because basics
                               are only collected while the character is online
   A Custom exchange without Character details may introduce identity-only
   basics: { guid, updatedAt, identityOnly = true }. Its timestamp establishes
   identity, not last played. Class, level, gold and location remain unknown.
   Identity-only basics never replace full basics for the same GUID. A later
   full observation fills these unknown details, even if its time is older.
   Identity changes and removal/restore revisions still discard obsolete
   character generations, even when their other categories were excluded.

 run   (the "parked run" in the detail panel)
   Source: PlayerRunService.GetCurrentData(), observed after the companion's
           PlayerRunUI.UpdateData via hooksecurefunc. The empty login table
           is not data. A new parsed run table marks a new observation; HUD
           refreshes of the same table do not advance updatedAt.
   Collectors/Run.lua waits for matching character basics before saving and
   preserves the observation time if loading delays that save. An existing
   saved run stays visible with its old age until a fresh observation arrives.
   All counts, including zero or a decrease after a run ends, replace the old
   balances. They are never summed with banked account currencies.
     soulAsh           number  Soul Ash in the current run
                               (PlayerRunService.GetCurrentData().soulPoints)
     soulShards        number  Soul Shards in the current run
                               (PlayerRunService.GetCurrentData().soulShards)
     updatedAt         time    when the run currencies were observed, not when
                               the roster was opened or a cached value reread

 contracts
   Source: ProjectEbonhold.Contracts, only after received is true. Its parser
   replaces Contracts.list before calling PlayerRunUI.UpdateBracket, even
   when the Spirit Healer window is hidden. Observe that public function,
   and use the new list's identity to distinguish a reply from HUD redraws.
   Offerings and Soul Anchor arrive together, but separately from run
   currencies; neither group is allowed to refresh the other's timestamp.
   The companion requests this data on entering the world. Ashoholic does
   not open the Spirit Healer window or send contract actions.
     offeringBonusPct  number  offering bonus in percent (Contracts.gauge)
     offeringsUsed     number  offerings used this run (Contracts.used)
     offeringsMax      number  offerings allowed this run (Contracts.max)
                               Remaining is max(0, max - used), not a weekly
                               counter from the older player-run protocol.
     anchorState       number  soul anchor: 0 none, 1 at the Spirit Healer you
                               were talking to, 2 elsewhere
                               (Contracts.anchorState)
     anchorPlace       string  where the soul anchor is (Contracts.anchorPlace)
     updatedAt         time
   "Here" is relative to that healer, not the character's current location.
   Offline displays show the saved place, or "Set (place unknown)", never
   claim the anchor is at the character's current position.

 echoBuild
   Source: PerkService.GetServerBuildSlots / GetServerActiveSlot. Observe
   PerkUI.RefreshLoadoutHighlights after server updates. A new slots table,
   changed active slot or changed availability is a new observation; a
   cosmetic redraw or highlighted wishlist is not.
   The companion's active-slot login push requests the slots if needed.
   Wait for the selected slot's live row instead of assuming slot 1 exists.
     enabled           boolean whether server-side loadouts are available
     slot              number  active live loadout slot (not a wishlist ID)
     name              string  its name; "" means a known, unnamed loadout
     updatedAt         time
   A missing group means unknown. A server reply with enabled=false clears
   the old slot/name and is shown as unavailable, not a guessed empty build.

 torment
   Source: ProjectEbonhold.HardmodeService.
   Wait for IsDifficultyKnown, and for the committed pool if any tier has an
   Ash gate. Observe HardmodeUI.Refresh and ACHIEVEMENT_EARNED. Repainting
   unchanged cached values does not advance the timestamp.
     currentTier       number  selected Torment difficulty
                               (GetCurrentDifficulty), NOT a party's temporary
                               instance difficulty. 1 = Normal; 2 = Torment I.
     updatedAt         time
   Only the selected difficulty belongs to the character. Unlock access is
   shared by the account, even when the companion exposes achievement evidence
   on individual characters. The same collector also saves account.torment:
     unlockedTiers     table   union of observed { [tier] = true } results
     updatedAt         time   newest contributing observation
   Highest access is calculated from this shared set for every character.
   Do not invent lower unlocks from a higher tier. The Progression ladder
   follows TormentLadderTop; instance-only tiers retain their real names.
   Migration 5 -> 6 moves existing unlock evidence to the owning account,
   retaining each character's selected tier and original timestamp.

 raids
   Source: a complete SEND_RAID_LOOT_LOCKOUTS reply, also read by the
           companion's RaidLockout service. The reply lists each looted boss
           and its remaining lock time. Ashoholic observes it without
           replacing the companion's handler. Dungeon activity may also trigger
           the bounded Raid Info request described in Rule 5.
     lockedUntil       table   { [bossId] = time } for each reported lock
     updatedAt         time
   The group is nil until a complete reply arrives. Only then does an absent
   or expired lock mean Available in that snapshot. Individual end times are
   retained instead of assuming every server-provided timer is identical.
   Dungeon boss names are a watchlist; raid loot replies do not report
   individual dungeon kills. The live instance tracker can provide temporary
   boss death observations for the current character and dungeon only; these
   are not saved or synced. During this UI session, prior sightings can be
   shown separately as "Last seen dead" after leaving. Fresh alive observations
   replace remembered kills; a confirmed reset clears that dungeon's history.
   Other wings' sightings remain historical, never proof about a new run.

 dungeonHour and dungeons
   Source: a complete SEND_DUNGEON_INFO reply, passively observed when
   ProjectEbonhold requests Raid Info or Ashoholic refreshes it after login or
   dungeon activity (Rule 5). The account group contains the reported
   cap, rolling entries and their absolute expiry times. The character group
   contains the reported Normal dungeon saves, keyed by their exact English
   server map name. It also records whether the current character is subject
   to the hourly limit. Both groups retain their own observation timestamp.
   Names that cannot be matched exactly or by a known explicit catalogue
   alias remain unknown. Conflicting matches remain unknown.
   A dungeon missing from the saves list reads as not saved only when every
   listed name is recognised; otherwise it remains unknown.
   Neither an expired hourly entry nor an old dungeon save proves the current
   state: new activity or a reset may have happened since the observation.

 equipment   (current equipped gear)
   Source: WoW's equipped item links and the companion's item-upgrade library.
   The collector calculates the paper-doll-style average only after every
   equipped item's level is available; missing equipment slots count as empty.
     itemLevel         number  positive integer equipped item-level average
     updatedAt         time    when that equipment was observed
   This is independent of the Call Board, and travels with character details.

 gear, bags, keyring, personalBank, extendedBank   (last-observed snapshots)
    Source: WoW's read-only container and equipped-item APIs, plus a passive
    post-hook of ProjectEbonhold's Extended Bank packet handler. Carried bags,
    keyring and equipped gear are observed on login and relevant item changes.
    The personal bank is observed only while open. Extended Bank uses a full
    server snapshot as its baseline and applies validated item deltas; a delta
    without a baseline is ignored. A missing group means unobserved, not empty.
     gear.slots       table   { slot, itemId, link, name?, icon?, quality?,
                                itemLevel?, itemType?, itemSubType?, equipLoc?,
                                itemInfoUpdatedAt?, unique?, soulbound?, affixName?, affixRank?,
                                affixState? ("known", "none" or "unknown") }
   stats              GROUP: { kind = "latest", values = sections/fields,
                                updatedAt }; all captured values are marked as
                                latest-observed, not a proven unbuffed baseline.
                                Stats have independent freshness and are synced
                                with Equipment; they are not a proven unbuffed
                                baseline. Defenses.Versatility is the defense
                                combat rating; Defenses.Mastery is the spell
                                crit-taken combat rating used by Ebonhold.
                                Older Defense skill and minimum Resilience
                                observations cannot establish either rating.
     containers       table   { bag, slots, freeSlots?, bagType?, bagItemId?, bagIcon?, items }
                                bagIcon is the last observed equipped bag
                                texture; older observations may not have one.
     items            table   { slot, itemId, count, link, name?, icon?,
                                quality?, itemLevel?, maxStack?, itemType?,
                                itemSubType?, equipLoc?, itemInfoUpdatedAt?, unique?, soulbound?,
                                enchant?, randomProperty?, variantComplete? }
   Item records do not store a required level: Project Ebonhold lets a
   character of any level equip any gear, so that value has no meaning here.
   Extended Bank item variants may not include all gems or upgrade details in
   the companion packet. Those items set variantComplete = false and are never
   combined with another entry.
   unique is a cached tooltip observation and may be shared with matching
   item details. soulbound is observed only from a real bag/equipment slot:
   it belongs to that instance and must never be copied by item link or ID.
   Both are optional booleans; absent means unknown, not false. Tooltip scans
   use already resolved items; unknown bank flags do not initiate requests.
     updatedAt        time    when that whole snapshot was observed
   Item links retain variants. The UI combines only known-compatible
   stackable items; unresolved stack information stays separate. Search
   groups compatible stack counts by character and location. These snapshots
   are optional sync groups and do not include local display preferences.

 warbandItems   (account-wide Warband bank contents)
   The same passive bank observer records store 1 independently of the
   character's Extended Bank and the Warband gold group. A complete snapshot
   is required before applying deltas; missing means unobserved, not empty.
   The container and item format matches extendedBank, including incomplete
   variant markers. Inventory sync shares it once per account.

 activities   (Hero's Call Board)
   Source: ProjectEbonhold.Callboard.OnChanged("board") and Callboard.board.
           Arrives after the companion receives the board, normally when the
           Call Board is opened. Ashoholic observes it without a request.
   The companion turns a missing number into 0. Ashoholic therefore leaves
   category, cost and weeklyClaims out (nil) unless the server reported them,
   and skips only an activity it cannot identify (no ID, an unknown cadence
   or a repeated ID, keeping the first copy) instead of the whole board.
     cacheProgress     number  cache bar progress
     cacheRequired     number  progress needed for the next cache
     cachesOpened      number  caches opened
     equippedItemLevel number  equipped item level from the Call Board header,
                               nil if its field is missing or reports 0
     quests            table   { [questId] = {
                                   title       = string,
                                   cadence     = "daily", "weekly" or "once",
                                   done        = number,
                                   max         = number,
                                   state       = number (ProjectEbonhold's
                                                 Callboard.STATE value),
                                   accountWide = true or false,
                                   objectives  = string or nil,
                                   description = string or nil,
                                   featured    = boolean or nil,
                                   level       = number or nil,
                                   minLevel    = number or nil,
                                   maxLevel    = number or nil,
                                   outleveledAbove = number or nil,
                                   payPct      = number or nil,
                                   poiArea     = number or nil,
                                   poiX        = number or nil,
                                   poiY        = number or nil,
                                   zone        = string or nil: the camp's zone
                                                 name (client language) for
                                                 poiArea; nil when unknown,
                                   waystoneId  = number or nil,
                                   waystoneName = string or nil,
                                   waystoneKnown = boolean or nil,
                                   category    = number or nil: the Call Board
                                                 category ID (1 Dungeons,
                                                 2 Raids, 3 Open World,
                                                 4 Profession, 6 Other,
                                                 7 Torment, 8 Frostveil =
                                                 seasonal winter-event dailies,
                                                 posted only while the event
                                                 runs, 9 Special Event);
                                                 nil when not reported,
                                   cost        = copper or nil: what claiming
                                                 the reward TAKES; nil means
                                                 the board reported no cost
                                                 (a free claim),
                                   rewards     = { ash, shards, copper, artisan,
                                                   orbs } (server amounts),
                                                 plus xp = number or nil and
                                                 item = { id, name = string or
                                                 nil, icon = texture path or
                                                 nil, count = number or nil }
                                                 or nil; both only when the
                                                 board sent them (name and icon
                                                 as for rail items below),
                               } }
     dailyResetAt      time    when daily quests reset
     weeklyResetAt     time    when weekly quests reset
     weeklyClaims      number  contracts claimed this board week; nil unless
                               a rail was saved (older servers send neither)
     rail              table   the weekly reward rail, nil when the server sent
                               none or it could not be stored completely:
                               1 to 10 steps in climbing order,
                               { { count = claims needed,
                                   items = { { id = itemId,
                                               name = string or nil,
                                               icon = texture path or nil }, ...
                                             up to 4 } }, ... }
                               Names are resolved when the board is observed
                               (the UI may not call game APIs), at most
                               64 bytes; nil when the game did not know it.
                               Icons are resolved in the integration and saved
                               as texture paths for read-only UI display.
     updatedAt         time
   Each character keeps its own board. The cache bar (cacheProgress,
   cacheRequired, cachesOpened), weeklyClaims and rail are PER CHARACTER: the
   cache bar is relative to that character's item level, so one character's
   board never stands in for another's. Account (accountWide) quests are
   displayed on every character; a claim or quest log entry in any board of
   the account that is still within its reset counts for all of them.
   A quest with a cost is not "ready to claim" for free: claiming takes that
   copper, so the companion does not count it as claimable.
   The roster uses the newer of the equipment and Call Board item-level
   observations, keeping the timestamp of whichever source supplied it.
   After a reset, old quest progress is shown as needing a fresh observation.

 questLog   (live progress of accepted Call Board contracts)
   Source: the game's quest log (QUEST_LOG_UPDATE), read by
           Collectors/Activities.lua for the logged-in character. A contract
           is an ordinary quest once taken, so this updates without opening
           the Call Board. Only quests on this character's saved board are
           kept, and only when something changed.
     quests            table   { [questId] = {
                                   complete   = boolean or nil,
                                   gone       = true or nil: it was in the log
                                                and has left it (turned in or
                                                abandoned),
                                   objectives = up to 10 of
                                                { text, done } lines such as
                                                "Laborer slain: 4/6", or nil
                               } }
     updatedAt         time
   It never changes the board's updatedAt. Where it is at least as new as a
   board, it overrides that board's accepted/complete state.

 trials.champion   (Trial of the Champion, damage, ranked per class)
   Source: ProjectEbonhold.Trials.OnChanged("board" or "result"). Only arrives
           after a Trials leaderboard is viewed or a Trial is finished.
     best              number  best score (damage)
     rank              number  your rank within your class
     total             number  how many players are ranked
     season            number  season number
     seasonName        string  season name
     updatedAt         time

 trials.crusader   (Trial of the Crusader, survival waves)
   Same source as trials.champion.
     best              number  best score in ProjectEbonhold's packed form;
                               Trials.DecodeCrusader turns it into waves + time
     teamSize          number  players in the best run
     rank              number  your rank
     total             number  how many players are ranked
     season            number  season number
     seasonName        string  season name
     updatedAt         time

 ------------------------------------------------------------------------------
 SETTINGS (not a group; never synced)
 ------------------------------------------------------------------------------

 settings
   The live dashboard saves its customization through Data, separately from
   all character snapshots.
     ui.roster.position { point, x, y }
       point             string  anchor on the screen, e.g. "CENTER"
       x, y              number  offsets from the matching UIParent anchor
     ui.roster.window   table   optional normal dashboard geometry:
                               { width, height, point, relativePoint, x, y }
                               dimensions are UI units, at least 1320 x 720;
                               anchors refer to UIParent, offsets are finite.
                               Never save maximized or Nexus-docked geometry.
     ui.settingsWindow   table   optional normal Settings geometry:
                               { width, height, point, relativePoint, x, y }
                               dimensions are UI units, at least 900 x 600;
                               anchors refer to UIParent, offsets are finite.
                               Never save maximized dimensions here. This is
                               local window placement, not a profile or theme.
     ui.itemWindows      table   optional Inventory and Equipment geometry:
                               { inventory = geometry, equipment = geometry }
                               each geometry has { width, height, point,
                               relativePoint, x, y }; Equipment may also store
                               statsVisible. Anchors refer to UIParent.
                               minimums are Inventory 640 x 480 and Equipment
                               480 x 440 (the narrower width permits collapsed stats).
                               This local placement is never included in sync.
     ui.dashboard.state.itemCollapsedCategories
                               table   { [category name] = true }; local
                               Inventory category-heading state
     ui.dashboard.state.itemOneBag
                               boolean; local Inventory one-bag/category layout
     ui.dashboard.state.itemCustomGroups
                               table { [unique group name] = true }; retained
                               for compatibility with existing flat profiles
     ui.dashboard.state.itemCategoryOverrides
                               table { [item ID] = group name }; manual choices
                               take priority over custom rules
     ui.dashboard.state.itemGroupConfig
                               optional local profile setting:
                               { order = { group names }, parents = {
                                   [category name] = parent name or false },
                                 layout = { custom and built-in category names },
                                 folders = { [custom name] = boolean },
                                 hidden = { [category name] = true },
                                 rules = { [custom name] = { rule, ... } } }
                               Folder true means parent-only, false means an
                               item category; missing preserves legacy mixed
                               groups. False parents override default nesting.
                               Layout supports moving built-ins without
                               changing their protected fallback expressions.
                               Hidden categories and descendants of hidden
                               parents are omitted only from Inventory's
                               Categories layout. Observations, assignments,
                               One bag, By bag and Search All are unchanged.
                               Rules use enabled, names, classes (name and
                               optional subclasses), qualities, minLevel,
                               maxLevel and ids. Limits: 64 groups, 8 nesting
                               levels, 16 rules/group, 1000 manual assignments.
                               Missing configuration keeps old flat groups
                               in alphabetical order; no observed-data layout
                               changes or migration. Folder/layout/visibility fields are
                               optional in profiles and ASHG1 configuration
                               exports. Never in character-data sync.
     ui.dashboard.state.combineEquipmentCategories
                               boolean; combine Weapons, Armor and Jewelry in
                               the optional category layout
     ui.raids.watched    table   { [stable encounter key] = true }
                               raid keys use real encounter IDs; dungeon keys
                               use their names, not invented server IDs
     ui.raids.presets    table   { [preset name] = { [encounter key] = true } }
                               local snapshots; never included in sync
                               Version 48 remaps corrected dungeon names in both
                               selections and presets. Split encounters keep
                               both selections; any old Violet Hold prisoner
                               selection becomes both prisoner slots.
     ui.minimap          table   { angle = number, hidden = boolean }
                               local icon placement; visibility is also a
                               profile option. Older profiles retain the
                               current visibility until they are saved.
     ui.accounts.hidden  table   account IDs hidden from live views and totals
     ui.defaultTab       string  initial live page, e.g. "Roster" or "Trials"
                               legacy preference; dashboard uses state.openTab
     ui.dashboard        table   state, columnOrder, appearance, customThemes,
                               nextThemeId, raidView, accountConfig by account ID
                               (colors, collapsed state, original alias)
                               state.includeKeyring is a legacy local preference;
                               Bags and Keyring now have separate views
                               Appearance colors include sidebar alert badge
                               background and number; older appearances gain
                               compatible defaults when loaded.
                               Appearance options include independent 0-1
                               background and border opacity for Settings,
                               Inventory and Equipment, and independent
                               background-and-border opacity for each widget.
                               Older themes and profiles derive both widget
                               values from their shared widgetOpacity, and
                               item-window backgrounds from the window color.
                               Main window border opacity and window, panel and
                               button border thicknesses are independent. Older
                               appearances use their previous shared thickness.
     ui.dashboard.raidView.sort number 1-3; groupByExpansion boolean
     ui.dashboard.raidView.dungeonCounter
                          table   { shown, locked, compact, x, y } floating counter preferences;
                                  offsets are relative to the screen center
     ui.dashboard.raidView.encounterTracker
                          table   { shown, locked, compact, filter, focusInstance, collapsed, expanded, x, y,
                                    anchor, width, height };
                                  local floating watchlist preferences. New
                                  positions use a TOPLEFT anchor; older x/y
                                  positions use the widget's center. Filter is
                                  Both, Raids or Dungeons; collapsed holds category
                                  and expansion keys, expanded holds instance keys.
                                  focusInstance defaults to false. Missing
                                  compact means normal-height rows. Saved
                                  height ranges from 71 to 900 UI units.
      ui.dashboard.state.rosterViews
                           table   local named Roster layouts. Each view stores
                                  columnOrder, columnWidths and rosterSort.
                                  Built-in views need no saved copy.
      ui.dashboard.state.rosterView
                           string  selected local Roster view name
     ui.dashboard.state.window
                         table   window options, all booleans:
                               { openLogin  = open the window at login,
                                 combatHide = hide it when combat starts,
                                 lockWindow = lock its position,
                                 escClose   = Escape closes it }
                               Schema version 7 renamed it from state.mock.
     ui.dashboard.state.showSwap
                         boolean show Swap buttons in the roster and detail
                               panel; missing in older data means true
     ui.dashboard.state.indentRoster
                         boolean indent character rows; missing means false.
                               Also saved in profile options, never in sync.
     ui.dashboard.state.currencyIcons
                         boolean show currency-card icons; missing means true.
     ui.dashboard.state.currencyIconSize
                         number  icon size from 10 to 24; missing means 16.
                               Both are also saved in profile options. Version
                               22 converts the old iconStyle preference.
     ui.dashboard.state.sidebarSide
                         string  "left" or "right"; also saved in profiles.
                               Older profiles retain the current position.
     ui.dashboard.state.sidebarCollapsed
                         boolean icon-only sidebar; missing means false.
                               Local, shared across profiles, and never
                               included in themes or character sync.
     ui.dashboard.state.*Focus boolean per dashboard tab; each tab remembers
                               its own currency-card visibility locally.
     ui.dashboard.state.showAvailableContracts
                         boolean Activities also lists contracts not accepted
                               yet; missing means true.
     ui.dashboard.state.favoriteContracts
                         table   { [questId] = true }, favorite contracts,
                               shared by all characters, never in profiles
                               or character sync (at most 1000).
     ui.dashboard.state.contractLists
                         array   { name = string, quests = array of
                               { id = questId, title = string } }, saved
                               quest lists (at most 12 lists of 100), shared
                               by all characters, never in profiles or
                               character sync.
     ui.dashboard.state.selectedContractList
                         number  position of the list shown on the Lists tab.
     ui.dashboard.state.contractTab
                         string  "all", "favorites", "lists" or a category ID
                               as text; the last Activities category tab.
     ui.dashboard.state.contractSections
                         table   { [section key] = boolean expanded }; missing
                               keys use the page's default (zones other than
                               the current one start closed).
     ui.dashboard.state.contractSort
                         string  "recommended", "level" or "reward".
     ui.profiles         table   saved appearance/view presets by name,
                               account default and character GUID assignments;
                               profiles include minimapHidden and sidebarSide;
                               missing values retain the current local choices.
                               a preset's options.window has the same shape
                               as state.window (renamed from options.mock);
                               options.showSwap also defaults to true. Icon
                               preferences are profile options, not themes.
   Dashboard state includes columns/sorting, tabs, window options and alert
   preferences. Alerts use saved lock end times, never a hardcoded reset day.
   Manual ASHP1 profile strings share appearance and profile options, including
   sidebar position and minimap visibility, but not account identities,
   character observations, window positions or temporary bank-detail requests.
   ASHT1 theme strings share appearance only.
     sync.peers          table   { [lowercase character-realm] = whisper name }
                               trusted character names, local settings only
     sync.ashoholicOfflineExport
                         string  legacy offline export, preserved but unused
     accountSync         table   { [account ID] = last successful local import time }
   Explicitly chosen aliases are shared by account ID, including aliases for
   other known accounts, without sharing their character data. The initial WoW
   login name and previously saved aliases are not exported automatically.
   A reset is shared without sending the local default name. Alias revisions
   contain updatedAt, a same-second revision number and the originating account
   ID; newer times win, then revisions and origin IDs break ties. An alias may
   arrive before its account snapshot and is applied once that account is known.
   Account sync times are local metadata and are never exported.
   If this position is absent, the roster opens in the center of the screen.

================================================================================
 4. UPGRADING OLD DATA (MIGRATIONS)
================================================================================

 - The old Ashoholic saved its data through the AceDB library, which left keys
   such as "global" and "profiles" at the top of AshoholicDB. As you chose,
   Stage 2 removes those old keys (listed in Schema.OLD_ACEDB_KEYS below) when
   the new addon initializes. This cleanup is safe to repeat and becomes a
   no-op after the first time. The new addon does not use AceDB for saved data.
 - Whenever this blueprint changes later, raise Schema.VERSION and add an
   upgrade step, so saved data is converted instead of lost.

================================================================================
]]

local addonName = ...
local addon = _G[addonName] -- created by Core/Bootstrap.lua, which loads first

-- Data is created here before Store.lua loads, so the schema and data API can
-- share one subsystem namespace.
local Data = addon.Data or {}
addon.Data = Data

local Schema = {}
Data.Schema = Schema
-- Keep the original root-level name available for existing addon consumers.
addon.Schema = Schema

-- Which version of the blueprint this code expects.
-- Raise it by 1 whenever the saved layout changes (see section 4 above).
Schema.VERSION = 53
Schema.SETTINGS_WINDOW_WIDTH = 900
Schema.SETTINGS_WINDOW_HEIGHT = 600
Schema.ROSTER_WINDOW_WIDTH = 1320
Schema.ROSTER_WINDOW_HEIGHT = 720
Schema.INVENTORY_WINDOW_WIDTH = 640
Schema.INVENTORY_WINDOW_HEIGHT = 480
Schema.EQUIPMENT_WINDOW_WIDTH = 480
Schema.EQUIPMENT_WINDOW_HEIGHT = 440

-- The group names, so Data/ and Sync/ can loop over them instead of repeating
-- the lists. A "group" is a small table with its own updatedAt (Rule 2).
Schema.ACCOUNT_GROUPS = { "currencies", "prestige", "torment", "warband", "warbandItems", "dungeonHour" }
Schema.CHARACTER_GROUPS = {
    "basics", "equipment", "run", "contracts", "echoBuild", "torment", "raids", "activities",
    "questLog", "gear",  "stats", "bags", "keyring", "personalBank", "extendedBank", "dungeons",
}
-- These two groups live one level deeper, inside character.trials.
Schema.TRIAL_GROUPS = { "champion", "crusader" }

-- This order is also the bounded Custom request mask on the wire. Append
-- categories only with a new selective-sync protocol; never reorder them.
Schema.SYNC_CATEGORIES = {
    { key = "basics", title = "Character details", description = "Level, equipped item level, gold, location and last played",
      characterGroups = { "basics", "equipment" } },
    { key = "currencies", title = "Account currencies", description = "Balances and Warband bank gold",
      accountGroups = { "currencies", "warband" } },
    { key = "progression", title = "Progression", description = "Prestige and account Torment unlocks",
      accountGroups = { "prestige", "torment" } },
    { key = "run", title = "Run & builds", description = "Run, offerings, anchor, Echo and selected Torment",
      characterGroups = { "run", "contracts", "echoBuild", "torment" } },
    { key = "raids", title = "Raids & Dungeons", description = "Boss loot locks and observed dungeon information",
      accountGroups = { "dungeonHour" }, characterGroups = { "raids", "dungeons" } },
    { key = "activities", title = "Call Board", description = "Activities, rewards and equipped item level",
      characterGroups = { "activities", "questLog" } },
    { key = "trials", title = "Trials", description = "Personal records, not leaderboards" },
    { key = "notes", title = "Character notes", description = "Written notes, including cleared notes" },
    { key = "names", title = "Shared account names", description = "Chosen aliases for known accounts" },
    { key = "inventory", title = "Inventory", description = "Bags, keyring and observed bank items",
      accountGroups = { "warbandItems" }, characterGroups = { "bags", "keyring", "personalBank", "extendedBank" } },
    { key = "gear", title = "Equipment", description = "Last-observed equipped items and character stats",
      characterGroups = { "gear", "stats" } },
}

-- nil means Full sync. Custom masks must select at least one category.
function Schema.ValidateSyncSelection(selection)
    if selection == nil then return nil end
    if type(selection) ~= "string" or #selection ~= #Schema.SYNC_CATEGORIES
        or string.find(selection, "[^01]") or not string.find(selection, "1", 1, true) then
        error("Ashoholic requires at least one valid sync category.")
    end
    return selection
end

-- Keys that the old AceDB-based Ashoholic could leave at the top of
-- AshoholicDB. Stage 2 removes them because you chose to start fresh.
-- None of these names are used by the new layout above.
Schema.OLD_ACEDB_KEYS = {
    "global", "profiles", "profileKeys", "namespaces",
    "char", "realm", "class", "race", "faction",
    "factionrealm", "factionrealmregion", "locale",
}

-- Creates a brand-new, empty AshoholicDB.
-- Used the first time the addon loads on a WoW account (when there is no
-- saved file yet). myAccountId is filled in by Data/ right after this.
function Schema.NewDatabase()
    return {
        schemaVersion = Schema.VERSION,
        myAccountId   = nil,
        accounts      = {},
        settings      = {},
    }
end

-- Creates an empty account record.
--   name: the alias shown in the UI.
-- The currencies and prestige groups are left out on purpose: they stay nil
-- (unknown) until ProjectEbonhold sends them (Rule 1).
function Schema.NewAccount(name)
    return {
        name   = name,
        realms = {},
    }
end

-- Creates an empty character record.
-- Every group stays nil (unknown) until a Collector or Sync fills it in.
function Schema.NewCharacter()
    return {}
end

-- Version 3 documented a single weekly reset even though the feature had no
-- live writer yet. If a database already contains that documented shape,
-- preserve each lock using its former shared reset time.
local function MigrateRaidSnapshots(database)
    if database.accounts == nil then
        return
    end
    if type(database.accounts) ~= "table" then
        error("Ashoholic cannot migrate invalid accounts.")
    end
    local migrations = {}
    for _, account in pairs(database.accounts) do
        if type(account) ~= "table" then
            error("Ashoholic cannot migrate an invalid account.")
        end
        if account.realms ~= nil then
            if type(account.realms) ~= "table" then
                error("Ashoholic cannot migrate invalid realms.")
            end
            for _, realm in pairs(account.realms) do
                if type(realm) ~= "table" then
                    error("Ashoholic cannot migrate invalid character records.")
                end
                for _, character in pairs(realm) do
                    if type(character) ~= "table" then
                        error("Ashoholic cannot migrate an invalid character.")
                    end
                    local raids = character.raids
                    if raids ~= nil then
                        if type(raids) ~= "table" then
                            error("Ashoholic cannot migrate invalid raid data.")
                        end
                        if raids.looted ~= nil then
                            if type(raids.looted) ~= "table" or raids.lockedUntil ~= nil
                                or type(raids.resetAt) ~= "number"
                                or raids.resetAt <= 0 or raids.resetAt >= math.huge
                                or raids.resetAt ~= math.floor(raids.resetAt) then
                                error("Ashoholic cannot migrate an invalid raid snapshot.")
                            end
                            local lockedUntil = {}
                            for bossId, looted in pairs(raids.looted) do
                                if type(bossId) ~= "number" or bossId <= 0
                                    or bossId >= math.huge or bossId ~= math.floor(bossId)
                                    or looted ~= true then
                                    error("Ashoholic cannot migrate an invalid raid encounter.")
                                end
                                lockedUntil[bossId] = raids.resetAt
                            end
                            migrations[#migrations + 1] = { raids = raids, lockedUntil = lockedUntil }
                        end
                    end
                end
            end
        end
    end
    for _, migration in ipairs(migrations) do
        migration.raids.lockedUntil = migration.lockedUntil
        migration.raids.looted = nil
        migration.raids.resetAt = nil
    end
end

-- Convert older saved databases one version at a time, keeping characters,
-- currencies and settings. Optional groups remain nil until observed.
local function MigrateTormentAccess(database)
    local migrations = {}
    for _, account in pairs(database.accounts or {}) do
        if type(account) ~= "table" or type(account.realms) ~= "table" then
            error("Ashoholic cannot migrate invalid Torment accounts.")
        end
        local access, selections = nil, {}
        for _, realm in pairs(account.realms) do
            if type(realm) ~= "table" then error("Ashoholic cannot migrate invalid Torment realms.") end
            for _, character in pairs(realm) do
                if type(character) ~= "table" then error("Ashoholic cannot migrate invalid Torment characters.") end
                local old = character.torment
                if old then
                    if type(old) ~= "table" or type(old.unlockedTiers) ~= "table"
                        or type(old.updatedAt) ~= "number" or old.updatedAt <= 0
                        or old.updatedAt >= math.huge or old.updatedAt ~= math.floor(old.updatedAt)
                        or type(old.currentTier) ~= "number" or old.currentTier < 1
                        or old.currentTier >= math.huge or old.currentTier ~= math.floor(old.currentTier) then
                        error("Ashoholic cannot migrate invalid Torment observations.")
                    end
                    if not access then access = { unlockedTiers = {}, updatedAt = old.updatedAt } end
                    access.updatedAt = math.max(access.updatedAt, old.updatedAt)
                    for tier, unlocked in pairs(old.unlockedTiers) do
                        if type(tier) ~= "number" or tier < 1 or tier >= math.huge
                            or tier ~= math.floor(tier) or unlocked ~= true then
                            error("Ashoholic cannot migrate invalid Torment unlocks.")
                        end
                        access.unlockedTiers[tier] = true
                    end
                    selections[#selections + 1] = {
                        character = character, currentTier = old.currentTier, updatedAt = old.updatedAt,
                    }
                end
            end
        end
        migrations[#migrations + 1] = { account = account, access = access, selections = selections }
    end
    -- Validate every old observation before moving anything.
    for _, migration in ipairs(migrations) do
        migration.account.torment = migration.access
        for _, selection in ipairs(migration.selections) do
            selection.character.torment = { currentTier = selection.currentTier, updatedAt = selection.updatedAt }
        end
    end
end

-- Version 7 renames the dashboard's window options from "mock" (a name left
-- over from the preview) to "window", both in the dashboard's own state and
-- in every saved profile. These are local UI preferences, not observations:
-- an unexpected value is dropped instead of stopping the addon from loading.
local function MoveWindowOptions(options)
    -- A "window" value that is not a table is malformed: drop it.
    if options.window ~= nil and type(options.window) ~= "table" then
        options.window = nil
    end
    -- Keep an existing "window" table; otherwise move a valid "mock" table.
    if type(options.mock) == "table" and options.window == nil then
        options.window = options.mock
    end
    options.mock = nil
end

local function MigrateWindowOptions(database)
    -- Any missing or unexpected table on the way simply means there is
    -- nothing to rename there.
    local settings = database.settings
    local ui = type(settings) == "table" and settings.ui
    if type(ui) ~= "table" then
        return
    end
    local dashboard = ui.dashboard
    if type(dashboard) == "table" and type(dashboard.state) == "table" then
        MoveWindowOptions(dashboard.state)
    end
    local profiles = ui.profiles
    if type(profiles) == "table" and type(profiles.saved) == "table" then
        for _, profile in pairs(profiles.saved) do
            if type(profile) == "table" and type(profile.options) == "table" then
                MoveWindowOptions(profile.options)
            end
        end
    end
end

-- Version 11 separates icon preferences from theme appearances. Profiles
-- retain their old icon choices, but saved themes no longer carry them.
local function MigrateThemeIcons(database)
    local settings = database.settings
    local ui = type(settings) == "table" and settings.ui
    if type(ui) ~= "table" then return end

    local iconKeys = { "iconStyle", "classIcons", "classIconSize", "statusStyle", "logo" }
    local function MoveIcons(appearance, profile)
        local options = type(appearance) == "table" and appearance.options
        if type(options) ~= "table" then return end
        for _, key in ipairs(iconKeys) do
            if profile and options[key] ~= nil then
                if type(profile.options) ~= "table" then profile.options = {} end
                if profile.options[key] == nil then profile.options[key] = options[key] end
            end
            options[key] = nil
        end
    end

    local dashboard = ui.dashboard
    if type(dashboard) == "table" then
        MoveIcons(dashboard.appearance)
        if type(dashboard.customThemes) == "table" then
            for _, theme in pairs(dashboard.customThemes) do
                if type(theme) == "table" then MoveIcons(theme.appearance) end
            end
        end
    end
    local profiles = ui.profiles
    if type(profiles) == "table" and type(profiles.saved) == "table" then
        for _, profile in pairs(profiles.saved) do
            if type(profile) == "table" then MoveIcons(profile.appearance, profile) end
        end
    end
end

-- Convert the old three-way currency-card choice without changing how it looks.
local function MigrateCurrencyIcons(database)
    local settings = database.settings
    local ui = type(settings) == "table" and settings.ui
    if type(ui) ~= "table" then return end
    local function Convert(options, legacy)
        if type(options) ~= "table" then return end
        local style = options.iconStyle
        if style == nil then style = legacy end
        if style == "icons" or style == "large" or style == "text" then
            if options.currencyIcons == nil then options.currencyIcons = style ~= "text" end
            if options.currencyIconSize == nil then options.currencyIconSize = style == "large" and 22 or 16 end
        end
        options.iconStyle = nil
    end
    local dashboard = ui.dashboard
    if type(dashboard) == "table" then Convert(dashboard.state) end
    local profiles = ui.profiles
    if type(profiles) == "table" and type(profiles.saved) == "table" then
        for _, profile in pairs(profiles.saved) do
            if type(profile) == "table" then
                local appearance = type(profile.appearance) == "table" and profile.appearance.options
                local legacy = type(appearance) == "table" and appearance.iconStyle
                if type(profile.options) ~= "table" and (legacy == "icons" or legacy == "large" or legacy == "text") then
                    profile.options = {}
                end
                Convert(profile.options, legacy)
            end
        end
    end
end

-- Old Defense was a skill, and old Resilience was the minimum of three
-- ratings. Neither proves the Ebonhold ratings shown in the character pane.
local function MigrateCharacterStats(database)
    if database.accounts == nil then return end
    if type(database.accounts) ~= "table" then error("Ashoholic cannot migrate invalid stats accounts.") end
    local migrations = {}
    for _, account in pairs(database.accounts) do
        if type(account) ~= "table" then error("Ashoholic cannot migrate an invalid stats account.") end
        if account.realms ~= nil then
            if type(account.realms) ~= "table" then error("Ashoholic cannot migrate invalid stats realms.") end
            for _, realm in pairs(account.realms) do
                if type(realm) ~= "table" then error("Ashoholic cannot migrate invalid stats characters.") end
                for _, character in pairs(realm) do
                    if type(character) ~= "table" then error("Ashoholic cannot migrate an invalid stats character.") end
                    local stats = character.stats
                    if stats ~= nil then
                        if type(stats) ~= "table" or stats.kind ~= "latest" or type(stats.values) ~= "table"
                            or type(stats.updatedAt) ~= "number" or stats.updatedAt <= 0
                            or stats.updatedAt >= math.huge or stats.updatedAt ~= math.floor(stats.updatedAt) then
                            error("Ashoholic cannot migrate invalid character stats.")
                        end
                        local total, retained, defenses = 0, 0, stats.values.Defenses
                        for section, values in pairs(stats.values) do
                            if type(values) ~= "table" then error("Ashoholic cannot migrate invalid stat values.") end
                            for field, value in pairs(values) do
                                total = total + 1
                                if (type(value) ~= "number" and type(value) ~= "string")
                                    or (type(value) == "number"
                                        and (value ~= value or value == math.huge or value == -math.huge))
                                    or (type(value) == "string" and #value > 48) then
                                    error("Ashoholic cannot migrate an invalid character stat.")
                                end
                                if section == "Defenses" and (field == "Versatility" or field == "Mastery") then
                                    error("Ashoholic cannot migrate a future character stat.")
                                end
                                if section ~= "Defenses" or (field ~= "Defense" and field ~= "Resilience") then
                                    retained = retained + 1
                                end
                            end
                        end
                        if total == 0 or total > 64 then error("Ashoholic cannot migrate invalid character stats.") end
                        migrations[#migrations + 1] = {
                            character = character, defenses = defenses, removeStats = retained == 0,
                        }
                    end
                end
            end
        end
    end
    for _, migration in ipairs(migrations) do
        if migration.removeStats then
            migration.character.stats = nil
        elseif migration.defenses then
            migration.defenses.Defense = nil
            migration.defenses.Resilience = nil
        end
    end
end

-- Version 47: Project Ebonhold removed item level requirements, so the saved
-- requiredLevel field is dropped from every item record.
-- Like the other migrations, this first walks and checks everything, then
-- changes records only after the whole database proved readable. A broken
-- record therefore stops the upgrade before anything has been touched.
local ITEM_CONTAINER_GROUPS_WITH_LEVELS = { "bags", "keyring", "personalBank", "extendedBank" }

local function CollectContainerItems(snapshot, found)
    if snapshot == nil then return end
    if type(snapshot) ~= "table" or type(snapshot.containers) ~= "table" then
        error("Ashoholic cannot migrate an invalid item snapshot.")
    end
    for _, container in ipairs(snapshot.containers) do
        if type(container) ~= "table" or type(container.items) ~= "table" then
            error("Ashoholic cannot migrate an invalid item container.")
        end
        for _, item in ipairs(container.items) do
            if type(item) ~= "table" then error("Ashoholic cannot migrate an invalid item.") end
            found[#found + 1] = item
        end
    end
end

local function MigrateRemovedRequiredLevels(database)
    if database.accounts == nil then return end
    if type(database.accounts) ~= "table" then error("Ashoholic cannot migrate invalid item accounts.") end
    local items = {}
    for _, account in pairs(database.accounts) do
        if type(account) ~= "table" then error("Ashoholic cannot migrate an invalid item account.") end
        -- The Warband bank belongs to the whole account.
        CollectContainerItems(account.warbandItems, items)
        if account.realms ~= nil then
            if type(account.realms) ~= "table" then error("Ashoholic cannot migrate invalid item realms.") end
            for _, realm in pairs(account.realms) do
                if type(realm) ~= "table" then error("Ashoholic cannot migrate invalid item characters.") end
                for _, character in pairs(realm) do
                    if type(character) ~= "table" then error("Ashoholic cannot migrate an invalid item character.") end
                    for _, group in ipairs(ITEM_CONTAINER_GROUPS_WITH_LEVELS) do
                        CollectContainerItems(character[group], items)
                    end
                    -- Equipped gear is a flat list of slots, not containers.
                    if character.gear ~= nil then
                        if type(character.gear) ~= "table" or type(character.gear.slots) ~= "table" then
                            error("Ashoholic cannot migrate invalid equipped gear.")
                        end
                        for _, item in ipairs(character.gear.slots) do
                            if type(item) ~= "table" then error("Ashoholic cannot migrate an invalid gear item.") end
                            items[#items + 1] = item
                        end
                    end
                end
            end
        end
    end
    -- Every record was readable: now it is safe to change them.
    for _, item in ipairs(items) do
        item.requiredLevel = nil
    end
end

-- Reconcile saved dungeon selections with Ebonhold's tracked encounter rows.
-- Validate and prepare every list before applying, including saved presets.
local function MigrateDungeonWatchlists(database, migration)
    -- Like the older UI migrations, leave malformed parent preferences to the
    -- settings loader; there is no watchlist to transform inside those values.
    if type(database.settings) ~= "table" then return end
    local ui = database.settings.ui
    if type(ui) ~= "table" then return end
    local raids = ui.raids
    if type(raids) ~= "table" then return end
    local replacements = {}
    local function Remap(dungeon, oldName, newNames)
        local prefix = "dungeon:" .. #dungeon .. ":" .. dungeon .. ":"
        local keys = {}
        for _, name in ipairs(newNames) do keys[#keys + 1] = prefix .. name end
        replacements[prefix .. oldName] = keys
    end
    if migration == "normalJournal" then
        local removed = {
            ["Ahn'kahet: The Old Kingdom"] = "Amanitar",
            ["Gundrak"] = "Eck the Ferocious",
            ["Mana-Tombs"] = "Yor",
            ["Ragefire Chasm"] = "Oggleflint",
            ["Uldaman"] = "The Lost Dwarves;Galgann Firehammer;Grimlok",
            ["Maraudon"] = "Noxxion;Razorlash;Landslide;Tinkerer Gizlock;Rotgrip",
            ["The Temple of Atal'Hakkar"] = "Dreamscythe;Weaver;Hazzas",
            ["Blackrock Depths"] = "High Interrogator Gerstahn;Lord Roccor;Houndmaster Grebmar;Ring of Law;"
                .. "Pyromancer Loregrain;Lord Incendius;Warder Stilgiss;Fineous Darkvire;"
                .. "Bael'Gar;General Angerforge;Golem Lord Argelmach;Hurley Blackbreath;"
                .. "Ribbly Screwspigot;Plugger Spazzring",
            ["Dire Maul"] = "Zevrim Thornhoof;Hydrospawn;Lethtendris;Alzzin the Wildshaper;Magister Kalendris;"
                .. "Prince Tortheldrin;Guard Mol'dar;Stomper Kreeg;Guard Fengus;Guard Slip'kik;"
                .. "Captain Kromcrush;Cho'Rush the Observer;King Gordok",
            ["Scholomance"] = "Jandice Barov;Rattlegore;Instructor Malicia;Doctor Theolen Krastinov;"
                .. "Lorekeeper Polkelt;The Ravenian;Lord Alexei Barov;Lady Illucia Barov",
            ["Stratholme"] = "The Unforgiven;Cannon Master Willey;Nerub'enkan",
        }
        for dungeon, names in pairs(removed) do
            for name in string.gmatch(names, "[^;]+") do Remap(dungeon, name, {}) end
        end
    elseif migration then
        Remap("Zul'Farrak", "Ghaz'rilla", { "Gahz'rilla" })
        Remap("Zul'Farrak", "Antu'sul", {})
        Remap("Zul'Farrak", "Nekrum Gutchewer", {})
        Remap("Zul'Farrak", "Nekrum & Sezz'ziz", { "Shadowpriest Sezz'ziz" })
    else
        Remap("Utgarde Keep", "Skarvald & Dalronn", { "Skarvold & Dalronn" })
        Remap("The Nexus", "Commander Stoutbeard / Commander Kolurg", { "Frozen Commander" })
        Remap("The Culling of Stratholme", "Salramm the Fleshcrafter", { "Salram the Fleshcrafter" })
        Remap("The Culling of Stratholme", "Mal'Ganis", { "Mal'ganis" })
        Remap("The Culling of Stratholme", "Infinite Corruptor", {})
        Remap("Pit of Saron", "Ick & Krick", { "Krick" })
        Remap("Pit of Saron", "Scourgelord Tyrannus", { "Overlord Tyrannus" })
        Remap("Halls of Reflection", "Escape from the Lich King", { "Escaped from Arthas" })
        Remap("The Mechanar", "Gatewatcher Gyro-Kill", {})
        Remap("The Mechanar", "Gatewatcher Iron-Hand", {})
        Remap("Uldaman", "Obsidian Sentinel", {})
        Remap("Zul'Farrak", "Gahz'rilla", { "Ghaz'rilla" })
        Remap("Zul'Farrak", "Nekrum & Sezz'ziz", { "Nekrum Gutchewer", "Shadowpriest Sezz'ziz" })
        Remap("Stratholme", "Ramstein the Gorger", { "Ramnstein the Gorger" })
        for _, name in ipairs({ "Erekem", "Moragg", "Ichoron", "Xevozz", "Lavanthor", "Zuramat the Obliterator" }) do
            Remap("The Violet Hold", name, { "First Prisoner", "Second Prisoner" })
        end
    end
    local pending = {}
    local function Prepare(owner, field)
        local watched = owner[field]
        if watched == nil then return end
        if type(watched) ~= "table" then error("Ashoholic cannot migrate an invalid encounter watchlist.") end
        local copy = {}
        for key, selected in pairs(watched) do
            if type(key) ~= "string" or key == "" or selected ~= true then
                error("Ashoholic cannot migrate an invalid encounter selection.")
            end
            local keys = replacements[key]
            if keys then
                for _, replacement in ipairs(keys) do copy[replacement] = true end
            else
                copy[key] = true
            end
        end
        pending[#pending + 1] = { owner = owner, field = field, copy = copy }
    end
    Prepare(raids, "watched")
    if raids.presets ~= nil then
        if type(raids.presets) ~= "table" then error("Ashoholic cannot migrate invalid encounter presets.") end
        for name in pairs(raids.presets) do Prepare(raids.presets, name) end
    end
    for _, entry in ipairs(pending) do entry.owner[entry.field] = entry.copy end
end

function Schema.Migrate(database)
    local version = database.schemaVersion
    if type(version) ~= "number" then
        error("Ashoholic cannot migrate saved data with an invalid schema version.")
    end
    if version > Schema.VERSION then
        error(
            "Ashoholic saved data uses newer schema version "
                .. tostring(version)
                .. "; this addon supports version "
                .. tostring(Schema.VERSION)
                .. "."
        )
    end

    while version < Schema.VERSION do
        if version == 1 then
            -- Version 2 adds settings.ui.roster.position when the window is
            -- first moved. Keeping it absent preserves the centered default.
            version = 2
        elseif version == 2 then
            -- Version 2 collected only currencies in run. Its reserved
            -- offerings/anchor/build fields and torment were never written.
            -- Version 3 gives the new sources independent groups and saves
            -- actual tier unlocks. No existing observations need moving.
            version = 3
        elseif version == 3 then
            MigrateRaidSnapshots(database)
            -- Missing raid groups and watchlists remain missing until used.
            version = 4
        elseif version == 4 then
            -- Activities gain optional fields; sync and UI preferences are
            -- local and absent until used. Existing
            -- observations remain unchanged.
            version = 5
        elseif version == 5 then
            MigrateTormentAccess(database)
            version = 6
        elseif version == 6 then
            MigrateWindowOptions(database)
            -- Version 7 also adds optional Call Board fields (quest category
            -- and cost, weeklyClaims, rail) and the account warband group.
            -- Absent means unknown, so no saved observation needs converting.
            version = 7
        elseif version == 7 then
            -- Version 8 adds local-only timestamps for successful account
            -- imports. Older imports cannot be dated, so leave them unknown.
            version = 8
        elseif version == 8 then
            -- Older aliases may be login names, so none can be assumed to
            -- have been explicitly chosen for sharing.
            version = 9
        elseif version == 9 then
            -- The optional local Swap visibility preference defaults to true.
            -- Existing dashboards and profiles need no data conversion.
            version = 10
        elseif version == 10 then
            MigrateThemeIcons(database)
            version = 11
        elseif version == 11 then
            -- Character deletion revisions are optional until a deletion.
            version = 12
        elseif version == 12 then
            -- Notes are optional until a player writes one.
            version = 13
        elseif version == 13 then
            -- Local presets and raid view preferences are optional.
            version = 14
        elseif version == 14 then
            -- Optional identity-only basics are created only by Custom
            -- imports. Existing full observations need no conversion.
            version = 15
        elseif version == 15 then
            -- Settings geometry is optional until the window is used.
            -- An absent entry preserves its original centered 900x600 size.
            version = 16
        elseif version == 16 then
            -- Dashboard geometry is optional. Its old position remains the
            -- fallback until the normal window is moved or resized.
            version = 17
        elseif version == 17 then
            -- Sidebar preferences are optional; missing values use the
            -- expanded, left-hand sidebar without changing saved profiles.
            version = 18
        elseif version == 18 then
            -- Equipment observations are optional; old Call Board item levels
            -- remain available without inventing a new observation time.
            version = 19
        elseif version == 19 then
            -- The optional roster indentation preference defaults to off.
            version = 20
        elseif version == 20 then
            -- Older appearances gain badge colors when the UI validates them.
            -- Imported account snapshots do not contain local appearances.
            version = 21
        elseif version == 21 then
            MigrateCurrencyIcons(database)
            version = 22
        elseif version == 22 then
            -- Item and gear snapshots are optional until observed. Existing
            -- equipped item levels remain in the independent equipment group.
            version = 23
        elseif version == 23 then
            -- The optional keyring view preference defaults to excluded.
            version = 24
        elseif version == 24 then
            -- Item window geometry is optional and local to this installation.
            version = 25
        elseif version == 25 then
            -- Item details can be user-requested independently of the location
            -- snapshot, so their own freshness is optional.
            version = 26
        elseif version == 26 then
            -- Extended Bank observations are optional and have no baseline
            -- until the companion sends a complete server snapshot.
            version = 27
        elseif version == 27 then
            -- Character stats are an optional, separately timestamped snapshot.
            version = 28
        elseif version == 28 then
            -- Warband items remain unknown until a complete account snapshot arrives.
            version = 29
        elseif version == 29 then
            -- Required levels and container item IDs are optional observations.
            version = 30
        elseif version == 30 then
            -- Older snapshots do not have the observed bag icon.
            version = 31
        elseif version == 31 then
            -- Item flags are optional observations. Old items remain unknown;
            -- no uniqueness or binding state can be inferred from their IDs.
            version = 32
        elseif version == 32 then
            MigrateCharacterStats(database)
            version = 33
        elseif version == 33 then
            -- Dungeon observations remain unknown until a complete reply arrives.
            version = 34
        elseif version == 34 then
            -- The optional floating counter starts hidden until enabled.
            version = 35
        elseif version == 35 then
            -- Older appearances receive the default widget opacity on load.
            version = 36
        elseif version == 36 then
            -- The tracker starts hidden; older counters start expanded.
            version = 37
        elseif version == 37 then
            -- Older appearances gain separate opacity values when validated.
            version = 38
        elseif version == 38 then
            -- Older appearances gain independent borders when validated.
            version = 39
        elseif version == 39 then
            -- Additional tab focus choices default to showing currency cards.
            version = 40
        elseif version == 40 then
            -- Older encounter widgets start with normal-height rows.
            version = 41
        elseif version == 41 then
            -- Older profiles keep the current sidebar and minimap choices.
            version = 42
        elseif version == 42 then
            -- Collapsing Equipment stats can save a narrower window.
            version = 43
        elseif version == 43 then
            -- Encounter widgets can be resized below their old minimum height.
            version = 44
        elseif version == 44 then
            -- Older encounter widgets start with instance focus disabled.
            version = 45
        elseif version == 45 then
            -- Existing accounts have no setupPending flag and skip setup.
            version = 46
        elseif version == 46 then
            MigrateRemovedRequiredLevels(database)
            version = 47
        elseif version == 47 then
            MigrateDungeonWatchlists(database)
            version = 48
        elseif version == 48 then
            MigrateDungeonWatchlists(database, true)
            version = 49
        elseif version == 49 then
            MigrateDungeonWatchlists(database, "normalJournal")
            version = 50
        elseif version == 50 then
            -- Call Board quests gain optional detail fields and rail item icons.
            -- Existing observations remain valid; absent fields mean unknown.
            version = 51
        elseif version == 51 then
            -- The questLog group, the Activities toggle and the Call Board's
            -- XP and item rewards are optional.
            version = 52
        elseif version == 52 then
            -- Roster layouts gain optional named local views. Existing
            -- dashboards keep their current column setup as the active view.
            version = 53
        else
            error("Ashoholic has no migration for saved schema version " .. tostring(version) .. ".")
        end
        database.schemaVersion = version
    end
end
