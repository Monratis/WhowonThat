-- Who Won That: matches the roll window to the UI the player uses (EllesmereUI, ElvUI, TukUI or Blizzard's own look).
-- Every UI addon is optional and every call into one is protected: when an addon is missing, changed its API or
-- raises an error, the window keeps the Blizzard look instead of breaking.
local _, ns = ...

local PlainString, PlainNumber = ns.PlainString, ns.PlainNumber
local AddEdges, GOLD_B, GOLD_G, GOLD_R = ns.AddEdges, ns.GOLD_B, ns.GOLD_G, ns.GOLD_R

local FLAT_BG = { 0.05, 0.05, 0.06, 0.92 }
local FLAT_EDGE = { 0, 0, 0, 1 }
local DEFAULT_FONT = "Fonts\\FRIZQT__.TTF"
local ALPHABETS = { "roman", "russian", "korean", "simplifiedchinese", "traditionalchinese" }
local FALLBACK_GLYPHS = {
    russian = "Fonts\\FRIZQT___CYR.TTF",
    korean = "Fonts\\2002.TTF",
    simplifiedchinese = "Fonts\\ARKai_T.ttf",
    traditionalchinese = "Fonts\\bLEI00D.TTF",
}
local CLIENT_CJK = ({
    koKR = "korean", zhCN = "simplifiedchinese", zhTW = "traditionalchinese",
})[GetLocale and GetLocale() or ""]
local families = {}
local familySet = setmetatable({}, { __mode = "k" })
local loadedPaths = {}
local familySeq = 0
local fontProbe

-- EllesmereUI hands its skinning toolkit to a callback at login (only while the player has skinning enabled for us).
local euiSkin
local restyleHooks = {}
local activeRestyleTag
local restyling = false
-- Accents that follow a companion addon's theme: the setting's value and the addon's public API. While one is being
-- read its flag is up, so an addon that follows ours back (A asks B, B asks A) gets the default instead of a loop.
local FOLLOWED = { qtp = "QuestTrackerProAPI", mbs = "MonraBagSystemAPI" }
local resolving = {}
-- The followed accent as last read: { choice, r, g, b, at }. The roll prompts and the roll window ask for the accent
-- every frame, and each companion GetTheme builds new tables (Quest Tracker Pro's whole theme), so the answer is
-- kept until the companion reports a change (or any restyle), and at most FOLLOW_KEEP seconds as a safety net.
local FOLLOW_KEEP = 1
local followed = {}

local function ForgetFollowed()
    followed.choice = nil
end

local function RunRestyleHooks()
    if restyling then
        return
    end
    ForgetFollowed()
    restyling = true
    for _, h in ipairs(restyleHooks) do
        local ok, err = pcall(h.fn)
        if not ok and geterrorhandler then
            geterrorhandler()(err)
        end
    end
    restyling = false
end

if type(EllesmereUI) == "table" and type(EllesmereUI.RegisterSkin) == "function" then
    pcall(EllesmereUI.RegisterSkin, "WhoWonThat", function(S)
        euiSkin = S
        if type(S.OnLooksChanged) == "function" then
            pcall(S.OnLooksChanged, RunRestyleHooks) -- live accent / theme changes in EllesmereUI's options
        end
        RunRestyleHooks()
    end)
end

local function ElvEngine()
    local registry = _G.ElvUI
    local E = type(registry) == "table" and registry[1]
    return type(E) == "table" and E or nil
end

local function TukEngine()
    local registry = _G.Tukui
    local T = type(registry) == "table" and registry[1]
    if type(T) ~= "table" then
        return nil
    end
    return T, type(registry[2]) == "table" and registry[2] or nil
end

-- The player's theme for this addon: nil is its own look, "monra" the one Monra Addons has, else one of the shared
-- themes (MonraLibraries). Returns its colours.
local function Palette()
    local choice = ns.db and ns.db.theme
    if not (MonraTheme and choice and (choice == "monra_follow" or MonraTheme.THEMES[choice])) then return nil end
    return MonraTheme.Colors(choice ~= "monra_follow" and choice or nil)
end

-- our flat panels, painted again when the theme changes
local panels = setmetatable({}, { __mode = "k" })
local function Colour(frame)
    local look, parts = Palette(), panels[frame]
    local bg = look and look.bg or FLAT_BG
    local edge = look and look.border or FLAT_EDGE
    parts[1]:SetColorTexture(bg[1], bg[2], bg[3], FLAT_BG[4])
    for _, t in ipairs(parts[2]) do t:SetColorTexture(edge[1], edge[2], edge[3], 1) end
    ns.Looks.Frame(frame, parts[1], parts[2])
end
if MonraTheme then
    MonraTheme.OnChanged(function()
        for frame in pairs(panels) do Colour(frame) end
        RunRestyleHooks()
    end)
end

-- "flat" (the player's choice), "monra" (a shared theme), "eui", "elvui", "tukui" or "blizzard"
local function Kind()
    if ns.db and ns.db.theme == "flat" then return "flat" end
    if Palette() then return "monra" end
    if euiSkin and (type(euiSkin.IsEnabled) ~= "function" or euiSkin.IsEnabled()) then
        return "eui"
    end
    if ElvEngine() then
        return "elvui"
    end
    if TukEngine() then
        return "tukui"
    end
    return "blizzard"
end

-- r, g, b of a color stored as { r = , g = , b = } or { 1, 2, 3 }
local function ColorOf(c)
    if type(c) ~= "table" then
        return nil
    end
    local r, g, b = c.r or c[1], c.g or c[2], c.b or c[3]
    if type(r) == "number" and type(g) == "number" and type(b) == "number" then
        return r, g, b
    end
    return nil
end

-- The UI's own highlight color (EllesmereUI's accent, ElvUI's value color), or nil under the other looks.
local function UIAccent()
    local kind = Kind()
    if kind == "eui" and type(euiSkin.GetAccentColor) == "function" then
        local ok, r, g, b = pcall(euiSkin.GetAccentColor)
        if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then
            return r, g, b
        end
    elseif kind == "elvui" then
        local E = ElvEngine()
        local r, g, b = ColorOf(type(E.media) == "table" and E.media.rgbvaluecolor)
        if r then
            return r, g, b
        end
    end
    return nil
end

-- The accent of a companion addon (Quest Tracker Pro, Monra Bag System), or nil when it is missing, broken or is
-- asking us for ours right now.
local function FollowedAccent(choice)
    if resolving[choice] then
        return nil
    end
    local now = GetTime and GetTime() or 0
    if followed.choice == choice and now - followed.at < FOLLOW_KEEP then
        return followed.r, followed.g, followed.b
    end
    local api = _G[FOLLOWED[choice]]
    if type(api) ~= "table" or type(api.GetTheme) ~= "function" then
        return nil
    end
    resolving[choice] = true
    local ok, theme = pcall(api.GetTheme)
    resolving[choice] = false
    local a = ok and type(theme) == "table" and theme.accent
    if type(a) == "table" and type(a[1]) == "number" and type(a[2]) == "number" and type(a[3]) == "number" then
        followed.choice, followed.r, followed.g, followed.b, followed.at = choice, a[1], a[2], a[3], now
        return a[1], a[2], a[3]
    end
    return nil
end

-- The highlight color of the addon's windows, as the player chose it (the "accent" setting): a preset, their own
-- color, or the UI's accent; the addon's gold whenever the choice cannot be met (no such UI, a broken color).
local function Accent()
    local choice = ns.db and ns.db.accent
    local look = choice == "gold" and Palette()
    if look then return look.accent[1], look.accent[2], look.accent[3] end
    if choice == "ui" then
        local r, g, b = UIAccent()
        if r then
            return r, g, b
        end
    elseif FOLLOWED[choice] then
        local r, g, b = FollowedAccent(choice)
        if r then
            return r, g, b
        end
    elseif choice == "custom" then
        local r, g, b = ns.ParseHex(ns.db.accentCustom)
        if r then
            return r, g, b
        end
    else
        for _, a in ipairs(ns.ACCENTS) do
            if a.id == choice and a.rgb then
                return a.rgb[1], a.rgb[2], a.rgb[3]
            end
        end
    end
    return GOLD_R, GOLD_G, GOLD_B
end

-- The outline ElvUI puts on its fonts ("OUTLINE", "MONOCHROMEOUTLINE"...); "NONE" and the shadow styles have none.
local function ElvFontFlags(E)
    local general = type(E.db) == "table" and type(E.db.general) == "table" and E.db.general
    local style = general and general.fontStyle
    if type(style) == "string" and (style:find("OUTLINE") or style == "MONOCHROME") then
        return style
    end
    return ""
end

-- Font path and outline flags of the UI.
local function FontInfo()
    local kind = Kind()
    if kind == "eui" and type(euiSkin.GetFont) == "function" then
        local ok, path, flags = pcall(euiSkin.GetFont)
        if ok and type(path) == "string" and path ~= "" then
            return path, type(flags) == "string" and flags or ""
        end
    elseif kind == "elvui" then
        local E = ElvEngine()
        local path = type(E.media) == "table" and E.media.normFont
        if type(path) == "string" and path ~= "" then
            return path, ElvFontFlags(E)
        end
    elseif kind == "tukui" then
        local _, C = TukEngine()
        local path = C and type(C.Medias) == "table" and C.Medias.Font
        if type(path) == "string" and path ~= "" then
            return path, ""
        end
    end
    return (type(STANDARD_TEXT_FONT) == "string" and STANDARD_TEXT_FONT) or DEFAULT_FONT, ""
end

local function FallbackFont()
    return (type(STANDARD_TEXT_FONT) == "string" and STANDARD_TEXT_FONT) or DEFAULT_FONT
end

local function FontPathLoads(path)
    if type(path) ~= "string" or path == "" then
        return false
    end
    if loadedPaths[path] then
        return true
    end
    if not CreateFrame then
        loadedPaths[path] = true
        return true
    end
    if not fontProbe then
        local holder = CreateFrame("Frame")
        if holder and holder.Hide then
            holder:Hide()
        end
        fontProbe = holder and holder:CreateFontString()
    end
    if not (fontProbe and fontProbe.SetFont) then
        loadedPaths[path] = true
        return true
    end
    local ok, loaded = pcall(fontProbe.SetFont, fontProbe, path, 12, "")
    local valid = ok and loaded ~= false and fontProbe:GetFont() ~= nil
    if valid then
        loadedPaths[path] = true
    end
    return valid
end

-- True when `path` itself draws Cyrillic, so Russian names stay in the UI font instead of switching faces.
local function PathDrawsCyrillic(path)
    if GetLocale and GetLocale() == "ruRU" then
        return true
    end
    if type(path) == "string" and path:lower():find("frizqt___cyr", 1, true) then
        return true
    end
    if type(EllesmereUI) == "table" and type(EllesmereUI._FontPathCyrillic) == "function" then
        local ok, yes = pcall(EllesmereUI._FontPathCyrillic, path)
        if ok and yes then
            return true
        end
    end
    return false
end

local function SetShadow(obj, hasOutline)
    if obj and obj.SetShadowOffset then
        pcall(obj.SetShadowOffset, obj, 1, -1)
    end
    if obj and obj.SetShadowColor then
        pcall(obj.SetShadowColor, obj, 0, 0, 0, hasOutline and 0 or 0.8) -- an outline needs no shadow under it
    end
end

-- A font family lets one FontString render Latin in the UI font while Cyrillic, Korean and Chinese fall back
-- to the client's glyph faces instead of tofu boxes. Plain fs:SetFont pins a single file for good.
local function GetFontFamily(path, size, flags)
    local create = type(CreateFontFamily) == "function" and CreateFontFamily or nil
    if not create then
        return nil
    end
    if not FontPathLoads(path) then
        path = FallbackFont()
    end
    size = math.max(1, math.floor((size or 12) * 4 + 0.5) / 4)
    flags = type(flags) == "string" and flags or ""
    local byPath = families[path]
    if not byPath then
        byPath = {}
        families[path] = byPath
    end
    local bySize = byPath[size]
    if not bySize then
        bySize = {}
        byPath[size] = bySize
    end
    local cached = bySize[flags]
    if cached ~= nil then
        return cached or nil
    end
    local cyrillic = PathDrawsCyrillic(path)
    local members = {}
    for i, alphabet in ipairs(ALPHABETS) do
        local file = path
        if alphabet == "russian" then
            if not cyrillic then
                file = FALLBACK_GLYPHS.russian
            end
        elseif alphabet ~= "roman" and alphabet ~= CLIENT_CJK then
            file = FALLBACK_GLYPHS[alphabet]
        end
        members[i] = { alphabet = alphabet, file = file, height = size, flags = flags }
    end
    familySeq = familySeq + 1
    local ok, fam = pcall(create, "WhoWonThatFontFamily" .. familySeq, members)
    if not (ok and fam) then
        bySize[flags] = false
        return nil
    end
    local hasOutline = flags:find("OUTLINE") ~= nil
    SetShadow(fam, hasOutline)
    if fam.GetFontObjectForAlphabet then
        for _, alphabet in ipairs(ALPHABETS) do
            local okM, member = pcall(fam.GetFontObjectForAlphabet, fam, alphabet)
            if okM and member then
                SetShadow(member, hasOutline)
            end
        end
    end
    familySet[fam] = true
    bySize[flags] = fam
    return fam
end

local function ApplyFont(fs, path, size, flags)
    flags = type(flags) == "string" and flags or ""
    local fam = fs and fs.SetFontObject and GetFontFamily(path, size, flags)
    if fam then
        local cur = fs.GetFontObject and fs:GetFontObject()
        if cur == fam then
            return
        end
        if cur and familySet[cur] then
            if pcall(fs.SetFontObject, fs, fam) then
                return
            end
        else
            local justifyH = fs.GetJustifyH and fs:GetJustifyH()
            local justifyV = fs.GetJustifyV and fs:GetJustifyV()
            local r, g, b, a
            if fs.GetTextColor then
                r, g, b, a = fs:GetTextColor()
            end
            if pcall(fs.SetFontObject, fs, fam) then
                if type(justifyH) == "string" and fs.SetJustifyH then
                    pcall(fs.SetJustifyH, fs, justifyH)
                end
                if type(justifyV) == "string" and fs.SetJustifyV then
                    pcall(fs.SetJustifyV, fs, justifyV)
                end
                if type(r) == "number" and fs.SetTextColor then
                    pcall(fs.SetTextColor, fs, r, g, b, a)
                end
                return
            end
        end
    end
    if not pcall(fs.SetFont, fs, path, size, flags) or not fs:GetFont() then
        -- the game's own font fits the client's language (Cyrillic, Korean, Chinese); FRIZQT only as the last resort
        pcall(fs.SetFont, fs, FallbackFont(), size, flags:find("OUTLINE") and "OUTLINE" or "")
    end
    SetShadow(fs, flags:find("OUTLINE") ~= nil)
end

-- Sets a font string in the UI's font. `outline` adds an outline (big numbers stay readable on any background).
local function SetFont(fs, size, outline)
    local path, flags = FontInfo()
    if outline and not flags:find("OUTLINE") then
        flags = (flags == "" and "OUTLINE") or (flags .. ", OUTLINE")
    end
    ApplyFont(fs, path, size, flags)
end

-- Under a flat UI a font string made from one of the game's font objects takes the UI's font at its own size;
-- under Blizzard's look the game's font objects are already right (they also pick the font for the client's
-- language), only the small ones are raised to MIN_TEXT_SIZE. The game's "small" fonts (10) are hard to read on
-- the addon's dark panels and over the loot book pictures.
local MIN_TEXT_SIZE = 11

local function MatchFont(fs)
    if not fs then
        return fs
    end
    local path, size, flags = fs:GetFont()
    size = PlainNumber(size) and size > 0
        and math.floor(size + 0.5) or 12
    if Kind() ~= "blizzard" then
        SetFont(fs, math.max(size, MIN_TEXT_SIZE))
    elseif size < MIN_TEXT_SIZE and PlainString(path) then
        ApplyFont(fs, path, MIN_TEXT_SIZE, type(flags) == "string" and flags or "")
    end
    return fs
end

local function FlatPanel(frame)
    local bg = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetAllPoints()
    panels[frame] = { bg, AddEdges(frame, "BORDER", FLAT_EDGE[1], FLAT_EDGE[2], FLAT_EDGE[3], FLAT_EDGE[4]) }
    Colour(frame)
end

-- Blizzard look: the slim tooltip border on a dark background (smaller and calmer than the dialog border).
local function BlizzardPanel(frame)
    if frame.SetBackdrop and pcall(frame.SetBackdrop, frame, {
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    }) then
        pcall(frame.SetBackdropColor, frame, 0.04, 0.04, 0.05, 0.94)
        pcall(frame.SetBackdropBorderColor, frame, 0.62, 0.56, 0.44, 1)
        return true
    end
    FlatPanel(frame)
    return false
end

-- EllesmereUI's skin fades every texture of a frame it is given, again on each loot open and on mail and calendar
-- updates: it gets a frame of its own, at ours' level and filling it, so what we draw on ours stays.
local function EuiPanel(frame)
    local back = frame.skinBack
    if not back then
        back = CreateFrame("Frame", nil, frame)
        back:SetAllPoints(frame)
        back:SetFrameLevel(frame:GetFrameLevel() or 1) -- ours: nothing of the frames below shows through
    end
    if not pcall(euiSkin.Panel, back) then
        back:Hide()
        return false
    end
    frame.skinBack = back
    if frame.SetBackdrop then
        pcall(frame.SetBackdrop, frame, nil) -- built before the skin loaded: its first look goes
    end
    return true
end

-- Gives a frame the window look of the UI. Returns the kind that was applied. Call once per frame.
local function Panel(frame)
    local kind = Kind()
    if kind == "eui" and type(euiSkin.Panel) == "function" and EuiPanel(frame) then
        return kind
    elseif kind == "monra" or kind == "flat" then
        FlatPanel(frame)
        return kind
    elseif kind == "elvui" or kind == "tukui" then
        if frame.SetTemplate and pcall(frame.SetTemplate, frame, "Transparent") then
            return kind
        end
        if frame.CreateBackdrop and pcall(frame.CreateBackdrop, frame, "Transparent") then
            return kind
        end
        FlatPanel(frame)
        return kind
    end
    BlizzardPanel(frame)
    return "blizzard"
end

-- The close (X) button: our own plain cross, never the game's default button. Under EllesmereUI, ElvUI and TukUI it
-- is the game's template, which their skins turn into their own.
-- With a controller a pop-up or a HUD card does not take the pad by itself: the player hands it over (the "Use
-- Monra panels and pop-ups" key binding of Monra - Libraries, or /mlib pad), and B hands it back.
function ns.PadBeside(frame, onCancel)
    local pad = _G.MonraGamepad
    if not (pad and pad.AttachNav) or frame.gamepadNav then return end
    frame.gamepadNav = pad.AttachNav(frame, {
        auto = true,
        beside = true,
        withRoot = true,
        onCancel = onCancel,
        promptBar = pad.CreatePromptBar and pad.CreatePromptBar(frame, {
            { key = "A", label = "Select" }, { key = "B", label = "Back" },
        }, { height = 20, below = true }),
    })
end

-- a button that is only a grey cross, white under the mouse
local function PlainCross(parent, color)
    local b = CreateFrame("Button", nil, parent)
    local x = b:CreateFontString(nil, "OVERLAY")
    SetFont(x, 18, true)
    x:SetPoint("CENTER")
    x:SetText("\195\151") -- the multiplication sign
    local r, g, bl = 0.8, 0.8, 0.8
    if color then r, g, bl = color[1], color[2], color[3] end
    x:SetTextColor(r, g, bl)
    b:SetScript("OnEnter", function() x:SetTextColor(1, 1, 1) end)
    b:SetScript("OnLeave", function() x:SetTextColor(r, g, bl) end)
    return b
end

local function CloseButton(parent)
    local kind = Kind()
    local ok, b = false, nil
    local skin = ns.Looks.Skin()
    if (kind == "eui" or kind == "elvui" or kind == "tukui") and not ns.Brush.On() then
        ok, b = pcall(CreateFrame, "Button", nil, parent, "UIPanelCloseButton")
    end
    if not ok or not b then
        b = PlainCross(parent, skin and skin.accent)
    end
    b:SetSize(20, 20)
    if kind == "eui" and type(euiSkin.CloseButton) == "function" then
        pcall(euiSkin.CloseButton, b)
    elseif kind == "elvui" then
        local E = ElvEngine()
        local skins = E.GetModule and select(2, pcall(E.GetModule, E, "Skins"))
        if type(skins) == "table" and type(skins.HandleCloseButton) == "function" then
            pcall(skins.HandleCloseButton, skins, b)
        end
    elseif kind == "tukui" and b.SkinCloseButton then
        pcall(b.SkinCloseButton, b)
    end
    return b
end

-- Lets ElvUI or TukUI skin a plain button as their own. Returns true when they did; the caller then leaves out
-- its own background and edges.
local function SkinButton(b)
    local kind = Kind()
    if kind == "elvui" then
        local E = ElvEngine()
        local ok, skins = false, nil
        if E.GetModule then
            ok, skins = pcall(E.GetModule, E, "Skins")
        end
        if ok and type(skins) == "table" and type(skins.HandleButton) == "function" then
            return (pcall(skins.HandleButton, skins, b))
        end
    elseif kind == "tukui" and b.SkinButton then
        return (pcall(b.SkinButton, b))
    end
    return false
end

-- True for the flat looks (EllesmereUI, ElvUI, TukUI): item frames and edges are drawn as 1 pixel lines there.
local function IsFlat()
    return Kind() ~= "blizzard"
end

-- fn runs when the UI's looks change (EllesmereUI's live accent changes, or its skin arriving after our frames).
local function OnRestyle(fn)
    restyleHooks[#restyleHooks + 1] = { fn = fn, tag = activeRestyleTag }
end

local function ClearRestyle(tag)
    for i = #restyleHooks, 1, -1 do
        if restyleHooks[i].tag == tag then
            table.remove(restyleHooks, i)
        end
    end
end

local function WithRestyleTag(tag, fn)
    local prev = activeRestyleTag
    activeRestyleTag = tag
    local ok, a, b = pcall(fn)
    activeRestyleTag = prev
    if not ok then
        error(a, 0)
    end
    return a, b
end

-- ===== shared with the other files =====
ns.Theme = {
    Kind = Kind, Accent = Accent, UIAccent = UIAccent, FontInfo = FontInfo, SetFont = SetFont, MatchFont = MatchFont, Panel = Panel, CloseButton = CloseButton,
    SkinButton = SkinButton, IsFlat = IsFlat, OnRestyle = OnRestyle, Restyle = RunRestyleHooks,
    ClearRestyle = ClearRestyle, WithRestyleTag = WithRestyleTag, ForgetFollowed = ForgetFollowed,
}
