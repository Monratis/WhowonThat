# WoW Forever Quirks, Localization & Testing Guide

## 1. WoW Forever Engine Realities (Interface `16001`)

WoW Forever runs a **Midnight engine** (`Interface: 16001`) with a trimmed **Lua 5.4** core while the codebase is also kept compatible with Lua 5.1-style clients:

1. **Restricted Lua subset (`tools/checklua.lua`)**:
   - **Syntax MUST be Lua 5.1 compatible**: NO integer division (`//`), NO bitwise operators (`&`, `|`, `~`, `<<`, `>>`), NO `goto`/`::label::`, NO `<const>`/`<close>`, NO `\z`, `\xHH`, or `\u{...}` escapes.
   - **Trimmed stdlib**: Only functions present in BOTH Lua 5.1 and WoW Forever's 5.4 are allowed unguarded:
     - `string`: `byte char find format gmatch gsub len lower match rep reverse sub upper`
     - `table`: `concat insert remove sort`
     - `math`: `abs acos asin atan ceil cos deg exp floor fmod huge log max min modf pi rad random randomseed sin sqrt tan`
     - `coroutine`: `create resume running status wrap yield` (note: `coroutine.isyieldable` does NOT exist in Forever!)
     - `os`: `clock date difftime time`
   - **Anything else must be guarded in the same file** using a non-call check (`X or`, `or X`, `if X then`, `not X`): e.g. `local unpackArgs = table.unpack or unpack`, `if math.atan2 then ... end`.
   - **Lua 5.4 strict `%d` formatting**: `string.format("%d", 3.5)` errors in Lua 5.4 (whereas 5.1 truncated). Always use `ns.L(...)` / `ns.Count(...)` (which rounds on retry) or integer values for `%d`.
2. **Secret values (`issecretvalue`)**:
   - Combat/chat/event payloads may contain secret values that error if compared or concatenated. Always use `ns.IsSecret`, `ns.PlainString`, `ns.PlainNumber`, `ns.UsableName`.
   - **Never cache `issecretvalue` at load time**—look it up on each call (`src/Core.lua`).
3. **Character surnames & empty realms**:
   - On WoW Forever, characters have surnames (`UnitName("player")` returns `"First"`, `"Surname"`), and realms may have empty/no realm name.
   - `Render.UnitFullName` joins `"First Surname"`. `RollWindow.ShortName` / `SummaryData` / `Announce` key players by first word (`name:match("^(%S+)")`) after stripping `-Realm`, while preserving `full` (`FullerName`) for display.
4. **Deprecation fallbacks (`loadDeprecationFallbacks` CVar)**:
   - Deprecated globals (`SendChatMessage`, `ChatFrame_AddMessageEventFilter`, `ChatFrame_SendTell`, `ChatEdit_InsertLink`, `IsPlayerSpell`, `IsEncounterInProgress`, `RaidNotice_AddMessage`, `GetLootMethod`, `GetItemInfo`, etc.) only exist when `loadDeprecationFallbacks` is enabled.
   - **Always try modern `C_*` / `Util` namespaces first** (`C_ChatInfo.SendChatMessage`, `ChatFrameUtil.AddMessageEventFilter`, `RaidWarningUtil.AddMessage`, `C_SpellBook.IsSpellKnown`, `C_PartyInfo.GetLootMethod`, `C_Item.GetItemInfo*`, `LinkUtil.FormatLink`) and keep globals only as fallbacks. Tested by `tools/scenarios/51_no_deprecation_fallbacks.lua`.
5. **GUID-scoped `DisableAddOn`**:
   - WoW Forever's per-character addon enable/disable list keys characters by `UnitGUID("player")`, NOT character name (`MonraConflictCenter.lua`).
6. **`C_LootHistory` quirks**:
   - May emit large internal numbers before real `1..100` rolls (`RollNumber` rejects anything outside `1..100` or non-integer).
   - Non-boss drops report `encounterName == "Miscellaneous"` (`_G.MISCELLANEOUS`) — ignored by `EncounterName` so trash doesn't label as `"Loot from: Miscellaneous"`.
   - Custom WoW Forever dungeons often report `ENCOUNTER_END` / `BOSS_KILL` with encounter ID `0` or skip them -> `DungeonBook.lua` matches by boss name / death message and `SummaryEnd.OnLootEncounter` maps localized loot-history names via Encounter Journal.
7. **Chat `AddMessage` 5-arg signature**:
   - Always pass `(text, r, g, b, id)` via `ns.Emit(...)`. Chat hooks like `EllesmereUIChat` read the 5th arg (`chatTypeID`) and error without it.
8. **Simple() pattern for CJK/Cyrillic**:
   - Never strip `"[^%a%s]"` (Lua `%a` only matches ASCII and wipes Russian/Korean/Chinese boss names to `""`). Strip `"[%p%c%d]"` instead (`DungeonBook.Simple`).

---

## 2. Localization System (`src/Locale.lua`, `src/locales/*.lua`)

- Base locale: `src/locales/enUS.lua`. Translations: `deDE`, `frFR`, `esES`, `itIT`, `ptBR`, `ruRU`, `koKR`, `zhCN`, `zhTW` (`enGB` -> `enUS`, `esMX` -> `esES`).
- Usage: `ns.L("key", arg1, ...)` or `ns.Count("plural_key", n)`.
- Group announcements (`Announce.lua`) are **never** translated; they always stay English.
- **Validation (`tools/checklocales.lua`)**:
  - Every non-`enUS` locale listed in `WhoWonThat.toc` MUST define the exact same set of keys as `enUS` (missing keys AND extra unknown keys both fail).
  - Types (`string` vs plural `table`) and ordered format specifiers (`%s`, `%d`, positional `%1$s`) must match `enUS` identically.
  - Plural tables must have an `other` key, and every plural form string must contain exactly one `%d`.

