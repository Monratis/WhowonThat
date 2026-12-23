# Subsystem Internals

Detailed mechanics, invariants, and data flows for every major subsystem in Who Won That.

---

## 1. Roll Capture, Chat Filtering & Tie Resolution

### Dual Data Sources (`Core.lua`, `Drops.lua`)
1. **Primary (`HAS_HISTORY == true`)**: `C_LootHistory` (`GetSortedInfoForDrop`, `GetInfoForEncounter`, `GetAllEncounterInfos`, `GetSortedDropsForEncounter`).
   - `LOOT_HISTORY_UPDATE_DROP(encounterID, lootListKey)` fires on every player's pick/roll.
   - `Drops.lua` batches updates per frame (`COALESCE = 0` via `C_Timer.After(0, FlushDrops)`) and resets `pendEnc/pendKey/pendSet` *before* iterating with `pcall(CheckDrop, ...)` so an error in one drop never jams the queue.
   - `CheckDrop` tracks finished drops in `ns.printedDrops[encounterID][lootListKey]` (bounded at `400` entries via `ns.printedCount`) and calls `MarkExistingDrops()` at login (+3s retry) so `/reload` never replays old drops.
2. **Fallback (`HAS_HISTORY == false`)**: `CHAT_MSG_LOOT` -> `OnLoot(msg)` in `Drops.lua` assembles `ns.items[itemLink]` across `LOOT_ROLL_*` lines (`STALE_SECONDS = 180`), then triggers `ScheduleDrop(info)` when `p.kind == "win"`.

### Solo Loot (`Drops.OnSoloLoot`)
Alone in a `"party"` / `"raid"` instance (`not ns.InAnyGroup()`) there are no rolls, so `CHAT_MSG_LOOT` is read for `LOOT_ITEM_SELF[_MULTIPLE]` only (`ns.LootedItem`; pushed items such as quest rewards do not count). Items of quality `>= 2` (`SOLO_MIN_QUALITY`) and wished items, minus ignored ones, go to `Summary.RecordWin` (no roll, no kind) and `RollWindow.SoloLooted`: the wins board (unless the item is cheap) plus `LootFrames.Looted`, the loot toast titled `toast_looted`, the value in its top right corner. No roll is shown and nothing is written to chat or announced.

### Ignored / Cheap Items
- `Drops.IsIgnoredItem(link)` suppresses common classic gems (`IGNORED_ITEM_IDS` / `IGNORED_ITEM_NAMES`, e.g. Malachite, Tigerseye, Black Diamond, Aquamarine) at `ScheduleDrop` and `Early.OpenFromRoll`.
- `Announce.IsCheapItem(link)` returns true when `minValueSilver > 0` AND the item has an **auction price** (`auction ~= nil`) whose best value `< minValueSilver * 100`. BoP items (`auction == nil`) or items with no auction scan are NEVER skipped as cheap.
- Note in `Drops.lua`: `Summary.RecordWin` and `RollWindow.OnFinished` run *before* the `IsCheapItem` announcement guard so cheap items still record in the summary and close out live rolls whose price arrived mid-roll.

### Chat Pattern Compiler & Filter (`Core.lua`)
- `Compile(fmt)` dynamically converts `_G["LOOT_ROLL_*"]` globals into language-independent Lua patterns (built lazily on first `Parse` call, cached across chat tabs via `lastMsg`/`lastParsed`).
- Link IDs inside `|H<type>:<number>|h` (specifically `|HlootHistory:%d|h`) are tagged `"id"` instead of `"d"` so loot-history IDs are never mistaken for roll numbers.
- `RollNumber(v)` accepts ONLY plain integers in `1..100` (WoW Forever sometimes passes junk numbers like `29345282` before the real roll).
- `Filter()` hides `LOOT_ROLL_*` lines (except `"other"` / transmog) across every chat frame while `ns.db.rollWindow` is on and `ns.Conflicts.Yields("roll.window")` is false.
- `HideReceivedWin()` checks `LOOT_ITEM_SELF*` / `LOOT_ITEM_PUSHED_SELF*` and hides one `"You receive loot"` line per won `C_LootHistory` drop (`ClaimOwnWin`) when `ns.db.chatLine ~= false`.
- `RollWindow.lua` `ChatLine(d)` writes a single `WWT [Item] won by ...` line to `ns.OpenChat()` (`SELECTED_CHAT_FRAME` except `COMBATLOG`) and stores up to `MAX_HISTORY = 50` entries so plain left-clicks via `SetItemRef` replay the roll in the window.

