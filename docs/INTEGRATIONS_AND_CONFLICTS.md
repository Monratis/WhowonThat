# Cross-Addon Integrations & Conflict Handling

All external integrations are **strictly optional** (`## OptionalDeps` in `WhoWonThat.toc`, zero `## Dependencies`). Every external lookup guards globals, wraps calls in `pcall`, and degrades silently when absent.

---

## 1. Public API Published by Who Won That (`_G.WhoWonThatAPI`)

Defined in `src/Main.lua` (`version = 1`, `conflictProtocol = 1`):

| Method / Field | Signature / Return | Notes |
|---|---|---|
| `version` | `1` | API version number |
| `conflictProtocol` | `1` | Conflict protocol version |
| `GetHandledConflicts()` | `-> array of { feature, owner, off, auto, note }` | Fresh array each call (`owner`/`off` are addon folder names; `auto = false` when user chose) |
| `IsWished(item)` | `itemID\|link -> boolean` | True if on current character's wishlist (`Wishlist.Has`) |
| `GetWishlist()` | `-> { [itemID] = true }` | Shallow copy of current character's wishlist |
| `OnWishlistChanged(fn)` | `fn(itemID, on)` | Fires when player toggles wishlist item |
| `GetDungeonLoot(instanceName)` | `-> { key, name, minLevel, maxLevel, bosses } \| nil` | Each boss: `{ name, npc, look, items }` (`LootTable.DungeonInfo`) |
| `GetBossWishlist(npcID)` | `number -> { { id, name, link }, ... } \| nil` | Wished items dropped by boss NPC (triggers `RequestLoadItemDataByID` if uncached) |
| `IsBossNPC(npcID)` | `number -> boolean` | True if NPC ID exists in `LootTable` |
| `OpenDungeon(instanceName)` | `string` | Opens `WhoWonThatLootBook` directly on dungeon's Bosses tab (wrapped in `SummaryCall`) |
| `OpenBoss(instanceName, bossName, npcID)` | `string, string?, number?` | Opens `WhoWonThatLootBook` on boss page (falls back to dungeon page) |
| `GetItemValue(link)` | `link -> copper\|nil, source\|nil, auction\|nil, bound\|nil` | Calls `ns.ItemPrice(link, true)` (ignores `showValues` display toggle) |
| `FormatMoney(copper)` | `number -> string` | Coin-textured string or `Xg Ys Zc` fallback |
| `RegisterEndOfRun(fn)` | `fn({ id, name, instanceType, wing, encounterID })` | Fires when dungeon end is detected (`SummaryEnd.RegisterEndOfRun`) |
| `GetTheme()` | `-> { kind, accent = {r,g,b,1}, fontPath, fontFlags } \| nil` | Current theme + accent + font |
| `OnThemeChanged(fn)` | `fn()` | Registers restyle callback (`Theme.OnRestyle`) |
| `IsSummaryButtonShown()` | `-> boolean` | True when `WhoWonThatSummaryButton` is visible |

---

## 2. Consumed External & Companion Addon APIs

### Companion Addons (same author: Monratis)
1. **Quest Tracker Pro (`_G.QuestTrackerProAPI`)**:
   - `GetItemQuestInfo(itemID)` (`Wishlist.lua`): detects quest-starting/needed items to show badges in Loot Book / Roll Buttons, add tooltip quest lines, and protect items from auto-rolling (`QuestItemProtects`).
   - `GetDungeonQuests(dungeonName)` (`LootBookData.lua`): powers the Loot Book's `Quests` tab and card badge counts.
   - `GetTheme()` / `OnThemeChanged(fn)` (`Theme.lua`, `Main.lua`): live `"qtp"` accent tracking.
   - `OnQuestLogChanged(fn)` (`Main.lua`, `LootBook.lua`): invalidates quest cache and coalesces open Loot Book redraws (`Defer.RedrawSoon`).
   - Layout coexistence: `LootBook.lua` (`AvoidQTP`) and `MasterLoot.lua` (`Place`) avoid overlapping QTP's window/`QuestTrackerProAlertFrame`.
