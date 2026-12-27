-- Who Won That: pictures for the loot book, all from the game's own files: a dungeon's loading screen, else its group
-- finder background, else the picture of the game's dungeon journal (EJ_*, which also gives the boss portraits).
-- Each source is read once, when the book first needs it; every call is protected, so a missing API only means
-- fewer pictures.
local _, ns = ...

local IsSecret = ns.IsSecret
local Simple = ns.DungeonBook.Simple

-- Loading screens of the classic dungeons, by loot table key: file IDs, or file names to try in turn (the first one
-- the game has wins). The part of the file that holds the picture: x 0.02-0.98, y 0.25-0.82.
local SCREENS = "Interface\\Glues\\LoadingScreens\\LoadScreen"
local LOADING = {
    ["ragefire chasm"] = { "RagefireChasm" },
    ["wailing caverns"] = { "WailingCaverns" },
    ["deadmines"] = { "Deadmines" },
    ["shadowfang keep"] = { "ShadowFangKeep" },
    ["stockade"] = { 131870, "StormwindStockade", "Stockade" },
    ["blackfathom deeps"] = { "BlackFathomDeeps" },
    ["gnomeregan"] = { "Gnomeregan" },
    ["razorfen kraul"] = { 131865, "RazorfenKraul" },
    ["scarlet monastery"] = { "ScarletMonastery2", "ScarletMonastery" },
    ["razorfen downs"] = { "RazorfenDowns", "RazorFenDowns" },
    ["uldaman"] = { "Uldaman" },
    ["zulfarrak"] = { "ZulFarrak", "Zulfarrak" },
    ["maraudon"] = { "Maraudon" },
    ["sunken temple"] = { "SunkenTemple", "TempleOfAtalHakkar" },
    ["blackrock depths"] = { "BlackrockDepths", "BlackRockDepths" },
    ["blackrock spire"] = { "BlackrockSpire", "BlackRockSpire" },
    ["dire maul"] = { "DireMaul" }, -- wings: by the key they share (LootTable.Family)
    ["scholomance"] = { "Scholomance" },
    ["stratholme"] = { "Stratholme" },
}
local LOADING_PART = { 0.02, 0.98, 0.25, 0.82, 983, 438 } -- x0, x1, y0, y1, and its size in pixels
local LFG_PART = { 0, 1, 0, 1, 512, 256 }                  -- the group finder's dungeon background
local BUTTON_PART = { 0, 0.68, 0, 0.75, 174, 96 }          -- the journal's dungeon button picture
local LORE_PART = { 0, 1, 0, 1, 512, 256 }                 -- the journal's dungeon lore picture
local LFG_BACKGROUND = "Interface\\LFGFrame\\UI-LFG-BACKGROUND-"

-- Game pictures named outright, for dungeons whose loading screen the client may not have and whose group finder or
-- journal entry gives none (Stratholme on WoW Forever); tried in turn when nothing else gave a picture.
local JOURNAL_ART = "Interface\\EncounterJournal\\UI-EJ-"
local FOREVER_PART = { 0, 1, 0.15, 0.85, 1800, 700 } -- the picture part of a WoW Forever loading screen
local KNOWN = {
    ["dire maul"] = {
        { LFG_BACKGROUND .. "DIREMAUL", LFG_PART },
        { JOURNAL_ART .. "DUNGEONBUTTON-DireMaul", BUTTON_PART },
        { JOURNAL_ART .. "LOREBG-DireMaul", LORE_PART },
    },
    ["stratholme"] = {
        { LFG_BACKGROUND .. "STRATHOLME", LFG_PART },
        { JOURNAL_ART .. "DUNGEONBUTTON-Stratholme", BUTTON_PART },
        { JOURNAL_ART .. "LOREBG-Stratholme", LORE_PART },
        { SCREENS .. "CoTStratholme", LOADING_PART }, -- the burning city of the Caverns of Time: last resort
    },
    -- WoW Forever loading screens, known only by file ID (found in the game: they have no file name)
    ["excavation site wetlands"] = { { 7963777, { 0.066, 0.934, 0.17, 0.83, 1562, 660 } } },
    ["city of dalaran"] = { { 7963775, { 0, 1, 0.12, 0.88, 1800, 760 } } },
    ["kroldok stronghold"] = { { 7963780, FOREVER_PART } },
    ["hall of thanes"] = { { 7963781, FOREVER_PART } },
    ["ruins of lordaeron"] = { { 7963782, FOREVER_PART } },
    ["shapers terrace"] = { { 7963783, FOREVER_PART } },
    ["blackmaw hold"] = { { 7963784, FOREVER_PART } },
}

