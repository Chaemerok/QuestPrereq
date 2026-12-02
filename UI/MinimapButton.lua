local ADDON_NAME, ns = ...
local L = ns.L

--[[
Botón propio en el borde del minimapa (sin LibDBIcon: cero dependencias y sin dudas de licencia).
  - Clic izquierdo: abre/cierra la ventana.
  - Arrastrar: lo mueve alrededor del minimapa; el ángulo se guarda en ns.db.minimap.angle.
  - /qp minimap: mostrar/ocultar (ns.db.minimap.hide).

API verificada en warcraft.wiki.gg: GetCursorPosition (÷ UIParent:GetEffectiveScale()),
GameTooltip:SetOwner/AddLine/Show, Frame:RegisterForDrag, OnDragStart(self, button), OnUpdate(self, elapsed),
TextureBase:SetTexture(ruta|fileID), Frame:SetFrameLevel.
TODO(verificar-api): sin página en la wiki → global `Minimap`, Region:GetCenter, GetEffectiveScale
(aparece en ejemplos) y las rutas de textura del borde/fondo. Comprobar en el juego.
]]

local MinimapButton = {}
ns.MinimapButton = MinimapButton

-- Icono propio, recortado en círculo (Media/icon-round.tga, de art/icon-source.png con scripts/convert-icon.py).
MinimapButton.ICON = "Interface/AddOns/" .. ADDON_NAME .. "/Media/icon-round"
local BORDER = "Interface/Minimap/MiniMap-TrackingBorder"
local BACKGROUND = "Interface/Minimap/UI-Minimap-Background"
local HIGHLIGHT = "Interface/Minimap/UI-Minimap-ZoomButton-Highlight"
local DEFAULT_ANGLE = 225
local EDGE_OFFSET = 5 -- distancia extra fuera del borde del minimapa

local atan2 = math.atan2 or math.atan -- Lua 5.1 (WoW) / 5.3+ (tests)

---------------------------------------------------------------------------
-- Geometría (pura, testeada)
---------------------------------------------------------------------------
--- Desplazamiento (x, y) desde el centro para un ángulo en grados (0 = derecha, 90 = arriba).
function MinimapButton.PositionFor(angleDeg, radius)
    local r = math.rad(angleDeg)
    return math.cos(r) * radius, math.sin(r) * radius
end

--- Ángulo en grados [0, 360) del punto (px, py) visto desde el centro (cx, cy).
function MinimapButton.AngleFor(cx, cy, px, py)
    return math.deg(atan2(py - cy, px - cx)) % 360
end

---------------------------------------------------------------------------
-- Botón
---------------------------------------------------------------------------
local button

local function settings()
    return ns.db.minimap
end

local function radius()
    return Minimap:GetWidth() / 2 + EDGE_OFFSET
end

local function updatePosition()
    local x, y = MinimapButton.PositionFor(settings().angle or DEFAULT_ANGLE, radius())
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function onDragUpdate()
    local mx, my = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    local px, py = GetCursorPosition()
    settings().angle = MinimapButton.AngleFor(mx, my, px / scale, py / scale)
    updatePosition()
end

local function onEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("QuestPrereq")
    GameTooltip:AddLine(L["MINIMAP_TOOLTIP"], 1, 1, 1, true)
    GameTooltip:Show()
end

local function onLeave()
    GameTooltip:Hide()
end

local function create()
    button = CreateFrame("Button", "QuestPrereqMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture(HIGHLIGHT)

    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20)
    bg:SetPoint("CENTER")
    bg:SetTexture(BACKGROUND)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER")
    icon:SetTexture(MinimapButton.ICON)
    button.icon = icon

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture(BORDER)

    button:SetScript("OnClick", function()
        if ns.MainFrame then ns.MainFrame:Toggle() end
    end)
    button:SetScript("OnDragStart", function(self)
        if InCombatLockdown() then return end
        self:SetScript("OnUpdate", onDragUpdate)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    button:SetScript("OnEnter", onEnter)
    button:SetScript("OnLeave", onLeave)

    updatePosition()
end

--- Aplica la configuración (mostrar/ocultar). Se llama en PLAYER_LOGIN y desde /qp minimap.
function MinimapButton.Refresh()
    if not Minimap then return ns:Debug("Minimap no disponible: sin botón") end
    if settings().hide then
        if button then button:Hide() end
        return
    end
    if not button then create() end
    button:Show()
end

function MinimapButton.Toggle()
    settings().hide = not settings().hide
    MinimapButton.Refresh()
    ns:Print(settings().hide and L["MINIMAP_OFF"] or L["MINIMAP_ON"])
end

--- Solo para tests.
function MinimapButton._GetButton()
    return button
end
