local _, ns = ...
local L = ns.L

--[[
Panel de seguimiento en pantalla (parecido al de objetivos del juego): las misiones seguidas, cada una con
su progreso (pasos hechos / total), lo que la bloquea, el paso siguiente con quién lo da y dónde, y, si ese
paso está en el registro, sus objetivos y a quién se entrega.

  - Clic en el título de una misión o en su paso siguiente → lo abre en la ventana, en la Ficha; clic derecho en
    el título → dejar de seguir.
  - Clic en una línea de "quién da / a quién se entrega" → waypoint (ns:GoTo).
  - Se arrastra por la cabecera (posición en QuestPrereqDB.tracker), "−" lo pliega y "x" lo oculta (/qp tracker).
  - Escala y opacidad del fondo: Opciones → AddOns → QuestPrereq (QuestPrereqDB.tracker.scale/alpha, ApplyLook).

Los datos salen de Logic/Tracking.lua (Tracking.View) y las líneas de Output.TrackerLines (puros, testeados);
aquí solo se pinta. Se rehace al cambiar el registro de misiones (UNIT_QUEST_LOG_CHANGED "player", agrupado
cada 0,5 s), al subir de nivel y tras entregar/aceptar misiones (Core.lua). Nunca en combate: se marca como
pendiente y se rehace con PLAYER_REGEN_ENABLED. Ningún frame es protegido.

Eventos verificados en warcraft.wiki.gg (mainline): UNIT_QUEST_LOG_CHANGED(unitTarget), PLAYER_LEVEL_UP(level, ...),
PLAYER_REGEN_ENABLED.
]]

local Tracker = {}
ns.Tracker = Tracker

local unpack = unpack or table.unpack -- luacheck: ignore 143 (WoW es 5.1; los tests, 5.3+)

local WIDTH, HEADER_H, PAD, INDENT, MIN_LINE_H, BLOCK_GAP = 270, 24, 8, 12, 14, 13
local REFRESH_DELAY = 0.5

-- Tema oscuro moderno (UI/Theme.lua): fondo liso con borde de 1 px, cabecera algo más clara con una raya debajo
local BACKDROP = ns.Theme.FLAT
local UI = ns.Theme.ui

local frame, header, title, collapseBtn, body
local linePool = {}
local separatorPool = {}    -- rayas finas entre misiones
local lastLines = {}        -- líneas pintadas (también las leen los tests)
local dirty, pending = false, false

local function settings()
    return ns.db.tracker
end