-- Dungeons the game has no picture of: pictures shipped with this addon (screenshots taken inside). Loose addon
-- files have no file ID, so Exists() cannot check them; they are part of the package.
local OWN_MEDIA = "Interface\\AddOns\\WhoWonThat\\media\\"
local OWN_PART = { 0, 1, 0, 1, 1024, 512 }
local OWN = {
    ["drowned city"] = "DrownedCity",
    ["alcaz prison"] = "AlcazPrison",
}

local WarmUp -- below: reads the pictures in the background
local onLearned -- called after a picture source or a boss's look became known (the loot book redraws)

local journal -- [dungeon key or simple name] = { art = file, lore = file, bosses = { [simple boss name] = { icon, display } } }

local function Key(name)
    local s = Simple(name)
    return s and (s:gsub("^the ", ""))
end

-- In the background warm-up (a coroutine) a long scan pauses now and then, so it never holds up a frame for long.
-- WoW Forever's Lua has no coroutine.isyieldable: running() tells a coroutine from the main thread instead
-- (nil there on 5.1-style Lua, or true as its second result on 5.4).
local function Pause()
    local co, isMain = coroutine.running()
    if co and not isMain then
        coroutine.yield()
    end
end

local function JournalInUse()
    return EncounterJournal and EncounterJournal.IsShown and EncounterJournal:IsShown()
end

-- Reads the game's dungeon journal once: every dungeon's button picture and its bosses' portraits.
local function ScanJournal()
    if not (EJ_GetNumTiers and EJ_SelectTier and EJ_GetInstanceByIndex and EJ_GetInstanceInfo) then
        journal = {}
        return
    end
    local found = {}
    local current = EJ_GetCurrentTier and select(2, pcall(EJ_GetCurrentTier))
    local prevInst = type(_G.EncounterJournal) == "table" and _G.EncounterJournal.instanceID
    local okTiers, tiers = pcall(EJ_GetNumTiers)
    for tier = 1, okTiers and type(tiers) == "number" and tiers or 0 do
        if JournalInUse() then
            return -- the player is using it: changing its tier now would change their view; try again later
        end
        pcall(EJ_SelectTier, tier)
        for i = 1, 200 do
            local ok, id, name = pcall(EJ_GetInstanceByIndex, i, false)
            if not ok or type(id) ~= "number" then
                break
            end
            local okInfo, _, _, _, button, lore = pcall(EJ_GetInstanceInfo, id)
            local e = { art = okInfo and button or nil, lore = okInfo and lore or nil, bosses = {} }
            if EJ_SelectInstance then
                pcall(EJ_SelectInstance, id) -- the encounter calls read the selected dungeon
            end
            for j = 1, 40 do
                local okBoss, bossName, _, encounterID = pcall(EJ_GetEncounterInfoByIndex, j, id)
                if not (okBoss and type(bossName) == "string" and encounterID) then
                    okBoss, bossName, _, encounterID = pcall(EJ_GetEncounterInfoByIndex, j)
                end
                if not (okBoss and type(bossName) == "string" and encounterID) then
                    break
                end
                if EJ_GetCreatureInfo then
                    local okCreature, _, creatureName, _, display, icon = pcall(EJ_GetCreatureInfo, 1, encounterID)
                    if okCreature then
                        local face = { icon = icon, display = type(display) == "number" and display > 0 and display or nil,
                            encounter = encounterID }
                        for _, n in ipairs({ bossName, creatureName }) do
                            if type(n) == "string" and Simple(n) then
                                e.bosses[Simple(n)] = face
                            end
                        end
                    end
                end
            end
            local key = Key(name)
            if key then
                found[key] = e
                for _, k in ipairs({ ns.LootTable.KeyOf(name) or key, ns.LootTable.FamilyOf(name) or key }) do
                    found[k] = found[k] or e
                end
            end
            if type(current) == "number" then
                pcall(EJ_SelectTier, current) -- the player's view stays as it was while the scan pauses
            end
            Pause()
            if JournalInUse() then
                return
            end
            pcall(EJ_SelectTier, tier)
        end
    end
    if type(current) == "number" then
        pcall(EJ_SelectTier, current)
    end
    if type(prevInst) == "number" and prevInst > 0 and EJ_SelectInstance then
        pcall(EJ_SelectInstance, prevInst)
    end
    journal = found