### Early Open, Queue Scheduling & Tie-Breaks (`RollWindow.lua`)
- **Early open**: `START_LOOT_ROLL` calls `Early.OpenFromRoll` to open a `provisional` drop (`"roll:" .. rollID`) with current group members (`Early.DropGuesses` removes placeholder rows as soon as `C_LootHistory` names real rollers; `OnRollGone` retires stalled provisional drops after 8s).
- **Queue switching (`Follow`)**: `Follow.Next()` prefers `Follow.chosen` (set when clicking an item in `RollQueue`), else the first `d.done` drop, else `queue[1]`. `Follow.Switch()` never interrupts a currently spinning number (`Spinning(d)`). Queue cap `MAX_QUEUE = 12`, roller cap `MAX_ROLLERS = 40`, board cap `MAX_RESULTS = 120`.
- **Tie-breaks (`Tie`)**: Even with `C_LootHistory`, WoW Forever only keeps one roll per player in history, so `CHAT_MSG_LOOT` stays registered (`RollWindow.OnChatLoot`) to capture tie-break rolls in sequence (`Tie.FromChat` / `Tie.FromHistory` / `Tie.early`). Displayed as `87 » 40`.

---

## 2. Roll Window UI, Queue Strip, Rarity FX & Master Loot

### Logic vs UI Split
- `src/RollWindowUI.lua` builds `WhoWonThatRollWindow` (`DEFAULT_W = 300`, resizable `220..600`, `Ctrl+Wheel` scale `0.6..1.8`, `MAX_ROLL_ROWS = 12`, `MAX_BOARD_ROWS = 12`) and exports `ns.RW`.
- `src/RollWindow.lua` owns state, reel reveal scheduling (`ScheduleReveals`, shuffled within rank, solo suspense on final contender; reels play for live rolls, demos and chat replays, while a decided live roll settles at once via `SettleNow`), result board (`run.board`), and public `ns.RollWindow` handlers.
- Board (`RenderBoard`): header centered (dungeon name, or "Who Won That"), rows sorted by loot value (by item count while nothing is priced), slim rows for players with none, a crown for the sole leader (by count it takes two items), and a gold frame on the newest win (pops once, `bp.seen`).
- `src/RollQueue.lua` attaches a side strip to `WhoWonThatRollWindow` whenever `#RW.queue >= 2` (flips left/right and top/bottom based on screen center), showing Need/Greed counts (or dice roll count in Master Loot) and your own corner pick + roll number.

### Rarity Finales (`RollFX.lua`)
- `RollFX.Look(link)` selects `TIERS[0..5]` from item quality (`0..5`), then escalates:
  - Price `>= 100g` (`RICH_GOLD = 100`, `band >= 2`): `+1` tier (capped at `5`).
  - Price `>= 500g` (`TREASURE_GOLD = 500`, `band >= 3`): at least tier `4` (epic).
  - Tier progression: `0` (crown), `1` (burst + tint), `2` (sweep + winner outline), `3` (iconGlow + photo-finish/near-miss mark), `4` (row dim + breathing wash + quality border edge), `5` (rotating rays + name fade-in). White (`q == 1`) uses `Theme.Accent()` for effect color.
