-- Who Won That: loot method alert. The player is told at once (a card at the top of the screen, a sound and a chat
-- line) about every change the group leader makes to how loot is shared: the loot method, the master looter and the
-- quality threshold. With Master Loot one player hands out the loot and nobody rolls, so the roll window stays
-- empty: that is also told on joining (or logging in into) a group that already uses it. The card looks
-- like Quest Tracker Pro's alerts (and sits under one that is on screen) and fades on its own; a click on it, or on
-- the "Master Loot" word in the chat line, explains what Master Loot is.
-- While Master Loot is on, the usual way is followed: the master looter (or the leader, or in a raid an assistant
-- calling for a roll) puts an item up in chat, the group types /roll, and the master looter hands it to someone. The roll window shows that item, every /roll as it
-- comes in, and who got it ("X receives loot" in chat); an item handed out without a roll is shown too.
local _, ns = ...

local IsSecret, PlainString, PlainNumber = ns.IsSecret, ns.PlainString, ns.PlainNumber
local L = ns.L
local InAnyGroup = ns.InAnyGroup

local MASTER = (Enum and Enum.LootMethod and Enum.LootMethod.Masterlooter) or 2
-- the game's own (translated) names of the other loot methods, by LootMethod value or by the old string names
local METHOD_NAME = {
    [0] = "LOOT_FREE_FOR_ALL", [1] = "LOOT_ROUND_ROBIN", [3] = "LOOT_GROUP_LOOT", [4] = "LOOT_NEED_BEFORE_GREED",
    [5] = "LOOT_PERSONAL_LOOT",
    freeforall = "LOOT_FREE_FOR_ALL", roundrobin = "LOOT_ROUND_ROBIN", group = "LOOT_GROUP_LOOT",
    needbeforegreed = "LOOT_NEED_BEFORE_GREED", personalloot = "LOOT_PERSONAL_LOOT",
}
local ICON_ON = "Interface\\GroupFrame\\UI-Group-MasterLooter"
local ICON_OFF = "Interface\\Buttons\\UI-GroupLoot-Dice-Up" -- rolls are back
local CARD_W, CARD_PAD, CARD_ICON = 380, 12, 32
local HOLD = 7                  -- seconds the card stays before it fades
local QTP_ALERT = "QuestTrackerProAlertFrame"
local LINK_ACTION = "masterloot" -- |Haddon:WhoWonThat:masterloot|h: Blizzard's link type for addons
local DEFAULT_THRESHOLD = 2      -- uncommon: the game's default loot threshold
-- group chats an item is put up in (only while Master Loot is on)
local ANNOUNCE_EVENTS = { "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING", "CHAT_MSG_PARTY",
    "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_SAY" }
local LOOT_OTHER = { "LOOT_ITEM", "LOOT_ITEM_MULTIPLE" }          -- "X receives loot: [item]."
local LOOT_SELF = { "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE" } -- "You receive loot: [item]."
local QUALITY_OF_COLOR = { ["9d9d9d"] = 0, ffffff = 1, ["1eff00"] = 2, ["0070dd"] = 3, a335ee = 4, ff8000 = 5,
    e6cc80 = 6 }

local card          -- built on first use
local events        -- the chat events, heard only while Master Loot is on
local patterns      -- compiled game strings: { other = {...}, self = {...}, roll = pattern, rollKinds = {...} }
local state         -- { master, looter, method, threshold } of the group we are in; nil outside
local started = false

local function Enabled()
    return ns.db ~= nil and ns.db.masterLootAlert ~= false
end

-- The unit of the master looter from the game's party / raid index, or nil.
local function LooterUnit(partyID, raidID)
    if PlainNumber(partyID) then
        return partyID == 0 and "player" or ("party" .. partyID)
    elseif PlainNumber(raidID) and raidID > 0 then
        return "raid" .. raidID
    end
    return nil
end

local function LooterName(unit)
    if not (unit and UnitName) then
        return nil
    end
    local ok, name = pcall(UnitName, unit)
    if ok and ns.UsableName(name) then
        return name
    end
    return nil
end

-- The group's loot quality threshold, or nil when the game does not tell.
local function Threshold()
    if GetLootThreshold then
        local ok, t = pcall(GetLootThreshold)
        if ok and PlainNumber(t) then
            return t
        end
    end
    return nil
end