end

-- True when the game has this texture file. A texture that is never shown asks the client for it; without the
-- needed API every file counts as there. Each file is checked once: the loot book asks on every redraw.
local probe
local existing = {} -- [file] = true / false
local function Exists(file)
    if type(file) == "number" then
        return true
    end
    if existing[file] ~= nil then
        return existing[file]
    end
    probe = probe or (UIParent and UIParent:CreateTexture(nil, "BACKGROUND"))
    if not (probe and probe.GetTextureFileID) then
        return true
    end
    probe:SetTexture(nil)
    local ok = pcall(probe.SetTexture, probe, file)
    local okID, id = pcall(probe.GetTextureFileID, probe)
    probe:SetTexture(nil)
    existing[file] = ok and okID and type(id) == "number" and id > 0 -- some clients answer 0 for a missing file
    return existing[file]
end

local loading = {} -- [key] = the file that exists, or false
local function LoadingScreen(key)
    if loading[key] == nil then
        loading[key] = false
        for _, f in ipairs(LOADING[key] or LOADING[ns.LootTable.Family(key)] or {}) do
            local file = type(f) == "number" and f or (SCREENS .. f)
            if Exists(file) then
                loading[key] = file
                break
            end
        end
    end
    return loading[key] or nil
end

-- The group finder's background pictures of every dungeon it lists, by dungeon key and name; read once. One
-- dungeon can be listed several times (other modes, events), and not every listed picture is in the game files.
local lfg -- [dungeon key or simple name] = { texture name, ... }: the background and the icon are both named after it
local function AddLfg(found, k, texture)
    if k then
        found[k] = found[k] or {}
        table.insert(found[k], texture)
    end
end

local function ScanLfg()
    local found = {}
    for id = 1, GetLFGDungeonInfo and 3500 or 0 do
        local ok, dungeonName, _, _, _, _, _, _, _, _, texture = pcall(GetLFGDungeonInfo, id)
        if ok and type(dungeonName) == "string" and type(texture) == "string" and texture ~= ""
            and not IsSecret(dungeonName, texture) then
            AddLfg(found, Key(dungeonName), texture)
            AddLfg(found, ns.LootTable.KeyOf(dungeonName), texture)
            AddLfg(found, ns.LootTable.FamilyOf(dungeonName), texture)
        end
        if id % 100 == 0 then
            Pause()
        end
    end
    lfg = found
end

-- The first group finder file (path + texture name) of the dungeon that the game has, or nil.
local function LfgFile(path, name, key)
    if not lfg then
        WarmUp() -- never read here at once: it froze the game; the book redraws when it is done
        return nil
    end
    for _, k in ipairs({ key or "", Key(name) or "", ns.LootTable.Family(key) or "", ns.LootTable.FamilyOf(name) or "" }) do
        for _, texture in ipairs(lfg[k] or {}) do
            if Exists(path .. texture) then
                return path .. texture
            end
        end
    end
    return nil
end

local function LfgBackground(name, key)
    return LfgFile(LFG_BACKGROUND, name, key)
end

-- The journal's entry of a dungeon; a wing the journal does not list on its own gets its whole dungeon's entry.
local function Journal(name, key)
    if not journal then
        WarmUp()
        return nil
    end
    return (key and journal[key]) or journal[Key(name) or ""] or journal[ns.LootTable.Family(key) or ""]
        or journal[ns.LootTable.FamilyOf(name) or ""]
end

