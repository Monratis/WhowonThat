# Architecture Reference

This document maps the addon's file layout, `.toc` load-order rules, shared namespace (`ns`), SavedVariables schemas, event routing, and slash commands.

## 1. Module & Namespace Model

Every Lua file in `WhoWonThat.toc` (except `libs/MonraConflictCenter.lua`) receives WoW's standard varargs:

```lua
local _, ns = ...       -- or: local ADDON, ns = ...
```

### Strict Rules
1. **Load order equals `WhoWonThat.toc` order.** Top-level code and top-level `local X = ns.X` imports may ONLY read exports defined in files listed **earlier** in `WhoWonThat.toc`.
   - `check.ps1` step 2 (`luac -l -l -p` cross-file local check) catches missing `local X = ns.X` imports or missing `ns.X = X` exports.
   - `check.ps1` step 3 (`tools/loadtest.lua`) catches `NIL IMPORT` when a module imports an `ns.*` symbol before its provider loads.
2. **Runtime calls can cross load order.** Functions invoked later (event handlers, timers, UI callbacks, `ns.SummaryCall`) may safely reference `ns.*` populated by files loaded later (for example, `Announce.lua` calls `ns.ItemQualityColorRaw`, `Core.lua` checks `ns.Conflicts` and `ns.RollWindow`, `Drops.lua` calls `ns.Summary.*` and `ns.RollWindow.*`).
3. **Mutable cross-module state lives on `ns.*` directly**, never copied into a file-local variable (a copied local misses reassignments).
4. **Error isolation boundary**: Calls into UI/summary/book subsystems from events or timers are wrapped in `ns.SummaryCall(fn, ...)` (defined in `src/SummaryEnd.lua`), which `pcall`s `fn` and forwards errors to `geterrorhandler()`.
5. **No accidental globals**: Allowed globals are strictly limited to:
   - SavedVariables: `WhoWonThatDB`, `WhoWonThatCharDB`
   - Public addon/library bridges: `WhoWonThatAPI` (`src/Main.lua`), `MonraConflictCenter` (`libs/MonraConflictCenter.lua`)
   - Slash registration: `SLASH_WHOWONTHAT1`, `SLASH_WHOWONTHAT2`, `SlashCmdList["WHOWONTHAT"]`
   - Named frames (see Section 5)

---

## 2. Complete `.toc` Load Order (`WhoWonThat.toc` — 54 entries)

### Layer 0: Shared & Embedded Libraries (1–3)
| # | File | Responsibility & Key Exports |
|---|------|------------------------------|
| 1 | `libs/MonraConflictCenter.lua` | Shared multi-addon conflict resolution window (`_G.MonraConflictCenter`, `MINOR = 4`). **Canonical file lives outside this repo; never edit here directly.** |
| 2 | `src/libs/LibEditMode/namespaced.lua` | Pre-creates `ns.LibEditMode = {}` so `LibEditMode.lua` attaches to `ns` without needing `LibStub`. |
| 3 | `src/libs/LibEditMode/embed.xml` | Loads `LibEditMode.lua` (`MINOR = 19`), `pools.lua`, and 10 widget scripts (`button`, `checkbox`, `coords`, `dialog`, `divider`, `dropdown`, `expander`, `extension`, `slider`, `colorpicker`). |

### Layer 1: Localization & Visual Tokens (4–15)
| # | File | Responsibility & Key Exports |
|---|------|------------------------------|
| 4 | `src/Locale.lua` | `ns.locales`, `ns.L` (callable lookup + float-safe `%d` formatting for Lua 5.4), `ns.Count` (plural rules for `ruRU`, `frFR`, `ptBR`, CJK, etc.), `ns.LANGUAGES`. |
| 5–14 | `src/locales/*.lua` | Base `enUS.lua` + `deDE`, `frFR`, `esES`, `itIT`, `ptBR`, `ruRU`, `koKR`, `zhCN`, `zhTW`. `enGB` aliases `enUS`; `esMX` aliases `esES`. |
| 15 | `src/Palette.lua` | `ns.COLORS`, `ns.CODES` (`|cffRRGGBB`), `ns.RGB`, `ns.HexOf`, `ns.Tint`, `ns.ACCENTS`, `ns.ParseHex`, `ns.SIZE`. |

