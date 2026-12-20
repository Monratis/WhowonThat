-- Who Won That: the button at the minimap. Left-click opens the loot book, right-click the settings; it can be
-- dragged around the minimap's edge and turned off in the settings.
local _, ns = ...

local ICON = "Interface\\AddOns\\WhoWonThat\\icon.tga"
local EDGE_PAD = 10 -- how far outside the minimap's edge the button sits

local button

local function Atan2(y, x)
    if math.atan2 then
        return math.atan2(y, x) -- Lua 5.1 clients
    end
    return math.atan(y, x)
end

-- Around a round minimap, or along the edge of a square one (UI addons often make it square).
local function Place(b)
    local angle = math.rad(tonumber(ns.db.minimapAngle) or ns.DEFAULTS.minimapAngle)
    local x, y = math.cos(angle), math.sin(angle)
    local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
    if shape == "SQUARE" then
        x, y = math.max(-1, math.min(1, x * 1.42)), math.max(-1, math.min(1, y * 1.42))
    end
    local radius = (Minimap:GetWidth() or 140) / 2 + EDGE_PAD
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", x * radius, y * radius)
end

local function FollowCursor(self)
    local mx, my = Minimap:GetCenter()
    local px, py = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    if not (mx and px and scale and scale > 0) then
        return
    end
    ns.db.minimapAngle = math.floor(math.deg(Atan2(py / scale - my, px / scale - mx)) + 0.5)
    Place(self)
end

local function ShowTooltip(self)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Monra - Who Won That", 1, 0.82, 0)
    GameTooltip:AddLine(ns.L("minimap_left"), 1, 1, 1)
    GameTooltip:AddLine(ns.L("minimap_right"), 1, 1, 1)
    GameTooltip:AddLine(ns.L("minimap_drag"), 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

-- The classic minimap button look: round dark backing, the addon icon, the tracking ring over it.
local function Create()
    local b = CreateFrame("Button", "WhoWonThatMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local back = b:CreateTexture(nil, "BACKGROUND")
    back:SetSize(20, 20)
    back:SetPoint("TOPLEFT", 7, -5)
    back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("TOPLEFT", 7, -6)
    icon:SetTexture(ICON)
    local ring = b:CreateTexture(nil, "OVERLAY")
    ring:SetSize(53, 53)
    ring:SetPoint("TOPLEFT")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    b:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            ns.HandleSlash("options")
        else
            ns.SummaryCall(ns.LootBook.Toggle)
        end
    end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", FollowCursor)
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    b:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    b:SetScript("OnEnter", ShowTooltip)
    b:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    return b
end

-- Shows or hides the button as the setting says (made on first need; nothing without a minimap).
local function Apply()
    if not (ns.db and Minimap) then
        return
    end
    if not ns.db.minimapButton then
        if button then
            button:Hide()
        end
        return
    end
    button = button or Create()
    Place(button)
    button:Show()
end

-- ===== shared with the other files =====
ns.MinimapButton = { Apply = Apply }