-- The first of the named pictures of the dungeon (or its wings) that the game has: file and part, or nil.
local function KnownArt(key)
    for _, art in ipairs(KNOWN[key] or KNOWN[ns.LootTable.Family(key)] or {}) do
        if Exists(art[1]) then
            return art[1], art[2]
        end
    end
    return nil
end

-- Texture coordinates that cut `part` of a picture to the frame's width / height, from its middle.
local function Crop(part, ratio)
    local x0, x1, y0, y1, w, h = part[1], part[2], part[3], part[4], part[5], part[6]
    if w / h > ratio then
        local cut = (x1 - x0) * (1 - (h * ratio / w)) / 2
        return x0 + cut, x1 - cut, y0, y1
    end
    local cut = (y1 - y0) * (1 - (w / ratio / h)) / 2
    return x0, x1, y0 + cut, y1 - cut
end

-- Puts the dungeon's picture on a texture of width / height `ratio`; false when there is none.
local function SetDungeonArt(tex, name, key, ratio)
    local k = key or ns.LootTable.FamilyOf(name) or ""
    local file, part = LoadingScreen(k), LOADING_PART
    if not file then
        file, part = LfgBackground(name, key), LFG_PART
    end
    local e = not file and Journal(name, key)
    if e and e.art and Exists(e.art) then
        file, part = e.art, BUTTON_PART
    elseif e and e.lore and Exists(e.lore) then
        file, part = e.lore, LORE_PART
    end
    if not file then
        file, part = KnownArt(k)
    end
    if not file and OWN[k] then
        file, part = OWN_MEDIA .. OWN[k], OWN_PART
    end
    if not file or not pcall(tex.SetTexture, tex, file) then
        return false
    end
    tex:SetTexCoord(Crop(part, ratio))
    return true
end

-- ----- boss faces -----
-- A boss's look (display ID) comes from the loot table, the journal, or is learned from its NPC ID: a hidden model
-- is given the creature, and once the game has loaded it the model tells its display ID. Learned looks are kept in
-- the saved variables, so each boss is looked up once.
local LEARN_WAIT, LEARN_TRIES = 2.5, 4 -- seconds to wait for one try; tries before giving up for this session

local function Looks()
    if type(WhoWonThatDB) ~= "table" then
        return {}
    end
    if type(WhoWonThatDB.bossLooks) ~= "table" then
        WhoWonThatDB.bossLooks = {}
    end
    return WhoWonThatDB.bossLooks
end

local queue, queued, gaveUp = {}, {}, {}
local model, job

local function Ask(m, npc)
    if m.ClearModel then
        pcall(m.ClearModel, m)
    end
    pcall(m.SetCreature, m, npc)
end

local function Tick(self, elapsed)
    if not job then
        local npc = table.remove(queue, 1)
        if not npc then
            self:Hide()
            return
        end
        job = { npc = npc, tries = 1, wait = 0 }
        Ask(self, npc)
        return
    end
    job.wait = job.wait + elapsed
    local ok, display = pcall(self.GetDisplayInfo, self)
    -- a display ID equal to the last boss's may still be the old model: only trust it after a retry
    if ok and type(display) == "number" and display > 0 and (display ~= self.lastDisplay or job.tries > 1) then
        Looks()[job.npc] = display
        self.lastDisplay, job = display, nil
        if onLearned then
            onLearned()
        end
    elseif job.wait >= LEARN_WAIT then
        if job.tries >= LEARN_TRIES then
            gaveUp[job.npc], job = true, nil
        else
            job.tries, job.wait = job.tries + 1, 0
            Ask(self, job.npc)
        end
    end
end