-- The group's loot method now, or nil outside a group or when the game does not tell.
local function Current()
    if not InAnyGroup() then
        return nil
    end
    local ok, method, partyID, raidID
    if C_PartyInfo and C_PartyInfo.GetLootMethod then
        ok, method, partyID, raidID = pcall(C_PartyInfo.GetLootMethod)
    elseif GetLootMethod then
        ok, method, partyID, raidID = pcall(GetLootMethod)
    end
    if not ok or method == nil or IsSecret(method) then
        return nil
    end
    local master = method == MASTER or method == "master"
    local unit = master and LooterUnit(partyID, raidID)
    return { master = master, method = method, looter = LooterName(unit), isMe = unit == "player",
        threshold = Threshold() }
end

local function MethodName(method)
    local key = METHOD_NAME[method]
    local text = key and _G[key]
    if type(text) ~= "string" or text == "" then
        return nil
    end
    -- the game's strings read "Loot: Free for All" (a wide colon in Chinese): our lines bring their own label
    return text:match(":%s*(.+)$") or text:match("：%s*(.+)$") or text
end

-- "[Master Loot]" as a link in our chat lines; a click explains it (ShowHelp).
local function Link()
    local text = "[" .. L("ml_link") .. "]"
    local link
    if LinkUtil and LinkUtil.FormatLink and LinkTypes and LinkTypes.AddOn then
        local ok, made = pcall(LinkUtil.FormatLink, LinkTypes.AddOn, text, "WhoWonThat", LINK_ACTION)
        link = ok and made or nil
    end
    link = link or ("|Haddon:WhoWonThat:" .. LINK_ACTION .. "|h" .. text .. "|h")
    return ns.CODES.brand .. link .. "|r"
end

-- What Master Loot is and what it means for the player, in the game's link tooltip (it has its own close button).
local function ShowHelp()
    local tip = ItemRefTooltip or GameTooltip
    if not tip then
        return
    end
    if tip == ItemRefTooltip then
        tip:SetOwner(UIParent, "ANCHOR_PRESERVE")
    else
        tip:SetOwner(UIParent, "ANCHOR_CURSOR")
    end
    tip:ClearLines()
    tip:AddLine(L("ml_link"), ns.RGB("caution"))
    for i = 1, 4 do
        if i > 1 then
            tip:AddLine(" ")
        end
        -- the fair-play part (3 and 4) a little quieter than how it works
        local r, g, b = 1, 1, 1
        if i > 2 then
            r, g, b = ns.RGB("muted")
        end
        tip:AddLine(L("ml_help_" .. i), r, g, b, true)
    end
    if state and state.master then
        tip:AddLine(" ")
        tip:AddLine(state.isMe and L("ml_on_you") or (state.looter and L("ml_on_by", state.looter))
            or L("ml_on_plain"), ns.RGB("muted"))
    end
    tip:Show()
end

-- Every addon's link comes to this one event: only ours counts.
local function OnLink(_, link)
    if PlainString(link) and link == "addon:WhoWonThat:" .. LINK_ACTION then
        ShowHelp()
    end
end

if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback("SetItemRef", OnLink, ns)
elseif hooksecurefunc and SetItemRef then
    hooksecurefunc("SetItemRef", function(link) OnLink(nil, link) end)
end

local function Place(f)
    f:ClearAllPoints()
    local qtp = _G[QTP_ALERT]
    if qtp and qtp.IsShown and qtp:IsShown() then
        f:SetPoint("TOP", qtp, "BOTTOM", 0, -6)
    else
        f:SetPoint("TOP", UIParent, "TOP", 0, -115)
    end
end

local function CardUpdate(self)
    if self:IsMouseOver() then
        self.hideAt = math.max(self.hideAt, GetTime() + 1)
    end
    local left = self.hideAt - GetTime()
    if left <= 0 then
        self:Hide()
    else
        self:SetAlpha(math.min(1, left))
    end
end

local function CardFace(parent)
    local f = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(CARD_W, 56)
    f.themeKind = ns.Theme.Panel(f)
    f.stripe = f:CreateTexture(nil, "BORDER")
    f.stripe:SetPoint("TOPLEFT", 3, -3)
    f.stripe:SetPoint("BOTTOMLEFT", 3, 3)
    f.stripe:SetWidth(3)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(CARD_ICON, CARD_ICON)
    f.icon:SetPoint("LEFT", CARD_PAD + 2, 0)
    f.title = f:CreateFontString(nil, "OVERLAY")
    ns.Theme.SetFont(f.title, 15, true)
    f.title:SetJustifyH("LEFT")
    f.sub = f:CreateFontString(nil, "OVERLAY")
    ns.Theme.SetFont(f.sub, 12)
    f.sub:SetJustifyH("LEFT")
    f.sub:SetWordWrap(true)
    f.sub:SetTextColor(ns.RGB("muted"))
    local textX = CARD_PAD + 2 + CARD_ICON + 10
    f.title:SetPoint("TOPLEFT", textX, -CARD_PAD)
    f.title:SetWidth(CARD_W - textX - CARD_PAD)
    f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -3)
    f.sub:SetWidth(CARD_W - textX - CARD_PAD)
    return f