2. **Monra Bag System (`_G.MonraBagSystemAPI`)**:
   - `IsJunk(link)` (`AutoRoll.lua`): powers the `autoMarkedJunk` rule (when enabled, auto-Greed or auto-Pass items marked junk in MBS).
   - `GetItemCounts(itemID)` & `ShowsBankCountTooltip()` (`LootBook.lua`, `Conflicts.lua`): shows `"In bags: N / In bank: M"` in Loot Book tooltips, omitting the bank line while MBS already draws it on item tooltips.
   - `GetTheme()` / `OnThemeChanged(fn)` (`Theme.lua`, `Main.lua`): live `"mbs"` accent tracking.

### Price Addons (`src/Prices.lua`, priority order)
1. **Auctionator** (`_G.Auctionator`): `Utilities.DBKeyFromLink` + `Database:GetFirstPrice`, `API.v1.GetAuctionPriceByItemLink` / `GetAuctionPriceByItemID`, `API.v1.RegisterForDBUpdate`, plus `Database.db` + `Constants.SCAN_DAY_0` (read by `AuctionatorScan` for `SharedPrices`).
2. **TradeSkillMaster** (`_G.TSM_API`): `ToItemString(link)` + `GetCustomPriceValue("first(DBRecent, DBMinBuyout, DBMarket)", itemString)`.
3. **Auctioneer** (`_G.AucAdvanced`): `API.QueryImage({ itemId = id })` (filters rows matching exact item suffix name `row[9]`, per-unit buyout `row[17] / row[11]`), fallback `API.GetMarketValue(link)`.
4. **AuctionDB** (`_G.AuctionDB`): `db:LastPrice(id, db:ViewHouse())[2]`.
5. **Naowh Forever** (`_G.NaowhForever`): `AuctionPrice(id)`.
6. **Forever Ledger** (`_G.ForeverLedgerAPI`): checks `version == 1`, calls `GetPrice(id)`.
7. **Booty Bay Broker** (`_G.BootyBayBrokerAPI`): `GetItemPrice(link)` with `GetItemPrice(id)` fallback.

### Item & Stat Addons
- **Pawn** (`Upgrades.lua`, `LootBookData.lua`): `PawnIsReady()`, `PawnGetItemData(link)`, `PawnIsItemAnUpgrade(item)`, `PawnCommon.ShowItemLevelUpgrades`, `Pawn\\Textures\\UpgradeArrow`.
- **Quest Buddy upgrades** (`Upgrades.lua`): when `QuestTrackerProAPI.UsesOwnScoring()` says its own weights are the ones scoring (and shown), `GetUpgradeInfo(link)` answers in Pawn's place (`{ pct, text, empty, level }`, `false` = no upgrade, `nil` = not readable yet) and `OnUpgradesChanged(fn)` clears the cached answers; the marker is the `bags-greenarrow` atlas with QTP's own gain text. Otherwise Pawn answers as before.
- **GearQuest Forever** (`Render.lua`): `GearQuest.Data.itemStats[itemID]` fallback (calls `LoadAddOn("GearQuestForever_ItemStats")` on demand when `C_Item.GetItemStats` has no stats yet).

### UI Suites, Movers & Class Colors
- **EllesmereUI** (`_G.EllesmereUI`): `RegisterSkin("WhoWonThat", ...)` + `OnLooksChanged` (`Theme.lua`), `GetRawClassColor` (`Core.lua`), `RegisterUnlockElements` / `MakeUnlockElement` / `RegisterUnlockModeListener` (`Movers.lua`), `_LootRolls` (`LootFrames.lua` & `Conflicts.lua`).
- **ElvUI** (`_G.ElvUI[1]`): `media.rgbvaluecolor`, `media.normFont`, `db.general.fontStyle`, `SetTemplate("Transparent")`, `Skins.HandleCloseButton/HandleButton` (`Theme.lua`), `CreateMover` (`Movers.lua`), `private.general.lootRoll` (`LootFrames.lua` & `Conflicts.lua`).
- **Tukui** (`_G.Tukui[1]` / `[2]`): `C.Medias.Font`, `CreateBackdrop("Transparent")`, `SkinCloseButton/SkinButton` (`Theme.lua`), `Movers.RegisterFrame` (`Movers.lua`).
- **SpartanUI** (`_G.SUI`): `SUI:GetModule("MoveIt", true):CreateMover` (`Movers.lua`).
- **!ClassColors** (`_G.CUSTOM_CLASS_COLORS`): preferred over `RAID_CLASS_COLORS` in `Core.ClassColor`.