local function Learn(npc)
    if queued[npc] or gaveUp[npc] or not (CreateFrame and UIParent) then
        return
    end
    if not model then
        local ok, m = pcall(CreateFrame, "PlayerModel", nil, UIParent)
        if not ok or not m or not m.SetCreature or not m.GetDisplayInfo then
            gaveUp[npc] = true
            return
        end
        model = m
        m:SetSize(64, 64)
        m:SetPoint("TOPLEFT", UIParent, "BOTTOMRIGHT", 200, -200) -- shown (so it loads) but off the screen
        m:SetScript("OnUpdate", Tick)
    end
    queued[npc] = true
    queue[#queue + 1] = npc
    model:Show()
end

-- Puts the boss's face on a texture: a round portrait when its look is known (`look` from the loot table, the
-- journal, or learned), else the journal's boss picture. Returns false (and starts learning the look from npcID)
-- when there is nothing to show yet.
local function SetBossFace(tex, dungeonName, key, bossName, npcID, look)
    local e = Journal(dungeonName, key)
    local face = e and e.bosses[Simple(bossName) or ""]
    local display = look or (face and face.display) or (npcID and Looks()[npcID])
    if display and SetPortraitTextureFromCreatureDisplayID
        and pcall(SetPortraitTextureFromCreatureDisplayID, tex, display) then
        tex:SetTexCoord(0, 1, 0, 1)
        return true
    end
    if face and face.icon and pcall(tex.SetTexture, tex, face.icon) then
        tex:SetTexCoord(0.2, 0.8, 0, 1) -- the middle of the journal's 128 x 64 boss picture
        return true
    end
    if npcID then
        Learn(npcID)
    end
    return false
end

-- What the boss page shows beside the loot: the model's display ID (the loot table's, the journal's or a learned one)
-- and the journal's few words about the fight (nil while the journal is not read yet or has none). Both can still
-- be nil: the page then simply shows less.
local descriptions = {} -- [encounter ID] = text, or false once the journal had none
local function BossInfo(dungeonName, key, bossName, npcID, look)
    local e = Journal(dungeonName, key)
    local face = e and e.bosses[Simple(bossName) or ""]
    local display = look or (face and face.display) or (npcID and Looks()[npcID]) or nil
    local text
    local id = face and face.encounter
    if id then
        text = descriptions[id]
        if text == nil then
            text = false
            if EJ_GetEncounterInfo then
                local ok, _, description = pcall(EJ_GetEncounterInfo, id)
                if ok and type(description) == "string" and not IsSecret(description) and description ~= "" then
                    text = description
                end
            end
            descriptions[id] = text
        end
    end
    return display, text or nil
end

local function OnFaceLearned(fn)
    onLearned = fn
end

-- The dungeon pictures come from long scans of the group finder and the journal; done at once when the loot book
-- first opened, they froze the game. A while after login they are read in the background, a little each frame.
-- Started again when needed: the journal is skipped while the player has it open.
local warmer, scan
function WarmUp()
    if scan or not CreateFrame then
        return -- already reading
    end
    local had = (lfg and 1 or 0) + (journal and 1 or 0)
    scan = coroutine.create(function()
        if not lfg then
            ScanLfg()
        end
        if not journal then
            ScanJournal()
        end
    end)
    warmer = warmer or CreateFrame("Frame")
    warmer:SetScript("OnUpdate", function(self)
        local ok, err = coroutine.resume(scan)
        if not ok and geterrorhandler then
            geterrorhandler()(err)
        end
        if not ok or coroutine.status(scan) == "dead" then
            scan = nil
            self:SetScript("OnUpdate", nil)
            self:Hide()
            -- a redraw only when something new was read: the journal is skipped while open, and a redraw that
            -- starts the scan again would otherwise go on every frame
            if ok and onLearned and (lfg and 1 or 0) + (journal and 1 or 0) > had then
                onLearned()
            end
        end
    end)
    warmer:Show()
end

-- A while after login, learn in the background the faces of the bosses the loot table has no look for (once: the
-- learned looks are saved), so the loot book shows them right away.
local LOGIN_DELAY = 15 -- seconds: after the login rush
local starter = CreateFrame("Frame")
starter:RegisterEvent("PLAYER_LOGIN")
starter:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    if not (C_Timer and C_Timer.After) then
        return
    end
    C_Timer.After(LOGIN_DELAY, function()
        WarmUp()
        local known = Looks()
        for _, npc in ipairs(ns.LootTable.MissingLooks()) do
            if not known[npc] then
                Learn(npc)
            end
        end
    end)
end)

-- ----- boss levels -----
-- A boss's level comes from the loot table; for a boss it has none for (the Forever dungeons) it is noted when you
-- target the boss or fight it, and kept in the saved variables.
local function Levels()
    if type(WhoWonThatDB) ~= "table" then
        return {}
    end
    if type(WhoWonThatDB.bossLevels) ~= "table" then
        WhoWonThatDB.bossLevels = {}
    end
    return WhoWonThatDB.bossLevels