end

local function FillCard(f, title, sub, icon, color)
    local r, g, b = ns.RGB(color)
    f.stripe:SetColorTexture(r, g, b, 0.95)
    f.title:SetText(title)
    f.title:SetTextColor(r, g, b)
    f.icon:SetTexture(icon)
    f.sub:SetText(sub or "")
    f.sub:SetShown(sub ~= nil)
    local h = (f.title:GetStringHeight() or 15) + (sub and ((f.sub:GetStringHeight() or 12) + 3) or 0)
    f:SetHeight(math.max(CARD_ICON + 2 * CARD_PAD - 4, math.ceil(h) + 2 * CARD_PAD))
end

local function BuildCard()
    local f = CardFace(UIParent)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:EnableMouse(true) -- a click explains Master Loot, a right-click hides the card
    f.pop = ns.Anim.MakePop(f, 1.08, 0.25, true)
    f:SetScript("OnUpdate", CardUpdate)
    f:SetScript("OnMouseUp", function(self, button)
        self:Hide()
        if button ~= "RightButton" and self.help then
            ShowHelp()
        end
    end)
    f:SetScript("OnEnter", function(self)
        self.hideAt = math.max(self.hideAt, GetTime() + 2) -- stays while the mouse is on it
    end)
    f:Hide()
    if ns.PadBeside then ns.PadBeside(f, function() f:Hide() end) end
    return f
end

-- The card at the top of the screen: `color` a palette name, `sub` the line under the title (or nil).
local function ShowCard(title, sub, icon, color, help)
    if not card then
        card = BuildCard()
        if MonraScale then MonraScale.Register(card) end
    end
    card.help = help
    FillCard(card, title, sub, icon, color)
    Place(card)
    card.hideAt = GetTime() + HOLD
    card:SetAlpha(1)
    card:Show()
    ns.Anim.Play(card.pop)
end

