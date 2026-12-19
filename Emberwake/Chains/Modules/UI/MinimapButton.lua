local ADDON, EW = ...
local ns = EW.Chains
if not ns or ns.waiting then return end -- (the Completao addon runs: see Chains\Switch.lua)
local L = ns.L

local ICON = "Interface\\Icons\\INV_Misc_Book_08" -- the game's quest book
local button

local function updatePosition()
    local angle = math.rad(ns.char.minimap.angle)
    local radius = Minimap:GetWidth() / 2 + 5
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function onDragUpdate()
    local mx, my = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    ns.char.minimap.angle = math.deg((math.atan2 or math.atan)(cy / scale - my, cx / scale - mx))
    updatePosition()
end

local function create()
    button = CreateFrame("Button", "EmberwakeChainsMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:SetHighlightTexture(136477) -- Interface\Minimap\UI-Minimap-ZoomButton-Highlight

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetSize(20, 20)
    background:SetPoint("TOPLEFT", 6, -5)
    background:SetTexture(136467) -- Interface\Minimap\UI-Minimap-Background

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(21, 21)
    icon:SetPoint("TOPLEFT", 5, -4)
    icon:SetTexture(ICON)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(50, 50)
    border:SetPoint("TOPLEFT")
    border:SetTexture(136430) -- Interface\Minimap\MiniMap-TrackingBorder

    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnClick", function(_, mouseButton)
        -- Emberwake's main button: left-click opens the Emberwake settings,
        -- right-click the quest chains (also: the book in the quest list, or a key).
        if IsShiftKeyDown and IsShiftKeyDown() then
            ns.Focus_ToggleHelpers()
        elseif mouseButton == "RightButton" then
            ns.UI_Toggle()
        else
            ns.Prefs_Toggle()
        end
    end)
    button:SetScript("OnDragStart", function(self)
        self:LockHighlight()
        self:SetScript("OnUpdate", onDragUpdate)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self:UnlockHighlight()
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Emberwake")
        GameTooltip:AddLine("Left-click: Emberwake settings", 1, 1, 1)
        GameTooltip:AddLine("Right-click: quest chains", 1, 1, 1)
        GameTooltip:AddLine(ns.HelpersOff() and L["Shift-click: turn quest helpers on"] or L["Shift-click: turn quest helpers off"], 1, 1, 1)
        GameTooltip:AddLine(L["Drag: move"], 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", GameTooltip_Hide)
end

function ns.Minimap_Init()
    if not Minimap then return end
    ns.char.minimap = ns.char.minimap or { angle = 225, hide = false }
    if not button then create() end
    updatePosition()
    button:SetShown(not ns.char.minimap.hide)
end

function ns.Minimap_SetShown(show)
    if not button then return end
    ns.char.minimap.hide = not show
    button:SetShown(show)
end

function ns.Minimap_IsShown()
    return not (ns.char.minimap and ns.char.minimap.hide)
end

function ns.Minimap_Toggle()
    if not button then return end
    ns.Minimap_SetShown(ns.char.minimap.hide)
    ns.Print(ns.char.minimap.hide and L["Minimap button hidden."] or L["Minimap button shown."])
end