### Layer 2: Core Parsing, Data Rules & Group Comms (16–25)
| # | File | Responsibility & Key Exports |
|---|------|------------------------------|
| 16 | `src/Core.lua` | `ns.DEFAULTS`, `ns.HAS_HISTORY`, `ns.STALE_SECONDS` (`180`), `ns.items`, `ns.IsSecret`, `ns.PlainString`, `ns.PlainNumber`, `ns.CompileFormat`, `ns.RollNumber`, `ns.LootedItem`, `ns.Parse`, `ns.Filter`, `ns.Emit`, `ns.Print`, `ns.OpenChat`, `ns.ClassColor`. |
| 17 | `src/Render.lua` | `ns.ROLL_STATE`, `ns.STATE_INFO`, `ns.RollOrder`, `ns.printedDrops`, `ns.printedCount`, `ns.ShortName`, `ns.UsableName`, `ns.DisplayName`, `ns.FullerName`, `ns.UnitFullName`, `ns.KindLetter`, `ns.KindIcon`, `ns.LABEL_COLOR`, `ns.ICON_NINJA`, `ns.ICON_OFFSPEC`, `ns.NINJA_ICON_PATH`, `ns.EncounterName`, `ns.CanClassUse`, `ns.FitsSpec`. |
| 18 | `src/Announce.lua` | Group chat announcements & `"WWT"` prefix coordination/version check: `ns.commReady`, `ns.pendingCount`, `ns.pendingDrops`, `ns.MAX_PENDING` (`100`), `ns.wasInGroup`, `ns.ANNOUNCE_DELAY_*`, `ns.RegisterComm`, `ns.SendComm`, `ns.GroupChannel`, `ns.InAnyGroup`, `ns.IsSelfSender`, `ns.DropKey`, `ns.ItemIDOf`, `ns.IsCheapItem`, `ns.AnnounceActive`, `ns.AnnounceAnywhere`, `ns.AnnounceLines`, `ns.ProcessDrop`, `ns.OnGroupChat`, `ns.OnAddonMessage`, `ns.OnGroupRosterUpdate`, `ns.StartVersionCheck`, `ns.SendVersionSoon`, `ns.RemindNewerVersion`, `ns.WipeCoordination`. |
| 19 | `src/Specs.lua` | `ns.specs` (`[shortName] = 1..3`), `ns.Specs` (`Start`, `SpecOf`, `OffSpec`). Listens to `"WWT"` (`S:<1-3>`) and `"LibSpec"` prefixes. |
| 20 | `src/Disenchant.lua` | Classic level <= 60 disenchant yield tables (`UNCOMMON_ARMOR`, `UNCOMMON_WEAPON`, `RARE`, `EPIC`): `ns.CanDisenchant`, `ns.DisenchantResults`. |
| 21 | `src/Prices.lua` | Multi-provider pricing (Auctionator, TSM, Auctioneer, AuctionDB, Naowh, Forever Ledger, Booty Bay Broker) + vendor/DE max + `SharedPrices` merge: `ns.ItemPrice`, `ns.PriceReport`, `ns.RunValue`, `ns.HasPriceSource`, `ns.PriceSourceActive`, `ns.AuctionatorScan`, `ns.ForgetPrices`, `ns.FormatMoney`, `ns.FitMoney`. |
| 22 | `src/SharedPrices.lua` | Shares recent (`<= 14` days) Auctionator scans for dropped items over `"WWT"` (`P:<id>,<copper>,<day>;...`): `ns.SharedPrices` (`Start`, `OnRoll`, `Get`, `Beats`). |
| 23 | `src/Upgrades.lua` | Pawn upgrade integration & equipment-change cache wipe: `ns.PawnReady`, `ns.UpgradeMarker`, `ns.UpgradeGain`, `ns.UpgradeAnswered`, `ns.MaybeUpgrade`, `ns.UpgradeSample`. |
| 24 | `src/Wishlist.lua` | Per-character wishlist in `WhoWonThatDB.wishlist` + QuestTrackerPro quest-item protection/tooltips: `ns.Wishlist` (`Has`, `Count`, `Toggle`, `Seen`, `Marker`, `STAR`, `OnChange`, `ListCopy`), `ns.QuestItemProtects`, `ns.QuestItemMarker`, `ns.AddQuestTooltip`. |
| 25 | `src/AutoRoll.lua` | Auto-Greed/Pass decision engine (never Need): `ns.AutoRoll` (`Decide`, `Active`, `Diagnose`, `Delay`, `MarkedJunkOffered`). |