- Number drum (`RollFX.RollDrum`/`StepDrum`): cosmetic only, `row.num` always holds the real number and is hidden while `row.drumIn`/`row.drumOut` move inside the clipped `row.box`; a settled number drops in within 0.2 s (rows staggered at most 0.25 s for a decided roll), so it never delays the winner. A 100 out of 100 shows the game's `LegendaryToast` art where the "You won" message appears (`ns.ToastSpot`; above it while it is up) for 5 s, without a sound of their own; the two banner frames are children of `UIParent` with their own `OnUpdate`, so the next item does not cut them off (closing the window does: `RW.StopBanners`). A 1 is the opposite (`NewHundred(..., true)`: drained art, dull red glow, coins that only drop, ashen row) and stands above the 100, or below the message when the screen ends (`Rarity.BannerOffset`). No alert for a dismissed drop; another item's alert waits until the current one has had 3 s. Each further number of the same kind is a level (`steps`, one every `BANNER_STEP`): bigger alert with rays, a second ring and faster coin waves, and a list (`SetList`, up to 6 rows) unfolding under it. Neither can be switched off. Setting: `rollReels`.

### Master Loot (`MasterLoot.lua`, `RollWindow.lua`)
- Tracks `C_PartyInfo.GetLootMethod()` (fallback `GetLootMethod`), `Enum.LootMethod.Masterlooter` (`2`), and `PARTY_LOOT_METHOD_CHANGED`.
- Every leader change (method, master looter, threshold) raises the card, sound and chat line; on join only Master Loot is told. The card opens the Master Loot help only for Master Loot alerts.
- Shows a top alert card (`CARD_W = 380`, positioned under `QuestTrackerProAlertFrame` if visible), plays `RAID_WARNING`, and prints a clickable `|Haddon:WhoWonThat:masterloot|h[Master Loot]|h` chat link (`EventRegistry:RegisterCallback("SetItemRef", ...)`).
- While Master Loot is active and `rollWindow` is on, listens to group/raid/raid-warning/say + `CHAT_MSG_SYSTEM` (`RANDOM_ROLL_RESULT`) + `CHAT_MSG_LOOT` (`LOOT_ITEM*`):
  - Messages with item links from master looter, group leader, or (in raid) raid assistant if raid warning or containing `"roll"`/`"rnd"` open `MasterAnnounce(link, high)` (parses `/roll 1-10` or `/roll 10`, filters below `GetLootThreshold()`).
  - If no range was specified in the announce message, `MasterOtherRange` dynamically picks the range used by the majority of players (preventing a troll `/roll 1000` from hijacking the roll).
  - `RollWindowUI` shows a dice button calling `RandomRoll(low, high)` once per drop (`RollForMaster`).
  - `"X receives loot: [item]"` / `"You receive loot: [item]"` settles the open Master Loot drop (`MasterLooted`) or records a direct hand-out (`kind = "master"`) in `ns.RecordWin`, avoiding duplicates against recent loot history wins (`MASTER_SAME = 120`s).

---

## 3. Roll Buttons & Auto-Roll (`LootFrames.lua`, `AutoRoll.lua`)

### Replacing Blizzard's Roll Popups & Win Toast
- `LootFrames.Apply()` checks `Enabled("rollButtons")`, `OtherRollFrames()` (EllesmereUI `_LootRolls.Suppressed()` or ElvUI `private.general.lootRoll`), and `GamepadStyle()` (`C_InputInterfaceStyle.GetCurrentStyle() == Enum.InputDeviceInterfaceType.Gamepad`).
- When active, calls `GameEvent.UnregisterInternalEvent("START_LOOT_ROLL")` so Blizzard's `GroupLootFrame1..N` inside `GroupLootContainer` are never constructed (zero taint). **One-way per session**: disabling `rollButtons` prints `L("rb_reload")` and takes effect on `/reload`.
- Displays up to `MAX_ROWS = 8` active rolls in `WhoWonThatRollButtons` (`PROMPT_W = 400`), queuing excess raid rolls in `waiting` with a `"+N"` band.
- `ToastOn()` (`rollWindow ~= false`) unregisters `LOOT_ITEM_ROLL_WON` from `AlertFrame` and hides `LootAlertSystem` on match, displaying `WhoWonThatLootToast` synchronized to when the winning number lands in `RollWindow` (or immediately for ignored/cheap items).

### Auto-Roll Priority (`AutoRoll.Decide(link, info)`)
Evaluated when a roll opens (and retried on `GET_ITEM_INFO_RECEIVED` if item data was uncached). **Never auto-Needs.** Countdown runs for `AutoRoll.Delay()` seconds (`autoDelay`, clamped `3..60`, capped below remaining roll time); right-clicking the counting button cancels the countdown for that item.