---

## 3. Conflict Handling & `MonraConflictCenter`

### Canonical Shared Library (`libs/MonraConflictCenter.lua`)
- Loaded **first** in `WhoWonThat.toc`. Uses LibStub-style minor versioning (`local MINOR = 4`; highest loaded `MINOR` owns `_G.MonraConflictCenter`).
- **CRITICAL**: All three Monra addons (MBS, QTP, WWT) ship byte-identical copies. **Never edit `libs/MonraConflictCenter.lua` inside this repo**—edit the canonical shared copy, bump `MINOR`, and copy it identically across all three addons.
- Provides a unified `"Who does what"` window (`MonraConflictCenterFrame`), grouped per provider with `"<title> for all"` bulk buttons, automatic login check (6s after `PLAYER_LOGIN`, deferred if `Busy()`—i.e., while `setupDone == false`—or in combat), runtime rechecks (`ADDON_LOADED`, `PLAYER_REGEN_ENABLED`, and 10s out-of-combat ticker), and whole-addon / EllesmereUI module conflict detection (`MODULE_PAIRS`) using GUID-scoped `C_AddOns.DisableAddOn(folder, UnitGUID("player"))`.

### Who Won That Conflicts (`src/Conflicts.lua`)
1. **Companion Siblings (`SIBLINGS` — automatic, never prompts)**:
   - `tooltip.bankCount` -> yields to `MonraBagSystem` while `MonraBagSystemAPI.ShowsBankCountTooltip()` is true.
   - `tooltip.partyQuestProgress` -> yields to `QuestTrackerPro` while `_G.QuestTrackerProAPI` is a table.
   - Prints a one-time notice per character (`ns.db.conflictSig`).
2. **External Addons (`EXTERNAL` — prompts once per character in `MonraConflictCenter`, stored in `ns.db.conflictChoice` / `conflictAsked`)**:
   - `rollButtons_eui` (`feature = "roll.buttons"`, `EllesmereUIQoL`, `undecided = "them"`, account-wide mark, needs `/reload`).
   - `rollButtons_elvui` (`feature = "roll.buttons"`, `ElvUI`, `undecided = "them"`, per-character mark, needs `/reload`).
   - `rollResults_eui` (`feature = "roll.window"`, `EllesmereUIQoL`, `undecided = "both"`, live `EuiApply` refresh).
   - `itemValue_auctionator` (`feature = "tooltip.itemValue"`, `Auctionator`, `undecided = "both"`).
   - `itemValue_tsm` (`feature = "tooltip.itemValue"`, `TradeSkillMaster`, `undecided = "both"`).
   - `itemValue_auctioneer` (`feature = "tooltip.itemValue"`, `Auc-Advanced`, `undecided = "both"`).
3. **Timing**: `Conflicts.Apply()` runs twice—once in `ADDON_LOADED` (before other addons' `PLAYER_LOGIN` setup) and again in `PLAYER_LOGIN`—so external roll frames turned off by `"us"` never spin up.
4. **`.toc` Metadata Markers**: `WhoWonThat.toc` declares `## X-Conflict-Handling: auto` and `## X-Handles-Conflicts-With: MonraBagSystem, QuestTrackerPro, EllesmereUIQoL, ElvUI, Auctionator, TradeSkillMaster`.