### Layer 3: Dungeon Summary & Persistent RunLog (26–30)
| # | File | Responsibility & Key Exports |
|---|------|------------------------------|
| 26 | `src/SummaryData.lua` | Live run structure, roster snapshot, win recording (`MakeRoom` raid eviction): `ns.SUMMARY_LATE_RECORD` (`90`), `ns.InstanceRunInfo`, `ns.NewRun`, `ns.AddRosterName`, `ns.SnapshotRoster`, `ns.RecordWin`, `ns.RefreshSummaryWindow`, `ns.VisibleCount`. |
| 27 | `src/RunLog.lua` | Packed persistent run history (`PACK_VERSION = 1`), reload resume/clock rebase, boss kill tracking, LFG/EJ icon capture: `ns.RunLog`. |
| 28 | `src/SummaryWidgets.lua` | Shared UI art helpers, class icons, item borders, detail rows, `SUMMARY_*` layout constants, `ns.summaryDetails`, `ns.SummaryAccent`, `ns.MatchFont`, `ns.ItemQualityColorRaw`, `ns.ItemButtonEnter/Leave/Click`. |
| 29 | `src/SummaryWindow.lua` | `WhoWonThatSummaryFrame` board/details views, slide-out animation, 1px border snapping: `ns.OpenSummary`, `ns.AddEdges`, `ns.SnapPixelLines`, `ns.SummaryChrome`, `ns.summaryFrame`, `ns.summaryContent`, `ns.summaryShowing`. |
| 30 | `src/SummaryButton.lua` | `WhoWonThatSummaryButton` end-of-dungeon pop-up + combat deferral: `ns.summaryBtn`, `ns.ShowSummaryButton`, `ns.ShowSummarySoon`, `ns.ShowSummaryWhenSafe`, `ns.SummaryCommand`, mover helpers (`EnsureSummaryButton`, `ShowPlacementPreview`, `PlaceSummaryButton`, `StoreSummaryBtnPos`, `ClearSummaryButtonPos`, `MoveSummaryButton`, `ResetSummaryButtonPos`), `ns.SUMMARY_BTN_W/H`. |