1. **Absolute protections (always return `nil`)**:
   - `ns.Wishlist.Has(link)`
   - `ns.QuestItemProtects(link)` (item starts an eligible non-done quest or is `neededBySelf` in QTP)
   - `WantedRecipe`: recipe (`classID == 9`) for a profession the player has (`GetProfessions`/`GetProfessionInfo`) and tooltip does not say `ITEM_SPELL_KNOWN` (`"Already known"`).
2. **`autoUnusable`** (`"greed"`|`pass`): `!ns.CanClassUse(myClass, link)` (checked *before* Pawn so a caster offhand in an empty slot never looks like a hunter upgrade). Allowed to auto-confirm BoP Greed (`mayGreed`) because unusable gear is vendor-only.
3. **Pawn Upgrade protection**: if `IsGear` and `NeverWorn(link, myClass)` is false and `ns.MaybeUpgrade(link)` is true (including uncached `nil`), returns `nil`.
4. **Monra Bag System junk (`autoMarkedJunk`)**: if `MonraBagSystemAPI.IsJunk(link)` is true, picks `autoMarkedJunk` (`pass` or `greed`, marks `chosen = true` so `OverValue` does not block it and allows BoP Greed).
5. **`autoJunk`** (`mayGreed`):
   - `OddsAndEnds`: WoW Forever supply crates (`"waylaid supplies"`, `"supply shipment"`), materials/consumables/gems (`MATERIAL_CLASS` `0,3,5,7,8`), poor quality (`0`), or `MISC_CLASS` (`15`) excluding companion pets/mounts (`2, 5`). Allowed on BoP.
   - `LowerGear` (non-BoP only): item level `>= 15` (`JUNK_ILVL_GAP`) below lowest worn item in matching slot(s) (treating 2H weapon in main hand as occupying off-hand too).
6. **`autoGreedBelow`** (non-BoP only): `bestPrice < autoGreedBelow * 100` (silver -> copper).
7. **High-value safety cap (`OverValue`)**: except for MBS player-marked junk (`chosen = true`), any `GREED` decision on an item priced `>= autoGreedBelow * 100` (when `autoGreedBelow > 0`) is cancelled (`nil`).
8. **BoP Auto-Confirm (`LootFrames.lua`)**: `ConfirmAuto` listens to `CONFIRM_LOOT_ROLL(rollID, rollType)` and calls `ConfirmLootRoll` ONLY when `e.confirming` matches that automated roll.

---

## 4. Group Announcements, `WWT` Comms & `SharedPrices`

### Hidden Addon Channel Protocol
Prefix `"WWT"` (registered in `Announce.lua`), plus passive listener on `"LibSpec"` (`Specs.lua`). Every incoming message is treated as untrusted: secret-checked, length-checked, channel-checked, regex-validated, self-filtered (`IsSelfSender`), and stored in bounded tables.

| Prefix | Format | Sender / Module | Purpose & Bounds |
|--------|--------|-----------------|------------------|
| `"WWT"` | `A:<enc>:<key>:<itemID>` | `Announce.lua` | Claim notice sent immediately before queuing public chat announcement; cancels other members' pending drops (`MAX_CLAIMS = 64`, `ANNOUNCE_MEMORY = 120`s). |
| `"WWT"` | `V:<major>.<minor>.<patch>` | `Announce.lua` | Version broadcast on group join (5s delay, 60s throttle) & guild login (12s + 20s retry). Newer copies in group jitter replies 1–6s (`ReplyVersionSoon`) so only one member answers an outdated client. |
| `"WWT"` | `S:<1\|2\|3>` | `Specs.lua` | Talent spec index (1–3 left-to-right via `C_Traits` / `C_SpecializationInfo`), sent 5s after group/talent changes (`SEND_INTERVAL = 10`s, `MAX_SPECS = 60`). |
| `"WWT"` | `P:<id>,<copper>,<day>;...` | `SharedPrices.lua` | Up to 10 items per message, max 3 messages per round, 1–4s jittered delay, 600s resend cooldown per item. Shares Auctionator scans `<= 14` days old for dropped/rolled items (`MAX_ITEMS = 300`). |
| `"LibSpec"` | `<groupID>,...` | External (`Specs.lua`) | Maps WoW Forever talent group IDs (`LIBSPEC_GROUP`) to spec `1..3`. |