-- A card that only shows what the alert looks like (the settings' picture).
ns.SampleAlertCard = function(parent)
    local f = CardFace(parent)
    FillCard(f, L("lm_changed"), L("lm_by_leader"), ICON_OFF, "caution")
    return f, CARD_W
end

local function Announce(title, sub, icon, color, help)
    ShowCard(title, sub, icon, color, help)
    if PlaySound and SOUNDKIT then
        pcall(PlaySound, SOUNDKIT.RAID_WARNING or 8959, "Master")
    end
end

-- Master Loot turned on or off, or handed to another player.
local function Alert(title, sub, on)
    local color = on and "near" or "good"
    local line = L(on and "ml_chat_on" or "ml_chat_off", Link() .. ns.CODES[color])
    ns.Print(ns.CODES[color] .. line .. "|r" .. (sub and (" - " .. sub) or ""), ns.ActiveChat())
    Announce(title, sub, on and ICON_ON or ICON_OFF, color, true)
end

-- Any other change the leader made: `was` the old value's name, or nil.
local function Changed(title, was)
    local sub = was and L("lm_was", was) or L("lm_by_leader")
    ns.Print(ns.CODES.caution .. title .. "|r - " .. sub, ns.ActiveChat())
    Announce(title, sub, ICON_OFF, "caution", false)
end

local function QualityName(q)
    local text = q and _G["ITEM_QUALITY" .. q .. "_DESC"]
    return type(text) == "string" and text ~= "" and text or nil
end

-- A new threshold matters for every method but Free for All and Personal Loot.
local function CheckThreshold(before, now)
    local name = QualityName(now.threshold)
    local m = now.method
    if name and before.threshold and now.threshold ~= before.threshold
        and m ~= 0 and m ~= 5 and m ~= "freeforall" and m ~= "personalloot" then
        Changed(L("lt_title", name), QualityName(before.threshold))
        return true
    end
    return false
end

local function OnSub(s)
    if s.isMe then
        return L("ml_on_you")
    end
    return s.looter and L("ml_on_by", s.looter) or L("ml_on_plain")
end

local function Short(name)
    return (ns.ShortName(name):match("^(%S+)") or ""):lower()
end

-- The group member called `name`: unit, full name, class. Nil for anyone outside the group.
local function Member(name)
    if not ns.UsableName(name) then
        return nil
    end
    local want = Short(name)
    for _, unit in ipairs(ns.RW.GroupUnits()) do
        local ok, n = pcall(UnitName, unit)
        if ok and ns.UsableName(n) and Short(n) == want then
            local full = ns.UnitFullName(unit) or n
            local okc, _, class = pcall(UnitClass, unit)
            return unit, full, okc and PlainString(class) and class or nil
        end
    end
    return nil
end

local function Compiled()
    if patterns then
        return patterns
    end
    patterns = { other = {}, self = {} }
    local function Add(list, names)
        for _, n in ipairs(names) do
            local text = _G[n]
            if PlainString(text) and text:find("%%") then
                list[#list + 1] = (ns.CompileFormat(text))
            end
        end
    end
    Add(patterns.other, LOOT_OTHER)
    Add(patterns.self, LOOT_SELF)
    local roll = _G.RANDOM_ROLL_RESULT
    if PlainString(roll) then
        patterns.roll, patterns.rollKinds = ns.CompileFormat(roll)
    end
    return patterns
end

local function Quality(link)
    if C_Item and C_Item.GetItemQualityByID then
        local ok, q = pcall(C_Item.GetItemQualityByID, link)
        if ok and PlainNumber(q) then
            return q
        end
    end
    local iq = link:match("^|cnIQ(%d+):")
    if iq then
        return tonumber(iq)
    end
    return QUALITY_OF_COLOR[(link:match("^|c%x%x(%x%x%x%x%x%x)") or ""):lower()]
end

-- Items under the group's loot threshold are not handed out by the master looter.
local function HandedOut(link)
    local threshold = Threshold() or DEFAULT_THRESHOLD
    local q = Quality(link)
    return q == nil or q >= threshold
end

-- True when the game says so about the unit (a secret or failed answer counts as no).
local function UnitIs(fn, unit)
    if type(fn) ~= "function" then
        return false
    end
    local ok, yes = pcall(fn, unit)
    return ok and not IsSecret(yes) and yes == true
end

-- Words that make an assistant's message a call to roll: "/roll", "roll", "/rnd" (the slash commands are the same
-- in every language).
local function CallsRoll(lower)
    return lower:find("roll", 1, true) ~= nil or lower:find("rnd", 1, true) ~= nil
end

-- A message from the master looter or the group leader with item links: those items are put up for /roll. In a raid
-- an assistant often calls the rolls too: their message counts when it is a raid warning or asks for a roll (they also
-- link items for other reasons, which must not open a roll).
local function OnAnnounce(msg, sender, event)
    if not (state and state.master) or not PlainString(msg) or not msg:find("|Hitem:", 1, true) then
        return
    end
    local unit = Member(sender)
    if not unit then
        return
    end
    local lower = msg:gsub("|H.-|h.-|h", ""):lower() -- item names out: only the words around them
    local isLooter = state.isMe and unit == "player" or (state.looter and Short(state.looter) == Short(sender))
    local trusted = isLooter or UnitIs(UnitIsGroupLeader, unit)
    if not trusted and UnitIs(UnitIsGroupAssistant, unit) and IsInRaid and IsInRaid() then
        trusted = event == "CHAT_MSG_RAID_WARNING" or CallsRoll(lower)
    end
    if not trusted then
        return
    end
    -- "/roll 10" (or "roll 10") in the message: the range asked for; otherwise the range most players roll in
    local _, top = lower:match("roll%s+(%d+)%s*%-%s*(%d+)") -- "/roll 1-10"
    local high = tonumber(top or lower:match("roll%s+(%d+)") or "")
    if high and (high < 2 or high > 1000000) then
        high = nil
    end
    for link in msg:gmatch("|c[^|]*|Hitem:.-|h%[.-%]|h|r") do
        if HandedOut(link) then
            ns.RollWindow.MasterAnnounce(link, high)
        end
    end
end

-- "X rolls 55 (1-100)" of a group member.
local function OnSystem(msg)
    local p = Compiled()
    if not (p.roll and state and state.master) or not PlainString(msg) then
        return
    end
    local caps = { msg:match(p.roll) }
    if #caps == 0 then
        return
    end
    local name, nums = nil, {}
    for i, kind in ipairs(p.rollKinds) do
        if kind == "s" then
            name = name or caps[i]
        else
            nums[#nums + 1] = tonumber(caps[i])
        end
    end
    local roll, low, high = nums[1], nums[2], nums[3]
    if not (roll and low and high and low >= 0 and high > low and high <= 1000000) then
        return
    end
    local unit, full, class = Member(name)
    if unit then
        ns.RollWindow.MasterRoll(full, class, unit == "player", roll, low, high)
    end
end

-- "X receives loot: [item]." / "You receive loot: [item]." while Master Loot is on: the master looter took it or
-- handed it to X.
local function OnLoot(msg)
    if not (state and state.master) or not PlainString(msg) then
        return
    end
    local p = Compiled()
    local item, who
    for _, pattern in ipairs(p.self) do
        local a, b = msg:match(pattern)
        item = (a and a:find("|Hitem:", 1, true) and a) or (b and b:find("|Hitem:", 1, true) and b) or nil
        if item then
            local ok, me = pcall(UnitName, "player")
            who = ok and me or nil
            break
        end
    end
    if not item then
        for _, pattern in ipairs(p.other) do
            local a, b = msg:match(pattern)
            if a and b then
                if a:find("|Hitem:", 1, true) then
                    item, who = a, b
                elseif b:find("|Hitem:", 1, true) then
                    item, who = b, a
                end
            end
            if item then
                break
            end
        end
    end
    if not item or not HandedOut(item) then
        return
    end
    local unit, full, class = Member(who)
    if not unit then
        return
    end
    if ns.RollWindow.MasterLooted(item, full, class, unit == "player") and ns.summaryRun then
        ns.RecordWin({ itemHyperlink = item,
            winner = { playerName = full, playerClass = class, isSelf = unit == "player", kind = "master" } })
    end
end

local function OnEvent(_, event, msg, sender)
    if event == "CHAT_MSG_SYSTEM" then
        OnSystem(msg)
    elseif event == "CHAT_MSG_LOOT" then
        OnLoot(msg)
    else
        OnAnnounce(msg, sender, event)
    end
end

-- The chat is read only while Master Loot is on.
local function Listen(on)
    if on and not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", OnEvent)
    end
    if not events then
        return
    end
    for _, ev in ipairs(ANNOUNCE_EVENTS) do
        if on then
            pcall(events.RegisterEvent, events, ev)
        else
            events:UnregisterEvent(ev)
        end
    end
    for _, ev in ipairs({ "CHAT_MSG_SYSTEM", "CHAT_MSG_LOOT" }) do
        if on then
            pcall(events.RegisterEvent, events, ev)
        else
            events:UnregisterEvent(ev)
        end
    end
end

-- Compares the loot settings with the ones seen before and tells what changed. `fresh` = a group we have just joined
-- (or logged in into): Master Loot there is told at once.
local function Check(fresh)
    local now = Current()
    local before = state
    if not now and before and InAnyGroup() then
        return -- the game does not tell right now: keep what we know, so the next change is still seen
    end
    -- a name or threshold the game does not tell yet must not hide the next change
    if now and before then
        now.threshold = now.threshold or before.threshold
        if now.master and before.master then
            now.looter = now.looter or before.looter
        end
    end
    state = now
    Listen(now ~= nil and now.master and ns.db ~= nil and ns.db.rollWindow ~= false)
    if not (now and Enabled()) then
        return
    end
    if not before then
        if fresh and now.master then
            Alert(L("ml_on_title"), OnSub(now), true)
        end
        return
    end
    if now.master and not before.master then
        Alert(L("ml_on_title"), OnSub(now), true)
    elseif before.master and not now.master then
        local name = MethodName(now.method)
        Alert(L("ml_off_title"), name and L("ml_off_method", name) or nil, false)
    elseif now.method ~= before.method then
        local name = MethodName(now.method)
        Changed(name and L("lm_title", name) or L("lm_changed"), MethodName(before.method))
    elseif now.master and now.looter and before.looter and now.looter ~= before.looter then
        Alert(L("ml_on_title"), OnSub(now), true) -- another player hands out the loot now
    else
        CheckThreshold(before, now)
    end
end

-- PLAYER_ENTERING_WORLD: the first one of a session sets the start; a login into a group with Master Loot is told,
-- a /reload stays quiet (the player has already been told).
local function OnEnteringWorld(isLogin)
    if started then
        return
    end
    started = true
    state = nil
    Check(isLogin == true)
end

-- PARTY_LOOT_METHOD_CHANGED
local function OnChanged()
    if started then
        Check(true)
    end
end

-- GROUP_ROSTER_UPDATE: joining a group is told like a change; leaving it forgets the group's method in silence.
local function OnRoster()
    if not started then
        return
    end
    if not InAnyGroup() then
        state = nil
        Listen(false)
    elseif not state then
        Check(true)
    end
end

ns.MasterLoot = { OnEnteringWorld = OnEnteringWorld, OnChanged = OnChanged, OnRoster = OnRoster, Link = Link }