### Layer 4: Theme, Live Roll Window, Roll Buttons & Movers (31–37)
| # | File | Responsibility & Key Exports |
|---|------|------------------------------|
| 31 | `src/Theme.lua` | UI skinning (`eui` / `elvui` / `tukui` / `blizzard`), companion accent following (`qtp` / `mbs`), multi-alphabet `CreateFontFamily` (Cyrillic/CJK fallbacks), restyle hooks: `ns.Theme`. |
| 32 | `src/RollFX.lua` | Rarity tiers `TIERS[0..5]` (escalated by price bands 20g/100g/500g), number drum, roll-of-100 banner, rays, quality edge, animation builders: `ns.RollFX`, `ns.Anim`. |
| 33 | `src/RollWindowUI.lua` | Constructs `WhoWonThatRollWindow`, roll/board rendering, reel spinning, resize/scale/drag persistence; creates `ns.RW` namespace bridge for `RollQueue.lua` and `RollWindow.lua`. |
| 34 | `src/RollQueue.lua` | Side queue strip (`2+` active drops), Need/Greed or Master Loot roll counts, self pick/number badge, hover breakdown, click-to-focus: attaches `RW.RenderQueue` and `RW.HideQueue`. |
| 35 | `src/RollWindow.lua` | Drop queue state machine (`Early`, `Follow`, `Tie`, `Master*`, `Replay`), `OnItemRef` chat-click replay, `/wwt demo`: `ns.RollWindow`, `ns.EnsureRollWindow`, `ns.RollWindowPreview`, `ns.PlaceRollWindow`, `ns.StoreRollWinPos`, `ns.ClearRollWinPos`, `ns.ItemLabel`, `ns.ROLL_WINDOW_W`. |
| 36 | `src/LootFrames.lua` | Replaces Blizzard `GroupLootContainer` (`GameEvent.UnregisterInternalEvent("START_LOOT_ROLL")`) with `WhoWonThatRollButtons` (8 visible + overflow queue, auto-roll countdowns, BoP confirm) and `WhoWonThatLootToast` (suppresses `LOOT_ITEM_ROLL_WON`): `ns.LootFrames`, `ns.EnsureRollButtons`, `ns.RollButtonsPreview`, `ns.PlaceRollButtons`, `ns.StoreRollBtnPos`, `ns.ClearRollBtnPos`, `ns.RollButtonsPreviewHeight()`, `ns.RollButtonsWidth()`, `ns.EnsureLootToast`, `ns.LootToastPreview`, `ns.PlaceLootToast`, `ns.StoreToastPos`, `ns.ClearToastPos`, `ns.ToastDefaultY()` (position saved in `toastPos`). |
| 37 | `src/Movers.lua` | Registers `WhoWonThatSummaryButton`, `WhoWonThatRollWindow`, `WhoWonThatRollButtons` in ElvUI, Tukui, SpartanUI, EllesmereUI Unlock Mode, or LibEditMode: `ns.RegisterMovers`. |