### Group Chat Announcement Coordination (`Announce.lua`)
- Profile switches between party (`announce`, `detail`, `announceQ1..5`) and raid (`announceRaid == "all"` -> `detailRaid`, `raidQ1..5`; `"same"` inherits party).
- On finished drop (`Drops.ScheduleDrop`):
  - Winner's addon waits `1–2s` (`ANNOUNCE_DELAY_WINNER_*`); everyone else waits `4–7s` (`ANNOUNCE_DELAY_FALLBACK_*`).
  - Before sending, `ProcessDrop` checks `Claimed(key, info)` and `AlreadyAnnounced(info)` (scans `KNOWN_PREFIXES`: `"<Who Won That> "`, `"<WWT> "`, `"Who Won That: "`, `"WWT: "` in `OnGroupChat`).
  - Message is a single line `<= 250` bytes (`MAX_ANNOUNCE_BYTES`) using raid target markers (`{rt2}` Need, `{rt6}` Greed, `{rt5}` Pass, `{rt7}` unusable Need + `"ninja loot"`), sent via an outbox queue (`SEND_INTERVAL = 0.5`s, skipped during `C_ChatInfo.InChatMessagingLockdown()`, generation counter `sendGen` invalidates wiped timers). Group chat text is ALWAYS English.

### `SharedPrices` Consensus (`SharedPrices.lua`, `Prices.lua`)
- Deterministic winner rule (`Beats`): newer UTC scan day wins; same day picks the lower copper price.
- Local Auctionator comparison (`GroupScanWins`) rejects group prices >10x higher or <0.1x lower than the receiver's own scan to prevent spoofing.
- When a better price arrives, `ns.ForgetPrices()` clears price caches and refreshes open `RollWindow` and `LootFrames`.

---

## 5. Pricing, Disenchanting & Ninja-Loot Detection

### Item Valuation (`Prices.lua`, `Disenchant.lua`)
- `ns.ItemPrice(link, ignoreSetting)` returns `bestCopper, source ("auction"|"vendor"|"disenchant"), auctionCopper, isBoP`.
- Auction provider order (`PROVIDERS`): `Auctionator` (uses `DBKeyFromLink` + `Database:GetFirstPrice` for random-suffix/ilvl keys, fallback to `API.v1`) -> `TSM` (`first(DBRecent, DBMinBuyout, DBMarket)`) -> `Auctioneer` (`AucAdvanced` `QueryImage` matching exact suffix name, else `GetMarketValue`) -> `AuctionDB` -> `Naowh` -> `Forever Ledger` -> `Booty Bay Broker`.
- BoP items (`bindType == 1`) have `auction = nil` and are valued by `max(vendor, disenchant)`.
- Disenchant value runs ONLY if `CanDisenchant()` (`C_SpellBook.IsSpellKnown(13262)`, fallback `IsPlayerSpell`/`IsSpellKnown`) and uses classic level <= 60 bracket tables in `Disenchant.lua`.
- Cached 60s (`PRICE_KEEP`, `PRICE_MAX = 400`), auto-invalidated via `Auctionator.API.v1.RegisterForDBUpdate`.