---

## 3. Verification & Testing Suite

### Automated Check Gate (`powershell -File check.ps1`)
Must exit `0` before every build/deploy (and matches CI in `.github/workflows/package-and-release.yml`). Requires Lua 5.4 on PATH (`check.ps1` refreshes PATH automatically). Runs 6 stages:
1. **`luac -p`**: Syntax check on all `.lua` files in `WhoWonThat.toc`.
2. **`tools/checklua.lua`**: Enforces Lua 5.1 syntax + trimmed 5.4 stdlib + guards.
3. **Cross-file local/import audit (`luac -l -l -p`)**: Flags any global read in one file that matches a top-level `local` in another file (forgotten `local X = ns.X` or missing `ns.X = X`). Note: `local a, b = ns.a` destructuring can trip simple regexes—follow the repo style (`local A, B = ns.A, ns.B` on lines matched by `^local [\w, ]+ = ns\.`).
4. **`tools/loadtest.lua`**: Loads every `.toc` file in order against a stub `_G`, catching load-time errors and any `NIL IMPORT` where a file reads `ns.X` before an earlier file defines it.
5. **`tools/checklocales.lua`**: Validates all 9 translations against `enUS`.
6. **`tools/sim/run.lua`**: Runs all behavioral scenarios in `tools/scenarios/NN_*.lua` against the multi-client WoW simulator.

Also run `luacheck src` (config in `.luacheckrc`, 50 files in `src/`). Update `.luacheckrc` `globals` if you introduce any new WoW global API.

### Multi-Client Behavioral Simulator (`tools/sim/`)
- **Run all scenarios**: `lua tools/sim/run.lua`
- **Filter scenarios**: `lua tools/sim/run.lua 50_master` (substring match on `<file>: <test name>`)
- **Detect unmodeled WoW APIs**: `$env:SIM_MISSING="1"; lua tools/sim/run.lua`
- **`tools/sim/wow.lua`**: Models an isolated client (`env`, `frames`, `timers`, `filters`, `loot`, `group`, `settings`, `errors`, `rolledOn`, `sent`), `client.advance(s)`, `client.fire(ev, ...)`, `client.slash("/wwt ...")`, `client.login()`, `client.reload()`. Any error passed to `geterrorhandler()` fails the test.
- **`tools/sim/world.lua`**: Connects multiple clients running the real addon:
  - `w:addClient(spec)` — **IMPORTANT gotcha**: By default, `addClient` seeds `setupDone = true`, `windowHintSeen = true`, `autoDelay = 10`, `autoGreedBelow = 0`, `autoJunk = false`, `autoUnusable = "off"` so older scenarios stay deterministic! To test real fresh-install defaults/migrations, pass `savedVariables = false` or explicit values in `spec.savedVariables` (see `39_auto_delay.lua`).
  - `w:formGroup(clients, kind, loot)`, `w:setLootMethod(method, looter)`, `w:enterInstance(clients, inst)`, `w:encounter(id, name)`, `w:drop(encID, link):roll(who, kind, val):finish(winner)` (or `:allPassed()`), `w:receive(client, link)`, `w:advance(s)`.
  - Assertions (`T` in `run.lua`): `t.ok`, `t.eq`, `t.has`, `t.lacks`, `t.count`. Readers: `World.chatText(c, win, tags)`, `World.screen(c, tags)`, `World.said(c)`, `World.rawLines(c, win)`.
- **Simulator limits**: English global strings (`LOOT_ROLL_*`), no real layout geometry/fonts/pixel rendering, no real mouse clicks (invoke `frame:GetScript("OnClick")(frame, "RightButton")` manually).

### Visual UI Verification (`wow-ui-sim` & GIF Snapshots)
- **Live Blizzard UI renderer** (configured locally; see `AGENTS.md` for directory/commands): renders all 27 WWT screens (`wwt_all.py`) or single frames (`wwt_shot.py`) using `wow-sim.exe`, auto-crops frames, and detects Lua errors mentioning `WhoWonThat` or missing/unshown frames (`EMPTY`).
  - **Renderer limits**: No CJK glyphs, fake item data in `!SimShims`, `Settings` panel option rows don't render (only page titles), no real UI-addon skins/backdrop look—use it to catch Lua errors, text overflow, and layout bugs; ask the user for an in-game screenshot for final visual polish.
- **Frame-by-frame animation GIF pipeline** (`tools/demo_frames.lua` + `tools/render_gif.py`):
  - `lua tools/demo_frames.lua <epic|common|legendary|raid> out.jsonl [seconds]`
  - `python tools/render_gif.py out.jsonl out.gif [scale] [step]`

---

## 4. Packaging & CI (`.github/workflows/package-and-release.yml`, `build.ps1`)

- **`build.ps1`**: Validates `WhoWonThat.toc` version (and `CHANGELOG.md` matching `## <version>` when `-Strict` is passed), copies metadata/media/`src/libs` and every `.lua` entry from `.toc` into `dist/WhoWonThat-v<version>.zip` and `dist/WhoWonThat.zip`, then verifies every `.toc` entry exists in the zip.
- **CI (`.github/workflows/package-and-release.yml`)**: Runs on push/PR to `main` and `v*` tags: `luac -p` (`libs/*.lua`, `src/*.lua`, `src/locales/*.lua`), `checklua.lua`, `loadtest.lua`, `checklocales.lua`, version consistency between `WhoWonThat.toc` / `CHANGELOG.md` / git tag, `tools/sim/run.lua`, `luacheck src`, then `BigWigsMods/packager@v2` (respects `.pkgmeta` `ignore:` list; publishes to CurseForge/GitHub Releases only on `v*` tags or `workflow_dispatch` with `upload=true`).