### Layer 5: Loot Book, Drop Ingestion, Conflicts, Settings & Entry (38–53)
| # | File | Responsibility & Key Exports |
|---|------|------------------------------|
| 38 | `src/DungeonBook.lua` | Final-boss encounter IDs/names (classic + WoW Forever dungeons), wing/order registry, combat death message parser: `ns.DungeonBook`. |
| 39 | `src/LootTable.lua` | Hand-curated dungeon boss loot tables (`npc`, `look` display IDs, item IDs), wing map lookup, level ranges: `ns.LootTable`. |
| 40 | `src/BookArt.lua` | Dungeon banner art (loading screens, LFG backgrounds, EJ art, `media/*.tga` for `DrownedCity`/`AlcazPrison`) and background `PlayerModel` boss portrait learner (`bossLooks`): `ns.BookArt`. |
| 41 | `src/SummaryEnd.lua` | End-of-dungeon detection cascade, instance/group exit handling, `SampleRun()`, `ns.Summary`, `ns.SummaryCall`, `ns.RegisterEndOfRun`. |
| 42 | `src/LootBookData.lua` | Front-page dungeon aggregation, search/filter (`all`/`played`/`new`/`favorites`/`upgrades`/`quests`), deferred Pawn & QuestTrackerPro queries: `ns.BookData`. |
| 43 | `src/LootBookWidgets.lua` | Reusable Loot Book header (`ns.BookHeader`, `ns.BOOK_HEADER`, also used by Setup & Summary), tabs, chips, search box, back button: `ns.BookWidgets`. |
| 44 | `src/LootBookInsight.lua` | Pure data for the Loot Book's boss page and Stats tab: item slot kind (`Kind`, `SlotText`, via `C_Item.GetItemInfoInstant`), `Usable` (class + spec), the boss-page filters kept on `ns.BookData.view` (`slot` = `armor`/`weapon`/`jewelry`/`other`, `only` = `usable`/`upgrades`/`mine`/`wish`; `Pass`) and `Dungeon(e)` stats (share of loot, drought, best roll, top winners): `ns.BookInsight`. |
| 45 | `src/LootBook.lua` | `WhoWonThatLootBook` UI (home cards, dungeon `Bosses` / `My runs` / `Stats` / `Quests` tabs, boss page with 3D model + Encounter Journal text + slot/"for me" filters, run detail views): `ns.LootBook`. |
| 46 | `src/MinimapButton.lua` | `WhoWonThatMinimapButton` (round/square minimap support, left=book, right=options): `ns.MinimapButton`. |
| 47 | `src/Drops.lua` | `LOOT_HISTORY_UPDATE_DROP` 0s coalescing batch + `CHAT_MSG_LOOT` fallback + gem spam ignore list (`IGNORED_ITEM_IDS/NAMES`): `ns.MarkExistingDrops`, `ns.OnDropUpdate`, `ns.OnLoot`, `ns.OnSoloLoot` (loot picked up alone in an instance), `ns.addFilter`, `ns.IsIgnoredItem`. |
| 48 | `src/Conflicts.lua` | Conflict Protocol v1 (`SIBLINGS` auto-yield + `EXTERNAL` user choice), registers provider with `MonraConflictCenter` at load time: `ns.Conflicts`. |
| 49 | `src/Slash.lua` | `/wwt` command router, `/wwt test` validator + `PlayDemo()`, `WindowIntro`, `OpenPanel`: `ns.HandleSlash`, `ns.WindowIntro`, `ns.OpenPanel`. |
| 50 | `src/Integrations.lua` | Settings > Integrations canvas subcategory (status + copyable CurseForge/Tukui URL dialog + conflict summary): `ns.RegisterIntegrations`, `ns.Integrations`. |
| 51 | `src/MasterLoot.lua` | Master Loot state change alerts (QTP-style top card), `[Master Loot]` clickable help link, chat `/roll` & hand-out tracking: `ns.MasterLoot`. |
| 52 | `src/Panel.lua` | Blizzard `Settings` vertical layout category + 4 subcategories (Roll window, Roll buttons, Group chat, Dungeon summary) + `ns.SettingChanged` + `ns.eventFrame`: `ns.ApplyDetail`, `ns.RegisterPanel`, `ns.SetMinValue`, `ns.UpdateGroupEvents`, `ns.SettingChanged`, `ns.PickAccentColor`, `ns.SilverOrOff`. |
| 53 | `src/Setup.lua` | 8-step first-run wizard (`WhoWonThatSetup`) sharing `ns.SettingChanged` and live previews: `ns.ShowSetup`, `ns.ShowSetupSoon`. |
| 54 | `src/Main.lua` | SavedVariables load/migration, event frame wiring, `SlashCmdList` registration, companion `OnThemeChanged`/`OnQuestLogChanged` hooks, publishes `_G.WhoWonThatAPI`. |

---

## 3. SavedVariables Architecture

Who Won That uses **two** SavedVariables (`WhoWonThat.toc`):

### `WhoWonThatDB` -> `ns.accountDB` (Account-wide)
Filtered strictly to `ACCOUNT_KEYS` in `src/Main.lua`:
- `runLog`: `{ live = <unpacked live run>, runs = { <packed run entry>, ... } }` (managed by `src/RunLog.lua`).
- `wishlist`: `{ ["Name-Realm"] = { [itemID] = true } }` (per-character subtables stored account-wide in `src/Wishlist.lua`).
- `bossLooks`: `{ [npcID] = displayID }` (learned asynchronously by `src/BookArt.lua`).
- `newestVersion`: string like `"4.29.9"` remembered across sessions (`src/Announce.lua`).
- `charTemplate`: snapshot of `WhoWonThatCharDB` settings (excluding `CHARACTER_ONLY`), updated on `PLAYER_LOGOUT` so new alts inherit your preferred config (`src/Main.lua`).
- `conflictMarks`: original setting values saved before disabling account-wide external features like EllesmereUI (`src/Conflicts.lua`).

### `WhoWonThatCharDB` -> `ns.db` (Per-character)
Initialized from `accountDB.charTemplate` when empty, then backfilled from `ns.DEFAULTS` (`src/Core.lua`) on `ADDON_LOADED`:

- **Group Announcements**: `announce` (`"off"`|`"all"`), `detail` (`"all"`|`"rolls"`|`"winner"`), `announceQ1`..`announceQ5` (`true`), `announceRaid` (`"same"`|`"off"`|`"all"`), `detailRaid` (`"all"`|`"rolls"`|`"winner"`), `raidQ1`..`raidQ5` (`true`), `byBoss` (forced `true` in `Main.lua`).
- **Roll Window & Chat**: `rollWindow` (`true`), `rollWinFade` (`10`, 0=never), `chatLine` (`true`), `masterLootAlert` (`true`), `flagUnusable` (forced `true` in `Main.lua`), `letterIcons` (`false`), `rollWinPos`, `rollWinWidth`, `rollWinScale`.
- **Roll Buttons & Auto-Roll**: `rollButtons` (`true`), `rollBtnPos`, `toastPos` (the "You won" message), `autoUnusable` (`"greed"`|`"pass"`|`"off"`), `autoGreedBelow` (`100` silver = 1g), `autoJunk` (`true`), `autoMarkedJunk` (`"greed"`|`"pass"`|`"off"`), `autoDelay` (`20` sec, clamped 3..60).
- **Values & Shared Prices**: `showValues` (`true`), `sharePrices` (`true`), `minValueSilver` (`20`, clamped 0..200).
- **Summary & UI**: `summary` (`"everyone"`|`"mine"`|`"off"`), `summaryPos`, `summaryBtnPos`, `language` (`"auto"`|locale), `accent` (`"gold"`|`ACCENTS`), `accentCustom` (`"ffcc40"`), `minimapButton` (`true`), `minimapAngle` (`215`).
- **One-time Onboarding & Migrations**: `setupDone` (boolean), `windowHintSeen` (boolean), `cheapGreedOn` (4.24.4), `cheapGreedDefault` (4.27.2), `autoDefaultsOn` (4.27.3).
- **Per-Character Conflict State** (`CHARACTER_ONLY` in `Main.lua` excludes `conflictChoice`, `conflictAsked`, `conflictSig`, `conflictMarks` from `charTemplate`; `centerStore` is also saved on `ns.db`): `conflictChoice`, `conflictAsked`, `conflictSig`, `conflictMarks`, `centerStore`.

> **Rule for changing an existing setting default**: Never just change `DEFAULTS` in `Core.lua`. Add a one-time migration boolean flag in `Main.lua` (see `cheapGreedDefault` / `autoDefaultsOn`) and a scenario test (see `tools/scenarios/39_auto_delay.lua`), because existing players already have the old default saved in `WhoWonThatCharDB` and `charTemplate`.

---

## 4. Event Architecture

- **Primary Event Frame (`ns.eventFrame`, created in `Panel.lua`, wired in `Main.lua`)**:
  - Startup: `ADDON_LOADED` (ours only, then unregistered), `PLAYER_LOGIN` (once, then unregistered).
  - Loot & Rolls: `LOOT_HISTORY_UPDATE_DROP`, `CHAT_MSG_LOOT`, `START_LOOT_ROLL`, `PARTY_LOOT_METHOD_CHANGED`.
  - Group & Comms: `GROUP_ROSTER_UPDATE`, `CHAT_MSG_ADDON`, and dynamically toggled `CHAT_MSG_PARTY/RAID/INSTANCE_CHAT[_LEADER]` (registered ONLY when `ns.AnnounceAnywhere()` is true via `UpdateGroupEvents()`).
  - Run Lifecycle & UI: `PLAYER_ENTERING_WORLD`, `ZONE_CHANGED_NEW_AREA`, `ENCOUNTER_END`, `BOSS_KILL`, `CHAT_MSG_COMBAT_HOSTILE_DEATH`, `LFG_COMPLETION_REWARD`, `CHALLENGE_MODE_COMPLETED`, `SCENARIO_COMPLETED`, `UI_SCALE_CHANGED`, `DISPLAY_SIZE_CHANGED`, `PLAYER_LOGOUT`.