end

local function NoteLevel(unit)
    local guid = UnitGUID and UnitGUID(unit)
    if not ns.PlainString(guid) then
        return
    end
    local kind, npc = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    npc = (kind == "Creature" or kind == "Vehicle") and tonumber(npc)
    local level = npc and ns.LootTable.IsBossNPC(npc) and UnitLevel(unit)
    if level and ns.PlainNumber(level) and level > 0 then -- (-1: the game hides it behind a skull)
        Levels()[npc] = level
    end
end

local function BossLevel(npc, level)
    return level or (npc and Levels()[npc]) or nil
end

local watcher = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "ENCOUNTER_START", "INSTANCE_ENCOUNTER_ENGAGE_UNIT" }) do
    pcall(watcher.RegisterEvent, watcher, event)
end
watcher:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_TARGET_CHANGED" then
        NoteLevel("target")
        return
    end
    NoteLevel("target")
    for i = 1, 5 do
        NoteLevel("boss" .. i)
    end
end)

-- The round badge with a boss's level, coloured by how hard it is for you ("?" while not known).
local function MakeLevelBadge(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(20, 20)
    local ring = f:CreateTexture(nil, "BACKGROUND")
    ring:SetAllPoints()
    ring:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    ring:SetVertexColor(0.8, 0.65, 0.2, 1)
    local disc = f:CreateTexture(nil, "BORDER")
    disc:SetPoint("TOPLEFT", 1.5, -1.5)
    disc:SetPoint("BOTTOMRIGHT", -1.5, 1.5)
    disc:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    disc:SetVertexColor(0.04, 0.04, 0.04, 1)
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.text:SetPoint("CENTER", 0, 0)
    f.ring, f.disc = ring, disc
    f.dragon = f:CreateTexture(nil, "OVERLAY") -- a rare nobody has seen the level of: the game's silver star
    f.dragon:SetPoint("TOPLEFT", -2, 2)
    f.dragon:SetPoint("BOTTOMRIGHT", 2, -2)
    f.dragon:Hide()
    return f
end

-- The silver dragon the game puts around a rare's portrait, sized for a portrait `face` wide.
local RARE_FRAME = "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Silver"
local function MakeRareFrame(parent, portrait, face)
    local tex = parent:CreateTexture(nil, "OVERLAY", nil, 1)
    local scale = face / 58 -- the game's target frame: a portrait of 58 with a dragon of 80 x 79, a little to the right
    tex:SetSize(80 * scale, 79 * scale)
    tex:SetPoint("CENTER", portrait, "CENTER", 4 * scale, 0)
    pcall(tex.SetAtlas, tex, RARE_FRAME)
    tex:Hide()
    return tex
end

local function SetLevelBadge(badge, npc, level, rare)
    level = BossLevel(npc, level)
    local dragon = rare and not level and pcall(badge.dragon.SetAtlas, badge.dragon, "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Star")
    badge.dragon:SetShown(dragon or false)
    badge.ring:SetShown(not dragon)
    badge.disc:SetShown(not dragon)
    badge.text:SetShown(not dragon)
    if rare then
        badge.ring:SetVertexColor(0.75, 0.78, 0.82, 1)
    else
        badge.ring:SetVertexColor(0.8, 0.65, 0.2, 1)
    end
    badge.text:SetText(level and tostring(level) or "?")
    local color = level and GetQuestDifficultyColor and GetQuestDifficultyColor(level)
    if color then
        badge.text:SetTextColor(color.r, color.g, color.b)
    else
        badge.text:SetTextColor(0.8, 0.8, 0.8)
    end
    badge:Show()
end

-- ===== shared with the other files =====
ns.BookArt = { SetDungeonArt = SetDungeonArt, SetBossFace = SetBossFace, BossInfo = BossInfo,
    OnFaceLearned = OnFaceLearned, Exists = Exists,
    BossLevel = BossLevel, MakeLevelBadge = MakeLevelBadge, SetLevelBadge = SetLevelBadge, MakeRareFrame = MakeRareFrame }