### Class & Spec Checks (`Render.lua`, `Specs.lua`)
- `CanClassUse(classFile, item)`: checks armor cap (`ARMOR_CAP`), shields, `NO_WEAPON` (e.g. Forever gave Rogues 1H axes, subclass 0), `NO_OFFHAND_WEAPON`, class relics (`RELIC_CLASS`), `INVTYPE_HOLDABLE` (`NO_HELD_OFFHAND`), and `SPEC_STATS` (using Forever hybrid rules like Hunter Careful Aim int side-stat, Enhancement Shaman Mental Dexterity, Paladin str/int/sp).
- `ReadMainStats(item)` reads `C_Item.GetItemStats`, falling back to `GearQuestForever` (`GearQuest.Data.itemStats[itemID]`, loading `GearQuestForever_ItemStats` on demand). Only game stats are cached (`statsMemory`); GearQuest/nil results re-query until the item caches.
- `Specs.OffSpec(name, classFile, item)`: returns true when class can use the item, player's spec `1..3` is known, and `FitsSpec` is false (yellow stealth icon). Unknown stats/spec/class always fail safe (return `true` = not flagged).

---

## 6. Dungeon Summary, RunLog & Loot Book

### Run Lifecycle & End-of-Dungeon Detection (`SummaryData.lua`, `RunLog.lua`, `SummaryEnd.lua`)
- Entering a `"party"` or `"raid"` instance (`Summary.OnZone`) checks `RunLog.TakeSavedRun(id)` (resumes live run across `/reload` or relog within `RESUME_WINDOW = 1800`s, rebasing `GetTime()` fields via `savedAt`/`savedGT` written on `PLAYER_LOGOUT`). Dire Maul and Stratholme wings are separated via map ID (`LootTable.WingOfMap`) or boss kills (`LootTable.KeyOfRun`).
- `RecordWin` stores drops (`SUMMARY_MAX_DROPS = 200`). In long raids, `MakeRoom` evicts the oldest lowest-quality drop (only if `worstQ <= newQ`) so late boss loot still records. Leaving instance/group opens a `90`s (`SUMMARY_LATE_RECORD`) grace window for rolls finishing after exit.
- **End-of-dungeon detection cascade** (`SummaryEnd.lua`):
  1. `ENCOUNTER_END` / `BOSS_KILL` -> `DungeonBook.EndedBy(run, id, name)` (matches classic + Forever final-boss IDs/names, or all-boss sets for Ragefire Chasm & Stockade).
  2. If `DungeonBook` returns `nil` (unknown dungeon): `IsFinalEncounter(id)` (EJ last boss for `id < 3290`) or `AllJournalBossesDown(run)`.
  3. Backup triggers when encounter events don't fire or have ID 0: `Drops.CheckDrop` calls `Summary.OnLootEncounter(encounterID)` (maps localized boss name via EJ), and `CHAT_MSG_COMBAT_HOSTILE_DEATH` triggers `SummaryOnDeathMessage` after 1s delay.
  4. Completion events: `LFG_COMPLETION_REWARD`, `CHALLENGE_MODE_COMPLETED`, `SCENARIO_COMPLETED` (`party` only).
  5. Fallback when leaving instance/group with drops and `not run.ended`.
- `SummaryEnd` waits `8s` (`SUMMARY_SETTLE`) and polls `RollsStillOpen` up to `75s` (`SUMMARY_MAX_WAIT`), fires `RegisterEndOfRun` hooks, then calls `ShowSummaryWhenSafe(run, true)` (defers while `InCombatLockdown()` / `IsEncounterInProgress()`), popping `WhoWonThatSummaryButton` (clicks into `LootBook.ShowRun`).

### Packed RunLog Storage (`RunLog.lua`)
- Archived runs are packed at `PACK_VERSION = 1` (`|` field delimiter, `\n` row delimiter, `PackLink` strips fixed `|Hitem:` / `|h` / `|r` boilerplate) and unpacked lazily per entry into a weak-keyed cache (`unpacked` with `__mode = "k"`), so one corrupt entry is skipped safely.
- `Prune` keeps up to `RUNS_PER_DUNGEON = 5` non-favorite runs per dungeon/wing key, keeping all favorites (`userFavorite` or auto-starred `epic` win for self) indefinitely.