---------------------------------------------------------------------------
-- Datos
---------------------------------------------------------------------------
--- Líneas de todas las misiones seguidas: { line, ... } con line.block = índice de la misión.
function Tracker:BuildLines()
    local out = {}
    local provider = ns.Provider.GetActive()
    for i, entry in ipairs(ns:GetTracked()) do
        local result = ns:Evaluate(entry.questId)
        if result then
            local view = ns.Tracking.View(entry, result, ns:BuildPlan(result), provider, ns.PlayerState)
            for _, line in ipairs(ns.Output.TrackerLines(view)) do
                line.block = i
                out[#out + 1] = line
            end
        end
    end
    return out
end

function Tracker:GetLines()
    return lastLines
end

---------------------------------------------------------------------------
-- Pintado
---------------------------------------------------------------------------
local function onLineClick(self, button)
    local line = self.data
    if not line then return end
    if InCombatLockdown() then return ns:Print(L["IN_COMBAT"]) end
    if line.kind == "title" then
        if button == "RightButton" then
            ns:Untrack(line.questId)
        elseif ns.MainFrame then
            ns.MainFrame:OpenQuest(line.questId, false, "info")
        end
    elseif line.starter then
        ns:GoTo({ line.starter })
    elseif line.questId and ns.MainFrame then
        ns.MainFrame:OpenQuest(line.questId, false, "info")
    end
end

local function onLineEnter(self)
    local line = self.data
    if not line then return end
    local hint
    if line.kind == "title" then
        hint = L["TRACKER_TITLE_HINT"]
    elseif line.starter and line.starter.kind ~= "item" then
        hint = L["WAY_CLICK"]
    end
    if not hint then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(hint)
    GameTooltip:Show()
end

local function getLine(i)
    local b = linePool[i]
    if b then return b end
    b = CreateFrame("Button", nil, body)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("TOPLEFT", 0, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(true)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", -4, 0)
    hl:SetPoint("BOTTOMRIGHT", 4, 0)
    hl:SetColorTexture(unpack(UI.hover))
    b:SetScript("OnClick", onLineClick)
    b:SetScript("OnEnter", onLineEnter)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    linePool[i] = b
    return b
end

local function separator(i)
    local t = separatorPool[i]
    if not t then
        t = body:CreateTexture(nil, "ARTWORK")
        t:SetHeight(1)
        t:SetColorTexture(unpack(UI.border))
        separatorPool[i] = t
    end
    return t
end

local function render(lines)
    title:SetText(L["TRACKER_TITLE"]:format(#ns:GetTracked()))
    collapseBtn:SetText(settings().collapsed and "+" or "-")
    for _, b in ipairs(linePool) do b:Hide() end
    for _, t in ipairs(separatorPool) do t:Hide() end
    if settings().collapsed or not lines[1] then
        body:Hide()
        frame:SetHeight(HEADER_H + 4)
        return
    end
    body:Show()
    local y, prevBlock, seps = 2, nil, 0
    for i, line in ipairs(lines) do
        if prevBlock and line.block ~= prevBlock then
            -- raya fina entre una misión y la siguiente
            seps = seps + 1
            local t = separator(seps)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -(y + math.floor(BLOCK_GAP / 2)))
            t:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -(y + math.floor(BLOCK_GAP / 2)))
            t:Show()
            y = y + BLOCK_GAP
        end
        prevBlock = line.block
        local b = getLine(i)
        b.data = line
        local indent = line.depth * INDENT
        local w = WIDTH - 2 * PAD - indent
        local font = _G[line.kind == "title" and "GameFontNormal" or "GameFontHighlightSmall"]
        if font then b.text:SetFontObject(font) end
        local delta = ns.Theme.FontDelta()   -- Opciones → tamaño de letra
        if delta ~= 0 then
            local path, size, flags = b.text:GetFont()
            if path and size then b.text:SetFont(path, size + delta, flags or "") end
        end
        b.text:SetShadowOffset(0, 0)
        if line.kind == "title" then b.text:SetTextColor(UI.text[1], UI.text[2], UI.text[3]) end
        b.text:SetWidth(w)
        b.text:SetText(line.text)
        local h = math.max(MIN_LINE_H, (b.text:GetStringHeight() or MIN_LINE_H) + 2)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", body, "TOPLEFT", indent, -y)
        b:SetSize(w, h)
        b:Show()
        y = y + h
    end
    body:SetHeight(y)
    frame:SetHeight(HEADER_H + 4 + y + PAD)
end

--- Vuelve a calcular y pintar el panel. Sin misiones seguidas se oculta; en combate se deja pendiente.
function Tracker:Refresh()
    if not ns.db then return end
    if InCombatLockdown() then dirty = true; return end
    dirty = false
    if not ns:GetTracked()[1] then
        lastLines = {}
        if frame then frame:Hide() end
        return
    end
    lastLines = self:BuildLines()
    if settings().hide then
        if frame then frame:Hide() end
        return
    end
    self:Create()
    self:ApplyLook()
    render(lastLines)
    frame:Show()
end

--- Agrupa los avisos frecuentes (cambios del registro) en un solo repintado.
local function scheduleRefresh()
    if pending then return end
    pending = true
    C_Timer.After(REFRESH_DELAY, function()
        pending = false
        Tracker:Refresh()
    end)
end

--- Opciones → escala y opacidad del fondo (QuestPrereqDB.tracker.scale/alpha). En combate se deja pendiente.
function Tracker:ApplyLook()
    if not frame then return end
    if InCombatLockdown() then dirty = true; return end
    local s = settings()
    local bg, border = ns.Theme.colors.panelBg, ns.Theme.colors.panelBorder
    local a = ns.Options.Clamp(s.alpha, "alpha")
    frame:SetScale(ns.Options.Clamp(s.scale, "scale"))
    frame:SetBackdropColor(bg[1], bg[2], bg[3], a)
    if frame.headBg then frame.headBg:SetColorTexture(UI.titleBar[1], UI.titleBar[2], UI.titleBar[3], math.min(0.9, a)) end
    -- el borde se apaga con el fondo, pero sin desaparecer del todo (se ve dónde arrastrar)
    frame:SetBackdropBorderColor(border[1], border[2], border[3], math.max(0.25, math.min(border[4] or 1, a)))
end

function Tracker:GetFrame()
    return frame
end

function Tracker:IsShown()
    return frame ~= nil and frame:IsShown()
end

--- Muestra el panel (p.ej. al empezar a seguir una misión) aunque se hubiera ocultado con "x".
function Tracker:ShowPanel()
    settings().hide = false
end

--- /qp tracker: muestra u oculta el panel.
function Tracker:TogglePanel()
    local s = settings()
    s.hide = not s.hide
    if s.hide then
        if frame then frame:Hide() end
        return ns:Print(L["TRACKER_HIDDEN"])
    end
    if not ns:GetTracked()[1] then return ns:Print(L["TRACK_NONE"]) end
    self:Refresh()
end

function Tracker:ToggleCollapsed()
    settings().collapsed = not settings().collapsed
    self:Refresh()
end

---------------------------------------------------------------------------
-- Creación
---------------------------------------------------------------------------
local function savePosition()
    local point, _, _, x, y = frame:GetPoint()
    local s = settings()
    s.point, s.x, s.y = point, x, y
end

local function smallButton(text, tooltip, onClick)
    local b = ns.Theme.Button(header, text, 20, "ghost")
    b:SetHeight(20)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(tooltip)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

function Tracker:Create()
    if frame then return end
    local s = settings()
    frame = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    frame:SetBackdrop(BACKDROP)
    frame:SetBackdropColor(unpack(ns.Theme.colors.panelBg))
    frame:SetBackdropBorderColor(unpack(ns.Theme.colors.panelBorder))
    -- cabecera: un poco más clara, con una raya debajo
    local headBg = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    headBg:SetPoint("TOPLEFT", 1, -1)
    headBg:SetPoint("TOPRIGHT", -1, -1)
    headBg:SetHeight(HEADER_H - 1)
    headBg:SetColorTexture(UI.titleBar[1], UI.titleBar[2], UI.titleBar[3], 0.9)
    frame.headBg = headBg
    local headLine = frame:CreateTexture(nil, "BORDER")
    headLine:SetPoint("TOPLEFT", 1, -HEADER_H)
    headLine:SetPoint("TOPRIGHT", -1, -HEADER_H)
    headLine:SetHeight(1)
    headLine:SetColorTexture(unpack(UI.border))
    frame:SetWidth(WIDTH)
    frame:SetHeight(HEADER_H + 4)
    frame:SetPoint(s.point or "RIGHT", UIParent, s.point or "RIGHT", s.x or -60, s.y or 120)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:SetFrameStrata("MEDIUM")

    header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(HEADER_H - 1)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        if not InCombatLockdown() then frame:StartMoving() end
    end)
    header:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        savePosition()
    end)

    title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("LEFT", PAD, 0)
    title:SetShadowOffset(0, 0)
    ns.Theme.SetColor(title, "tabText")

    local close = smallButton("", L["TRACKER_CLOSE"], function() Tracker:TogglePanel() end)
    ns.Theme.DrawCross(close, 7, UI.textDim)
    close:SetPoint("RIGHT", -2, 0)
    collapseBtn = smallButton("-", L["TRACKER_COLLAPSE"], function() Tracker:ToggleCollapsed() end)
    collapseBtn:SetPoint("RIGHT", close, "LEFT", -2, 0)

    body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", PAD, -(HEADER_H + 4))
    body:SetWidth(WIDTH - 2 * PAD)
end

---------------------------------------------------------------------------
-- Eventos
---------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "UNIT_QUEST_LOG_CHANGED" then
        if arg1 == "player" and ns:GetTracked()[1] then scheduleRefresh() end
    elseif event == "PLAYER_LEVEL_UP" then
        if ns:GetTracked()[1] then scheduleRefresh() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if dirty then Tracker:Refresh() end
    end
end)

--- Se llama en PLAYER_LOGIN (Core.lua), con el proveedor ya listo.
function Tracker:Init()
    events:RegisterEvent("UNIT_QUEST_LOG_CHANGED")
    events:RegisterEvent("PLAYER_LEVEL_UP")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    self:Refresh()
end
