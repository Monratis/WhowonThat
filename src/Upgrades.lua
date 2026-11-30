-- Who Won That: Pawn's upgrade arrow on the items you roll on. With Pawn installed, an item that Pawn calls an
-- upgrade for one of your scales shows Pawn's green arrow and the gain ("+12%") on the roll buttons and in the roll
-- window (there with the scale's name too), so Need or Greed is an easy call. Pawn is optional: without it, or
-- before it has set itself up, nothing is shown.
local _, ns = ...

local L = ns.L
local UsableName = ns.UsableName

local ARROW = "|TInterface\\AddOns\\Pawn\\Textures\\UpgradeArrow:0|t"
local GREEN = ns.CODES.good
local BIG = 100 -- Pawn's PawnBigUpgradeThreshold: a gain this large (an empty slot) is shown without a number

-- [item link] = { pct = 0.12, scale = "Fury" }, { ilvl = 5 } or false (not an upgrade). Forgotten when your gear
-- changes, because Pawn compares against what you wear.
local answers = {}

local function PawnReady()
    if type(_G.PawnIsReady) ~= "function" or type(_G.PawnGetItemData) ~= "function"
        or type(_G.PawnIsItemAnUpgrade) ~= "function" then
        return false
    end
    local ok, ready = pcall(_G.PawnIsReady)
    return ok and ready == true
end

-- True when the client has the item's data, so an empty answer from Pawn is final (not "still loading").
local function ItemKnown(link)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not getInfo then
        return false
    end
    local ok, name = pcall(getInfo, link)
    return ok and type(name) == "string"
end

-- What Pawn says about one item: the biggest gain over your gear on any of your shown scales, or the item level
-- gain when Pawn only compares item levels for it. false = not an upgrade, nil = Pawn cannot tell yet.
local function Ask(link)
    local ok, item = pcall(_G.PawnGetItemData, link)
    if not ok or type(item) ~= "table" or not item.Link then
        return ItemKnown(link) and false or nil -- not gear (Pawn has no stats for it) or data still loading
    end
    local done, upgrades, ilvlGain = pcall(_G.PawnIsItemAnUpgrade, item)
    if not done then
        return nil
    end
    local best
    if type(upgrades) == "table" then
        for _, u in ipairs(upgrades) do
            if type(u) == "table" and type(u.PercentUpgrade) == "number" and (not best or u.PercentUpgrade > best.pct) then
                best = { pct = u.PercentUpgrade, scale = u.LocalizedScaleName or u.ScaleName }
            end
        end
    end
    if best then
        return best
    end
    local common = _G.PawnCommon
    if type(ilvlGain) == "number" and ilvlGain > 0 and type(common) == "table" and common.ShowItemLevelUpgrades then
        return { ilvl = ilvlGain }
    end
    return false
end

local function GainText(answer)
    if answer.ilvl then
        return L("upgrade_ilvl", answer.ilvl)
    elseif answer.pct >= BIG then
        return nil
    end
    local percent = answer.pct * 100
    return percent < 10 and string.format("+%.1f%%", percent) or string.format("+%d%%", math.floor(percent + 0.5))
end

-- Pawn's answer for an item ({ pct, scale } or { ilvl }), or nil when it is no upgrade for you (or Pawn is not
-- there, or the option is off).
-- Pawn's answer whatever the display option says: an answer table, false (no upgrade) or nil (no Pawn, or it
-- cannot tell yet). Kept until your gear changes.
local function RawAnswer(link)
    if type(link) ~= "string" or (issecretvalue and issecretvalue(link)) or not PawnReady() then
        return nil
    end
    local answer = answers[link]
    if answer == nil then
        answer = Ask(link)
        if answer ~= nil then
            answers[link] = answer
        end
    end
    return answer
end

local function Answer(link)
    if not (ns.db and ns.db.showUpgrades) then
        return nil
    end
    return RawAnswer(link) or nil
end

-- For auto rolls: true when the item may be an upgrade for you. With Pawn, only its firm "no" counts as no (an item
-- still loading is treated as a possible upgrade); without Pawn there is nothing to protect.
local function MaybeUpgrade(link)
    if not PawnReady() then
        return false
    end
    return RawAnswer(link) ~= false
end

-- True when Pawn already answered for this item, so asking again costs nothing.
local function UpgradeAnswered(link)
    return type(link) == "string" and answers[link] ~= nil
end

-- How much better the item is than your gear on your best Pawn scale (0.12 = 12%), or nil when it is no upgrade
-- or only a higher item level.
local function UpgradeGain(link)
    local answer = Answer(link)
    return answer and answer.pct or nil
end

-- Pawn's arrow and the gain, in green, or nil when the item is no upgrade for you (or Pawn is not there, or the
-- option is off). withScale adds the name of the scale with the biggest gain.
local function UpgradeMarker(link, withScale)
    local answer = Answer(link)
    if not answer then
        return nil
    end
    local parts = { ARROW }
    local gain = GainText(answer)
    if gain then
        parts[#parts + 1] = gain
    end
    if withScale and UsableName(answer.scale) then
        parts[#parts + 1] = answer.scale
    end
    return GREEN .. table.concat(parts, " ") .. "|r"
end

-- What the marker looks like on an upgrade (the setup guide's picture of the option): nil while it would not show.
local function SampleMarker()
    if not (PawnReady() and ns.db and ns.db.showUpgrades) then
        return nil
    end
    return GREEN .. ARROW .. " " .. GainText({ pct = 0.12 }) .. "|r"
end

local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "PLAYER_EQUIPMENT_CHANGED") -- skipped quietly by a client without the event
events:SetScript("OnEvent", function()
    wipe(answers)
end)

-- ===== shared with the other files =====
ns.PawnReady, ns.UpgradeMarker, ns.UpgradeGain, ns.UpgradeAnswered = PawnReady, UpgradeMarker, UpgradeGain,
    UpgradeAnswered
ns.MaybeUpgrade, ns.UpgradeSample = MaybeUpgrade, SampleMarker