### Loot Book & Background Art (`DungeonBook.lua`, `LootTable.lua`, `BookArt.lua`, `LootBookData.lua`, `LootBook.lua`)
- `LootTable.lua` holds hand-curated classic + WoW Forever dungeon boss item IDs, `npc` IDs, and model `look` display IDs.
- `BookArt.lua` resolves dungeon banners from loading screens -> `KNOWN` file IDs (Forever dungeons `7963775..7963784`) -> `media/DrownedCity.tga` & `media/AlcazPrison.tga` -> LFG/EJ textures. After 15s post-login, a coroutine (`WarmUp`) scans LFG/EJ without freezing UI and an off-screen `PlayerModel` learns missing boss display IDs into `accountDB.bossLooks`.
- **Boss page** (`LootBook.lua` `Extra.BossHeader` / `Extra.FilterBar`): a draggable `PlayerModel` (`SetDisplayInfo` with the boss `look`; falls back to the journal picture, then to text only) beside the name, kills and the Encounter Journal description (`BookArt.BossInfo`, read lazily with `EJ_GetEncounterInfo` from the encounter ID the journal scan stores). Two chip groups filter the loot: slot kind and "what is for me" (`LootBookInsight.lua`: `view.slot`, `view.only`; a second click on a "for me" chip clears it). Each row shows its slot ("Chest · Plate").
- **Switching and all loot** (`Extra.Strip`, `RenderLoot`): a strip of boss faces (plus "All loot") sits under the boss heading and at the top of the `loot` level (`view.level = "loot"`, Back leads to the Bosses list), which lists every boss's items with the same filters and a name search (`view.lootSearch`, its own `MakeSearchBox` key). The slot / "for you" filters are saved in `ns.db.bookFilter`. Item rows have an item level column (`Insight.Level`).
- **Boss map**: with Quest Buddy, `QuestTrackerProAPI.GetBossMap(npcID, name)` (EasyTank routes + floor pictures) feeds a clipped piece of the floor beside the heading (`DrawMap`).
- **Stats tab** (`Extra.RenderStats`): per-dungeon numbers from `BookInsight.Dungeon(e)` (runs, items, your share, runs since your last win, epics, best roll, average/fastest run, who wins the most, kills/drops/yours per boss).
- `LootBookData.lua` defers Pawn upgrade queries (`Defer` frames) and QuestTrackerPro queries so opening `/wwt book` stays responsive.

---

## 7. Theme, Palette, Fonts, Movers & Settings/Setup Sync

- **`Palette.lua`**: Single source of semantic colors (`COLORS`, `CODES`, `RGB`, `Tint`, `ACCENTS`) and font sizes (`SIZE.tiny=10` .. `title=22`).
- **`Theme.lua`**: Priority `Kind()` = `"eui"` -> `"elvui"` -> `"tukui"` -> `"blizzard"`. Builds cached `CreateFontFamily` objects per `(path, size, flags)` with automatic Cyrillic (`FRIZQT___CYR.TTF`), Korean (`2002.TTF`), Simplified Chinese (`ARKai_T.ttf`), and Traditional Chinese (`bLEI00D.TTF`) fallbacks so mixed-script character/item names never render tofu boxes. Supports live companion accent following (`qtp`, `mbs`) with cycle-breaking `resolving` guard and 1s cache (`FOLLOW_KEEP`). Tagged restyle hooks (`WithRestyleTag`/`ClearRestyle`) prevent leaks when `Setup.lua` rebuilds on language change.
- **`SummaryWindow.lua`**: `AddEdges` + `SnapPixelLines` uses `PixelUtil.GetNearestPixelSize` to keep 1px borders crisp across UI scale / `UI_SCALE_CHANGED`.
- **`Movers.lua`**: Registers `WhoWonThatSummaryButton`, `WhoWonThatRollWindow`, `WhoWonThatRollButtons`. If `ElvUI`, `Tukui`, or `SpartanUI` owns the frame (`frame.moverOwned = true`), `LibEditMode` is skipped so movers don't fight; `EllesmereUI` Unlock Mode always registers alongside.
- **`Panel.lua` & `Setup.lua`**: Both mutate `ns.db` and invoke `ns.SettingChanged(key)` (`ON_CHANGE` table in `Panel.lua`) so changing any option in either UI runs identical side effects (`MinimapButton.Apply`, `RollWindow.SetEnabled`, `LootFrames.Apply`, `UpdateGroupEvents`, `Theme.Restyle`, etc.).