- **Dedicated Subsystem Frames** (created inside their own modules, all `pcall`-guarded on `RegisterEvent`):
  - `Specs.lua`: `CHAT_MSG_ADDON`, `GROUP_ROSTER_UPDATE`, `PLAYER_ENTERING_WORLD`, `TRAIT_CONFIG_UPDATED`, `ACTIVE_COMBAT_CONFIG_CHANGED`, `PLAYER_TALENT_UPDATE`.
  - `SharedPrices.lua`: `CHAT_MSG_ADDON`.
  - `Upgrades.lua`: `PLAYER_EQUIPMENT_CHANGED`.
  - `LootFrames.lua`: `PLAYER_LOGIN`, `START_LOOT_ROLL`, `CANCEL_LOOT_ROLL`, `CANCEL_ALL_LOOT_ROLLS`, `LOOT_ITEM_ROLL_WON`, `GET_ITEM_INFO_RECEIVED`, `PLAYER_EQUIPMENT_CHANGED`, `CONFIRM_LOOT_ROLL`.
  - `MasterLoot.lua`: dynamically registers `CHAT_MSG_SYSTEM`, `CHAT_MSG_LOOT`, and group/say/raid-warning channels ONLY while Master Loot is active and `rollWindow` is on.
  - `RollWindowUI.lua`: `GET_ITEM_INFO_RECEIVED` (when uncached items appear on screen).
  - `BookArt.lua`: `PLAYER_LOGIN` (starts 15s delayed scan).
  - `Setup.lua`: `PLAYER_LOGOUT`.
  - `MonraConflictCenter.lua`: `PLAYER_LOGIN`, `PLAYER_REGEN_ENABLED`, `ADDON_LOADED`.

---

## 5. Global Frame Names & Slash Commands

### Named Frames (used by `UISpecialFrames`, movers, and `wow-ui-sim`)
- `WhoWonThatRollWindow` (`src/RollWindowUI.lua`)
- `WhoWonThatRollButtons` (`src/LootFrames.lua`)
- `WhoWonThatLootToast` (`src/LootFrames.lua`)
- `WhoWonThatSummaryFrame` (`src/SummaryWidgets.lua` / `src/SummaryWindow.lua`)
- `WhoWonThatSummaryButton` (`src/SummaryButton.lua`)
- `WhoWonThatLootBook` (`src/LootBook.lua`)
- `WhoWonThatSetup` (`src/Setup.lua`)
- `WhoWonThatMinimapButton` (`src/MinimapButton.lua`)
- `MonraConflictCenterFrame` (`libs/MonraConflictCenter.lua`)

### Slash Commands (`/wwt`, `/whowonthat` in `src/Slash.lua`)
- `/wwt` — in a dungeon/raid (with `rollWindow ~= false`), opens/focuses `WhoWonThatRollWindow`; otherwise opens Blizzard `Settings` panel.
- `/wwt options` | `config` — opens Blizzard `Settings` panel.
- `/wwt window` | `/wwt window reset` — toggles roll window / resets position, width, and scale.
- `/wwt demo [poor|common|uncommon|rare|epic|legendary|0..5] [win]` — plays sample roll in roll window.
- `/wwt test` — verifies `LOOT_ROLL_*` pattern recognition + `AutoRoll.Diagnose()`, then runs `PlayDemo()` (roll buttons -> 3 simultaneous demo rolls -> summary button -> summary window).
- `/wwt setup` | `welcome` — opens 6-step setup wizard.
- `/wwt summary` — opens summary window for live or last dungeon run.
- `/wwt book` | `history` — toggles Loot Book.
- `/wwt price <itemLink>` — prints per-provider price breakdown (`PriceReport`).
- `/wwt conflicts` | `choose` | `list` — opens `MonraConflictCenter` window, or (`list`) prints conflicts to chat.
- `/wwt minvalue <silver>` — sets `minValueSilver` (clamped `0..200`).
- `/wwt help` (or unknown subcommand) — prints help lines.
