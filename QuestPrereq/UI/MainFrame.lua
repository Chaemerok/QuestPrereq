local _, ns = ...
local L = ns.L

--[[
Ventana principal: dos paneles.

  Izquierda : buscador con autocompletado + lista de resultados (icono completada / pendiente).
  Derecha   : la misión elegida, con pestañas
                Requisitos  → filas de Output.ToRows (árbol de texto plegable con [+]/[-])
                Árbol       → diagrama de cajas y líneas (disposición en UI/TreeLayout.lua, pura)
                ¿Qué falta? → filas de Output.PlanRows
                Ficha       → objetivos y recompensas (Output.DetailRows vía ns:DetailRows)
              En el Árbol, clic derecho en una caja abre su ficha en un panel lateral (sin tapar el árbol).
              y botones "<" (volver) y "Wowhead" (URL para copiar).

Al abrir una misión NO completada que tiene misiones previas se muestra directamente el Árbol.
Todo el cálculo está en módulos puros testeados; aquí solo se pinta. Nada es un frame protegido,
pero por la regla del addon no se abre ni se busca en combate.

API verificada en warcraft.wiki.gg (12.x): BackdropTemplate + SetBackdrop/SetBackdropColor/
SetBackdropBorderColor, Frame:CreateLine + Line:SetStartPoint/SetEndPoint/SetThickness +
TextureBase:SetColorTexture, ScrollFrame:Set/Get*Scroll(Range), OnMouseWheel(self, delta),
OnMouseDown/OnMouseUp(self, button), FontString:SetWordWrap/SetMaxLines, GetCursorPosition,
C_Texture.GetAtlasInfo, EditBox:HighlightText/SetFocus/ClearFocus/SetCursorPosition.
]]

local MainFrame = {}
ns.MainFrame = MainFrame

local unpack = unpack or table.unpack -- luacheck: ignore 143 (WoW es 5.1; los tests, 5.3+)

-- Medidas
local MIN_W, MIN_H, MAX_W, MAX_H = 640, 380, 1800, 1200   -- límites al redimensionar
local MIN_LEFT, MIN_RIGHT = 180, 430                       -- anchura mínima de cada panel
local MARGIN, GAP, TOP = 10, 8, 28                         -- márgenes, hueco del separador, barra de título
local FONT_BUMP = 1                                        -- puntos de letra por encima de las del juego
local ROW_HEIGHT = 18
local LIST_ROW_HEIGHT = 20
local INDENT = 14
local TOGGLE_SIZE = 14
local MIN_CHARS = 3
local CARD_H, CARD_GAP = 58, 4
local TYPE_DELAY = 0.25
local WINDOW_RESULTS = 200     -- coincidencias que se listan en la ventana (el chat usa db.maxResults)
-- Diagrama
local NODE_W, NODE_H = 170, 42
local ANY_W, ANY_H = 64, 18
local COL_W, ROW_H = 190, 70
local TREE_PAD = 16
local MIN_ZOOM, MAX_ZOOM, ZOOM_STEP = 0.35, 2.0, 1.2
local FIT_MIN_ZOOM = 0.55     -- al abrir, "ajustar" no baja de aquí (por debajo no se lee)

local BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

-- Colores por estado de un nodo: fondo, borde y línea que sale de él
local COLORS = {
    done    = { bg = { 0.10, 0.30, 0.10, 0.90 }, border = { 0.30, 0.90, 0.30 }, line = { 0.30, 0.90, 0.30, 0.9 } },
    inLog   = { bg = { 0.30, 0.25, 0.05, 0.90 }, border = { 1.00, 0.82, 0.00 }, line = { 1.00, 0.82, 0.00, 0.9 } },
    avail   = { bg = { 0.05, 0.18, 0.30, 0.90 }, border = { 0.35, 0.75, 1.00 }, line = { 0.35, 0.75, 1.00, 0.9 } },
    pending = { bg = { 0.25, 0.08, 0.08, 0.90 }, border = { 0.90, 0.30, 0.30 }, line = { 0.75, 0.75, 0.75, 0.8 } },
    unknown = { bg = { 0.15, 0.15, 0.15, 0.90 }, border = { 0.60, 0.60, 0.60 }, line = { 0.60, 0.60, 0.60, 0.8 } },
    any     = { bg = { 0.05, 0.05, 0.05, 0.95 }, border = { 0.70, 0.70, 1.00 }, line = { 0.70, 0.70, 1.00, 0.8 } },
}

local frame, editBox, listScroll, listContent, unavailableButton
local leftPanel, rightPanel, splitter
local leftW, rightW = 280, 530 -- se recalculan en applyLayout()
local titleText, subtitleText, backButton, linkButton, copyBox
local tabButtons = {}
local rowScroll, rowContent, treeScroll, treeContent, treeCanvas, treeHint, treeTools, planTools
local listPool, rowPool, nodePool, linePool, cardPool = {}, {}, {}, {}, {}
local styleButton
local searchTimer

-- Estado
local matchState = { kind = "hint" }   -- kind: "hint" | "message" | "matches"
local view = nil                        -- { questId, result, expanded, plan, layout }
local currentTab = "reqs"               -- "reqs" | "tree" | "plan" | "info"
local infoView, sideView, sidePanel     -- ficha: pestaña y panel lateral del árbol
local DETAIL_ROW_H, ICON_SIZE, SIDE_W = 24, 24, 380
-- Ficha: puntos de letra sobre GameFontHighlight (texto) y para los títulos de sección
local DETAIL_FONT_BUMP, DETAIL_HEADER_BUMP = 2, 5
local WOWHEAD_W, WOWHEAD_H = 30, 20
local history = {}

--- FontString con la plantilla del juego y FONT_BUMP puntos más (GetFont/SetFont verificadas; sin
--- CreateFont, que obligaría a crear un global).
local function newText(parent, template, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY", template)
    local path, size, flags = fs:GetFont()
    if path and size then fs:SetFont(path, size + FONT_BUMP, flags or "") end
    return fs
end

local function backdrop(f, colors)
    f:SetBackdrop(BACKDROP)
    f:SetBackdropColor(unpack(colors.bg))
    f:SetBackdropBorderColor(unpack(colors.border))
end

---------------------------------------------------------------------------
-- Filas de texto (panel izquierdo y pestañas Requisitos / ¿Qué falta?)
---------------------------------------------------------------------------
--- Tooltip de las filas "Se consigue de": clic → waypoint.
--- ¿Lleva la fila a un waypoint? (los ítems no tienen zona)
local function hasWaypoint(row)
    return row ~= nil and row.starter ~= nil and row.starter.kind ~= "item"
end

local function onStarterEnter(self)
    local row = self.data
    if not hasWaypoint(row) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(L["WAY_CLICK"])
    GameTooltip:Show()
end

local function createTextRow(parent, pool, i, height, onClick, withToggle)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(height)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(i - 1) * height)
    b:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, -(i - 1) * height)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", onStarterEnter)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    b.highlight = hl

    if withToggle then
        local toggle = CreateFrame("Button", nil, b)
        toggle:SetSize(TOGGLE_SIZE, TOGGLE_SIZE)
        toggle:RegisterForClicks("LeftButtonUp")
        toggle:SetScript("OnClick", function(self)
            local row = self:GetParent().data
            if not (row and row.collapsible and view) then return end
            view.expanded[row.key] = not row.expanded
            MainFrame:Render()
        end)
        toggle.label = newText(toggle, "GameFontNormalSmall")
        toggle.label:SetAllPoints()
        b.toggle = toggle
    else
        b.toggle = false -- explícito: la fila no tiene [+]/[-]
    end

    local label = newText(b, "GameFontHighlightSmall")
    label:SetHeight(height)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    b.label = label

    pool[i] = b
    return b
end

local function fillTextRow(b, row, text)
    b.data = row
    local x = 4 + (row.depth or 0) * INDENT
    local labelX = x
    if b.toggle then
        b.toggle:ClearAllPoints()
        b.toggle:SetPoint("LEFT", b, "LEFT", x, 0)
        if row.collapsible then
            b.toggle.label:SetText(row.expanded and "[-]" or "[+]")
            b.toggle:Show()
        else
            b.toggle:Hide()
        end
        labelX = x + TOGGLE_SIZE + 2
    end
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", b, "LEFT", labelX, 0)
    b.label:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    b.label:SetText(text or "")
    if (row.questId and row.kind ~= "header") or hasWaypoint(row) then b.highlight:Show() else b.highlight:Hide() end
    b:Show()
end

local function onRowClick(self)
    local row = self.data
    if hasWaypoint(row) then return ns:GoTo({ row.starter }) end
    if row and row.questId and row.kind ~= "header" then MainFrame:OpenQuest(row.questId, true) end
end

---------------------------------------------------------------------------
-- Panel izquierdo: resultados de búsqueda
---------------------------------------------------------------------------
--- Filas de la lista de la izquierda (también las usan los tests).
function MainFrame:GetMatchRows()
    if matchState.kind == "matches" then
        local m = matchState.matches
        local rows = {
            { kind = "header", depth = 0, text = L["MULTIPLE_FOUND"]:format(m.total or #m, matchState.query, #m) },
        }
        for _, match in ipairs(m) do
            rows[#rows + 1] = { kind = "match", depth = 0, questId = match.id, text = ns:MatchText(match),
                                completed = ns.PlayerState.IsQuestCompleted(match.id) }
        end
        return rows
    elseif matchState.kind == "message" then
        return { { kind = "header", depth = 0, text = matchState.text } }
    end
    return { { kind = "header", depth = 0, text = L["WINDOW_HINT"] } }
end

--- Tarjetas de los resultados (también las usan los tests). Se calculan una vez por búsqueda.
function MainFrame:GetCards()
    if matchState.kind ~= "matches" then return {} end
    if not matchState.cards then
        local cards, memo = {}, {}
        for _, m in ipairs(matchState.matches) do
            local c = ns:CardFor(m.id, memo)
            if c then
                -- motivo de la coincidencia (zona/clase), salvo que ya salga en la tarjeta
                if m.via and not c.metaText:find(m.via, 1, true) then
                    c.metaText = (c.metaText ~= "" and (c.metaText .. " - ") or "") .. m.via
                end
                cards[#cards + 1] = c
            end
        end
        matchState.cards = cards
    end
    return matchState.cards
end

local CARD_COLORS = {
    done = COLORS.done, active = COLORS.inLog, available = COLORS.avail, blocked = COLORS.pending, unknown = COLORS.unknown,
}

local function onCardClick(self)
    if self.questId then MainFrame:OpenQuest(self.questId, true) end
end

local function getCard(i)
    local card = cardPool[i]
    if card then return card end
    card = CreateFrame("Button", nil, listContent, "BackdropTemplate")
    card:SetHeight(CARD_H)
    card:RegisterForClicks("LeftButtonUp")
    card:SetScript("OnClick", onCardClick)
    local hl = card:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 3, -3)
    hl:SetPoint("BOTTOMRIGHT", -3, 3)
    hl:SetColorTexture(1, 1, 1, 0.06)
    card.title = newText(card, "GameFontNormal")
    card.title:SetPoint("TOPLEFT", 8, -7)
    card.title:SetPoint("TOPRIGHT", -8, -7)
    card.title:SetJustifyH("LEFT")
    card.title:SetWordWrap(false)
    card.level = newText(card, "GameFontHighlightSmall")
    card.level:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 18, -3)
    card.level:SetPoint("RIGHT", -8, 0)
    card.level:SetJustifyH("LEFT")
    card.level:SetWordWrap(false)
    card.meta = newText(card, "GameFontDisableSmall")
    card.meta:SetPoint("TOPLEFT", card.level, "BOTTOMLEFT", 0, -3)
    card.meta:SetPoint("RIGHT", -8, 0)
    card.meta:SetJustifyH("LEFT")
    card.meta:SetWordWrap(false)
    cardPool[i] = card
    return card
end

local function renderCards(rows)
    -- cabecera (nº de resultados o mensaje) como primera fila de texto
    local header = listPool[1] or createTextRow(listContent, listPool, 1, LIST_ROW_HEIGHT, onRowClick, false)
    fillTextRow(header, rows[1], rows[1].text)
    for i = 2, #listPool do listPool[i]:Hide() end
    local cards = MainFrame:GetCards()
    local y = LIST_ROW_HEIGHT + 2
    for i, c in ipairs(cards) do
        local card = getCard(i)
        card.questId = c.id
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", listContent, "TOPLEFT", 0, -y)
        card:SetPoint("TOPRIGHT", listContent, "TOPRIGHT", 0, -y)
        card:SetBackdrop(BACKDROP)
        local col = CARD_COLORS[c.status] or COLORS.unknown
        card:SetBackdropColor(col.bg[1], col.bg[2], col.bg[3], 0.55)
        if view and view.questId == c.id then
            card:SetBackdropBorderColor(1, 0.82, 0)          -- la que se está viendo
        else
            card:SetBackdropBorderColor(col.border[1] * 0.6, col.border[2] * 0.6, col.border[3] * 0.6)
        end
        card.title:SetText(c.title)
        card.level:SetText(c.levelText)
        card.meta:SetText(c.metaText)
        card:Show()
        y = y + CARD_H + CARD_GAP
    end
    for i = #cards + 1, #cardPool do cardPool[i]:Hide() end
    listContent:SetHeight(math.max(1, y))
end

local function renderList()
    local rows = MainFrame:GetMatchRows()
    if ns.db.listStyle == "cards" and matchState.kind == "matches" then
        renderCards(rows)
    else
        for i, row in ipairs(rows) do
            local b = listPool[i] or createTextRow(listContent, listPool, i, LIST_ROW_HEIGHT, onRowClick, false)
            fillTextRow(b, row, row.text)
        end
        for i = #rows + 1, #listPool do listPool[i]:Hide() end
        for _, card in ipairs(cardPool) do card:Hide() end
        listContent:SetHeight(math.max(1, #rows * LIST_ROW_HEIGHT))
    end
    styleButton:SetText(ns.db.listStyle == "cards" and L["LIST_COMPACT"] or L["LIST_CARDS"])
    if ns.db.showUnavailable then
        unavailableButton:SetText(L["HIDE_UNAVAILABLE"])
    else
        local hidden = matchState.matches and matchState.matches.hidden or 0
        unavailableButton:SetText(L["SHOW_UNAVAILABLE"]:format(hidden))
    end
end

---------------------------------------------------------------------------
-- Panel derecho: pestañas de texto
---------------------------------------------------------------------------
--- Filas de la pestaña de texto actual (Requisitos o ¿Qué falta?). También las usan los tests.
function MainFrame:GetRows()
    if not view then return {} end
    if currentTab == "plan" then
        view.plan = view.plan or ns:BuildPlan(view.result)
        return ns.Output.PlanRows(view.result, view.plan,
            { byZone = ns.db.planByZone == true, tracking = ns:IsTracking(view.questId) })
    end
    return ns.Output.ToRows(view.result, view.expanded)
end

local function renderRows()
    local rows = MainFrame:GetRows()
    for i, row in ipairs(rows) do
        local b = rowPool[i] or createTextRow(rowContent, rowPool, i, ROW_HEIGHT, onRowClick, true)
        fillTextRow(b, row, row.text and ns.Output.RowText(row) or "")
    end
    for i = #rows + 1, #rowPool do rowPool[i]:Hide() end
    rowContent:SetHeight(math.max(1, #rows * ROW_HEIGHT))
end

---------------------------------------------------------------------------
-- Ficha (objetivos y recompensas): pestaña "Ficha" y panel lateral del árbol
---------------------------------------------------------------------------
--- Ficha en un scroll: { scroll, content, pool }. Filas de altura variable (el texto se parte).
local function createDetailView(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    return { scroll = scroll, content = content, pool = {} }
end

local function onDetailEnter(self)
    local row = self.data
    if hasWaypoint(row) then return onStarterEnter(self) end
    if not (row and row.itemId) then return end
    -- GameTooltip:SetHyperlink("item:ID") verificada: vale para cualquier objeto (pide los datos si no están).
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. row.itemId)
    GameTooltip:Show()
end

local function getDetailRow(dv, i)
    local b = dv.pool[i]
    if b then return b end
    b = CreateFrame("Button", nil, dv.content)
    b:SetScript("OnEnter", onDetailEnter)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        local row = self.data
        if hasWaypoint(row) then ns:GoTo({ row.starter }) end
    end)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(ICON_SIZE, ICON_SIZE)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.fontPath, b.fontSize, b.fontFlags = b.label:GetFont()
    b.label:SetJustifyH("LEFT")
    b.label:SetJustifyV("TOP")
    b.label:SetWordWrap(true)
    local wh = CreateFrame("Button", nil, b, "UIPanelButtonTemplate")
    wh:SetSize(WOWHEAD_W, WOWHEAD_H)
    wh:SetText("W")
    wh:SetScript("OnClick", function(self)
        local row = self:GetParent().data
        if row and row.link then MainFrame:ShowURL(ns.Output.WowheadURL(row.link.id, row.link.kind)) end
    end)
    wh:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(L["DETAIL_WOWHEAD"])
        GameTooltip:Show()
    end)
    wh:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.wowhead = wh
    dv.pool[i] = b
    return b
end

local ROW_COLOR = { header = "|cffffd100", note = "|cff999999", text = "|cffcccccc" }

--- Pinta las filas de una ficha. width = anchura útil del contenido.
local function renderDetail(dv, rows, width)
    dv.content:SetWidth(width)
    local y = 0
    for i, row in ipairs(rows) do
        local b = getDetailRow(dv, i)
        b.data = row
        if row.kind == "header" and i > 1 then y = y + 12 end
        if b.fontPath and b.fontSize then
            local bump = (row.kind == "header") and DETAIL_HEADER_BUMP or DETAIL_FONT_BUMP
            b.label:SetFont(b.fontPath, b.fontSize + bump, b.fontFlags or "")
        end
        local x = 4 + (row.depth or 0) * (INDENT + 4)
        if row.texture then
            b.icon:SetTexture(row.texture)
            b.icon:ClearAllPoints()
            b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", x, -1)
            b.icon:Show()
            x = x + ICON_SIZE + 6
        end
        if not row.texture then b.icon:Hide() end
        local maxW = math.max(40, width - x - (row.link and (WOWHEAD_W + 8) or 4))
        b.label:ClearAllPoints()
        b.label:SetPoint("TOPLEFT", b, "TOPLEFT", x, row.texture and -5 or -3)
        b.label:SetWidth(maxW)
        local color = ROW_COLOR[row.kind]
        b.label:SetText(color and (color .. row.text .. "|r") or row.text)
        local textH = (b.label:GetStringHeight() or 0) + (row.texture and 10 or 6)
        local h = math.max(row.texture and (ICON_SIZE + 4) or DETAIL_ROW_H, textH)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", dv.content, "TOPLEFT", 0, -y)
        b:SetSize(width, h)
        -- el botón W va justo detrás del texto (o a la derecha si el texto ocupa toda la línea)
        b.wowhead:ClearAllPoints()
        local textW = b.label:GetStringWidth() or maxW
        b.wowhead:SetPoint("TOPLEFT", b, "TOPLEFT", x + math.min(textW, maxW) + 8, row.texture and -3 or -1)
        b.wowhead:SetShown(row.link ~= nil)
        b:Show()
        y = y + h
    end
    for i = #rows + 1, #dv.pool do dv.pool[i]:Hide() end
    dv.content:SetHeight(math.max(1, y))
end

--- Filas de la ficha de la pestaña o del panel lateral (también las usan los tests).
function MainFrame:GetDetailRows(which)
    if not view then return {} end
    local id = (which == "side") and view.sideId or view.questId
    if not id then return {} end
    return ns:DetailRows(id)
end

local function renderSide()
    if not (view and view.sideId and currentTab == "tree") then
        sidePanel:Hide()
        return
    end
    local provider = ns.Provider.GetActive()
    local name = provider and provider:GetQuestName(view.sideId) or ("#" .. view.sideId)
    sidePanel.title:SetText(("%s %s"):format(ns.Output.StatusIcon(ns:QuestStatus(view.sideId)), name))
    renderDetail(sideView, MainFrame:GetDetailRows("side"), SIDE_W - 34)
    sidePanel:Show()
end

--- Abre (o cierra, si ya estaba abierta) la ficha de una misión en el panel lateral del árbol.
function MainFrame:ShowDetail(questId)
    if not view or InCombatLockdown() then return end
    if view.sideId == questId and sidePanel:IsShown() then questId = nil end
    view.sideId = questId
    sideView.scroll:SetVerticalScroll(0)
    renderSide()
end

function MainFrame:GetSideQuest()
    return view and sidePanel and sidePanel:IsShown() and view.sideId or nil
end

--- Repinta la ficha visible (pestaña o panel lateral), p.ej. cuando termina el índice de recompensas.
function MainFrame:RefreshDetail()
    if not (frame and frame:IsShown() and view) then return end
    if currentTab == "info" then renderDetail(infoView, MainFrame:GetDetailRows("info"), rightW - 40) end
    if MainFrame:GetSideQuest() then renderSide() end
end

-- Los datos de misiones y objetos llegan del servidor más tarde: se repinta la ficha visible.
local refreshPending = false
local function onDataLoaded()
    if refreshPending or not (frame and frame:IsShown() and view) then return end
    if currentTab ~= "info" and not MainFrame:GetSideQuest() then return end
    refreshPending = true
    C_Timer.After(0.2, function()
        refreshPending = false
        MainFrame:RefreshDetail()
    end)
end

---------------------------------------------------------------------------
-- Panel derecho: diagrama
---------------------------------------------------------------------------
local function nodeColors(node)
    if node.kind == "any" then return COLORS.any end
    local st = node.status
    if node.completed or st == "done" then return COLORS.done end
    if node.inLog or st == "active" then return COLORS.inLog end
    if st == "available" then return COLORS.avail end
    if node.unknown or st == "unknown" or st == nil then return COLORS.unknown end
    return COLORS.pending
end

local function nodeStatus(node)
    if node.completed then return "done" end
    if node.inLog then return "active" end
    return node.status or "unknown"
end

local STATUS_TEXT_KEY = {
    done = "ALREADY_DONE", active = "IN_LOG", available = "CAN_ACCEPT", blocked = "CANNOT_ACCEPT", unknown = "CHAIN_NO_DATA",
}

local function onNodeEnter(self)
    local node = self.node
    if not node or node.kind == "any" then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(("%s [%d]"):format(node.name or "?", node.id))
    local st = nodeStatus(node)
    GameTooltip:AddLine(ns.Output.StatusIcon(st) .. " " .. L[STATUS_TEXT_KEY[st] or "CHAIN_NO_DATA"], 1, 1, 1, true)
    if node.variants then
        GameTooltip:AddLine(L["TREE_VARIANTS_COUNT"]:format(node.variants), 0.8, 0.8, 0.8, true)
        if node.noneAllowed then GameTooltip:AddLine(L["TREE_NONE_ALLOWED"], 1, 0.3, 0.3, true) end
    end
    -- quién la da y dónde
    local provider = ns.Provider.GetActive()
    local quest = provider and provider:GetQuest(node.id)
    if quest and ns.Starters then
        local s = ns.Starters.Describe(quest, provider, ns.PlayerState)[1]
        if s then GameTooltip:AddLine(L["STARTED_BY"] .. " " .. ns.Output.DescribeStarter(s), 0.8, 0.8, 0.8, true) end
    end
    if node.kind ~= "target" then GameTooltip:AddLine(L["TREE_CLICK"], 0.5, 0.8, 1) end
    GameTooltip:AddLine(L["TREE_RIGHT_CLICK"], 0.5, 0.8, 1)
    GameTooltip:Show()
end

local function onNodeClick(self, button)
    local node = self.node
    if not node or node.kind == "any" then return end
    if button == "RightButton" then
        MainFrame:ShowDetail(node.id)
    elseif node.kind ~= "target" then
        MainFrame:OpenQuest(node.id, true)
    end
end

local function getNodeBox(i)
    local box = nodePool[i]
    if box then return box end
    box = CreateFrame("Button", nil, treeCanvas, "BackdropTemplate")
    box:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    box:SetScript("OnClick", onNodeClick)
    box:SetScript("OnEnter", onNodeEnter)
    box:SetScript("OnLeave", function() GameTooltip:Hide() end)
    box.label = newText(box, "GameFontHighlightSmall")
    box.label:SetPoint("TOPLEFT", 6, -4)
    box.label:SetPoint("BOTTOMRIGHT", -6, 4)
    box.label:SetJustifyH("CENTER")
    box.label:SetJustifyV("MIDDLE")
    box.label:SetWordWrap(true)
    box.label:SetMaxLines(2)
    nodePool[i] = box
    return box
end

local function getLine(i)
    local line = linePool[i]
    if line then return line end
    line = treeCanvas:CreateLine(nil, "BACKGROUND")
    line:SetThickness(2)
    linePool[i] = line
    return line
end

local treeViewSize, centerPan -- se definen más abajo (las usa renderTree)

local function treeOptions()
    return { route = ns.db.treeRoute == true, hideNotAllowed = ns.db.treeAllVariants ~= true }
end

--- Disposición del diagrama de la misión actual (también la usan los tests).
function MainFrame:GetTreeLayout()
    if not view then return nil end
    view.layout = view.layout or ns.TreeLayout.Build(view.result.chain, treeOptions())
    return view.layout
end

--- Tamaño del diagrama sin escalar (unidades del lienzo).
local function treeSize(layout)
    return layout.cols * COL_W - (COL_W - NODE_W) + TREE_PAD * 2,
           layout.rows * ROW_H - (ROW_H - NODE_H) + TREE_PAD * 2
end

--- Tamaño visible del panel del diagrama.
treeViewSize = function()
    return treeScroll:GetWidth() or (rightW - 8), treeScroll:GetHeight() or 1
end

--- Desplazamiento que centra el diagrama: centrado en horizontal; en vertical, centrado si cabe y,
--- si no, pegado arriba (se empieza por las primeras previas).
centerPan = function(layout)
    local w, h = treeSize(layout)
    local zoom = view.zoom or 1
    local vw, vh = treeViewSize()
    view.panX = (vw - w * zoom) / 2
    view.panY = math.max(0, (vh - h * zoom) / 2)
end

--- Zoom que hace caber el diagrama en el panel (entre FIT_MIN_ZOOM y 1).
local function fitZoom(layout)
    local w, h = treeSize(layout)
    local vw, vh = treeScroll:GetWidth(), treeScroll:GetHeight()
    if not (vw and vh and vw > 0 and vh > 0) then return 1 end
    return math.max(FIT_MIN_ZOOM, math.min(1, vw / w, vh / h))
end

local function renderTree()
    local layout = MainFrame:GetTreeLayout()
    if not layout then return end
    view.zoom = view.zoom or fitZoom(layout)
    local zoom = view.zoom
    local contentW, contentH = treeSize(layout)
    local viewW, viewH = treeViewSize()
    if not view.panX then centerPan(layout) end
    -- Desplazamiento libre: el scroll no se mueve (solo recorta); el lienzo escalado se coloca con
    -- view.panX/panY (píxeles sin escalar). Los desplazamientos de SetPoint van en unidades del lienzo.
    treeContent:SetSize(math.max(1, viewW), math.max(1, viewH))
    treeCanvas:SetScale(zoom)
    treeCanvas:SetSize(math.max(1, contentW), math.max(1, contentH))
    treeCanvas:ClearAllPoints()
    treeCanvas:SetPoint("TOPLEFT", treeContent, "TOPLEFT", view.panX / zoom, -view.panY / zoom)

    local function center(col, row)
        return TREE_PAD + col * COL_W + NODE_W / 2, TREE_PAD + row * ROW_H + NODE_H / 2
    end

    for i, node in ipairs(layout.nodes) do
        local box = getNodeBox(i)
        box.node = node
        box:ClearAllPoints()
        local w, h = NODE_W, NODE_H
        if node.kind == "any" then w, h = ANY_W, ANY_H end
        local cx, cy = center(node.col, node.row)
        box:SetSize(w, h)
        box:SetPoint("CENTER", treeCanvas, "TOPLEFT", cx, -cy)
        backdrop(box, nodeColors(node))
        if node.kind == "any" then
            box.label:SetText(L["TREE_ANY"])
        else
            local text = ("%s %s"):format(ns.Output.StatusIcon(nodeStatus(node)), node.name or ("#" .. node.id))
            if node.variants then text = text .. (" |cffaaaaaa(x%d)|r"):format(node.variants) end
            if node.kind == "target" then text = "|cffffd100" .. text .. "|r" end
            box.label:SetText(text)
        end
        box:Show()
    end
    for i = #layout.nodes + 1, #nodePool do nodePool[i]:Hide() end

    -- Líneas: de la caja de arriba a la de abajo, pasando por los puntos intermedios.
    local used = 0
    local function segment(c, startFn, endFn)
        used = used + 1
        local line = getLine(used)
        line:ClearAllPoints()
        startFn(line)
        endFn(line)
        line:SetColorTexture(c[1], c[2], c[3], c[4])
        line:Show()
    end
    for _, e in ipairs(layout.edges) do
        local from, to = nodePool[e.from], nodePool[e.to]
        local c = nodeColors(layout.nodes[e.from]).line
        local prevFn = function(line) line:SetStartPoint("BOTTOM", from, 0, 0) end
        for _, pt in ipairs(e.via or {}) do
            local x, y = center(pt.col, pt.row)
            segment(c, prevFn, function(line) line:SetEndPoint("TOPLEFT", treeCanvas, x, -y) end)
            prevFn = function(line) line:SetStartPoint("TOPLEFT", treeCanvas, x, -y) end
        end
        segment(c, prevFn, function(line) line:SetEndPoint("TOP", to, 0, 0) end)
    end
    for i = used + 1, #linePool do linePool[i]:Hide() end

    treeTools.zoomText:SetText(("%d%%"):format(math.floor(zoom * 100 + 0.5)))
    treeTools.route:SetText(ns.db.treeRoute and L["TREE_ROUTE_ON"] or L["TREE_ROUTE_OFF"])
    if ns.db.treeAllVariants then
        treeTools.variants:SetText(L["TREE_VARIANTS_HIDE"])
    else
        treeTools.variants:SetText(L["TREE_VARIANTS_SHOW"]:format(layout.hiddenAlternatives or 0))
    end
end

-- Arrastrar el fondo del diagrama para moverse (sin límites: puede salir de la vista; el botón
-- "Centrar" lo devuelve); la rueda desplaza en vertical; Ctrl+rueda hace zoom.
local function setPan(x, y)
    if not view then return end
    view.panX, view.panY = x, y
    local zoom = view.zoom or 1
    treeCanvas:ClearAllPoints()
    treeCanvas:SetPoint("TOPLEFT", treeContent, "TOPLEFT", x / zoom, -y / zoom)
end

local function onTreeDragUpdate(sf)
    local x, y = GetCursorPosition()
    local scale = sf:GetEffectiveScale()
    local d = sf.drag
    setPan(d.px + (x - d.x) / scale, d.py - (y - d.y) / scale)
end

--- Desplazamiento actual del diagrama (también lo usan los tests).
function MainFrame:GetPan()
    return view and view.panX, view and view.panY
end

--- Mueve el diagrama a mano (tests y arrastre).
function MainFrame:SetPan(x, y)
    setPan(x, y)
end

--- Vuelve a centrar el diagrama (sin cambiar el zoom).
function MainFrame:CenterTree()
    if not view or not treeScroll then return end
    centerPan(self:GetTreeLayout())
    renderTree()
end

--- Cambia el zoom manteniendo el centro de lo que se ve. z = nil → ajustar al panel.
function MainFrame:SetZoom(z)
    if not view or not treeScroll then return end
    local layout = self:GetTreeLayout()
    local old = view.zoom or 1
    if z == nil then z = fitZoom(layout) end
    z = math.max(MIN_ZOOM, math.min(MAX_ZOOM, z))
    local vw, vh = treeViewSize()
    if view.panX == nil then centerPan(layout) end
    -- punto del lienzo que está en el centro de la vista; tras el zoom sigue en el centro
    local cx = (vw / 2 - view.panX) / old
    local cy = (vh / 2 - view.panY) / old
    view.zoom = z
    view.panX, view.panY = vw / 2 - cx * z, vh / 2 - cy * z
    renderTree()
end

function MainFrame:GetZoom()
    return view and view.zoom
end

--- Solo para tests.
function MainFrame._TreeScroll()
    return treeScroll
end

--- Cambia una opción del árbol (ruta sugerida / todas las variantes) y lo vuelve a calcular.
local function toggleTreeOption(key)
    ns.db[key] = not ns.db[key]
    if view then view.layout, view.zoom = nil, nil end
    MainFrame:Render()
end
MainFrame.ToggleTreeOption = function(_, key) toggleTreeOption(key) end

---------------------------------------------------------------------------
-- Render general
---------------------------------------------------------------------------
local function updateHeader()
    if view then
        local q = view.result.quest
        titleText:SetText(("%s %s"):format(ns.Output.StatusIcon(view.result.state), q.name or "?"))
        local parts = { ("[%d]"):format(q.id) }
        if q.level then parts[#parts + 1] = L["PLAN_LEVEL"]:format(q.level) end
        if q.zone then parts[#parts + 1] = ns.PlayerState.GetZoneName(q.zone) or ("#" .. q.zone) end
        subtitleText:SetText(table.concat(parts, "  -  "))
    else
        titleText:SetText("")
        subtitleText:SetText(L["RIGHT_HINT"])
    end
    for name, tab in pairs(tabButtons) do
        local selected = name == currentTab
        if selected then
            tab:SetBackdropColor(0.35, 0.28, 0.05, 0.95)
            tab:SetBackdropBorderColor(1, 0.82, 0)
        else
            tab:SetBackdropColor(0.08, 0.08, 0.08, 0.95)
            tab:SetBackdropBorderColor(0.5, 0.5, 0.5)
        end
        if view then tab:Enable() else tab:Disable() end
    end
    if #history > 0 then backButton:Enable() else backButton:Disable() end
    if view then linkButton:Enable() else linkButton:Disable() end
end

function MainFrame:Render()
    if not frame then return end
    renderList()
    updateHeader()
    local showTree = view ~= nil and currentTab == "tree"
    local showInfo = view ~= nil and currentTab == "info"
    rowScroll:SetShown(view ~= nil and not showTree and not showInfo)
    infoView.scroll:SetShown(showInfo)
    treeScroll:SetShown(showTree)
    treeHint:SetShown(showTree)
    treeTools:SetShown(showTree)
    local showPlan = view ~= nil and currentTab == "plan"
    planTools:SetShown(showPlan)
    if showPlan then
        planTools.track:SetText(ns:IsTracking(view.questId) and L["PLAN_UNTRACK"] or L["PLAN_TRACK"])
        planTools.zone:SetText(ns.db.planByZone and L["PLAN_BY_ORDER"] or L["PLAN_BY_ZONE"])
        if view.result.alreadyDone then planTools.track:Disable() else planTools.track:Enable() end
    end
    if view then
        if showTree then
            renderTree()
        elseif showInfo then
            renderDetail(infoView, MainFrame:GetDetailRows("info"), rightW - 40)
        else
            renderRows()
        end
    end
    renderSide()
    if copyBox:IsShown() and (not view or copyBox.questId ~= view.questId) then copyBox:Hide() end
end

---------------------------------------------------------------------------
-- Navegación
---------------------------------------------------------------------------
--- Pestaña por defecto: el Árbol si la misión no está completada y tiene previas.
local function defaultTab(result)
    local chain = result.chain
    if not result.alreadyDone and chain and chain.groups and chain.groups[1] then return "tree" end
    return "reqs"
end

local function setView(questId, result)
    view = { questId = questId, result = result, expanded = {} }
    currentTab = defaultTab(result)
    rowScroll:SetVerticalScroll(0)
    infoView.scroll:SetVerticalScroll(0)
    treeScroll:SetHorizontalScroll(0)
    treeScroll:SetVerticalScroll(0)
    view.panX, view.panY = nil, nil
end

--- Muestra una misión. pushHistory: guardar la actual para el botón "<".
function MainFrame:OpenQuest(questId, pushHistory)
    if InCombatLockdown() then return ns:Print(L["IN_COMBAT"]) end
    if not frame then self:Create() end
    local result, err = ns:Evaluate(questId)
    if not result then
        matchState = { kind = "message", text = L[err]:format(tostring(questId)) }
    else
        if pushHistory and view and view.questId ~= questId then
            history[#history + 1] = view.questId
        elseif not pushHistory then
            wipe(history)
        end
        setView(questId, result)
    end
    self:Render()
    frame:Show()
end

function MainFrame:Back()
    local id = table.remove(history)
    if not id then return end
    local result = ns:Evaluate(id)
    if not result then return end
    setView(id, result)
    self:Render()
end

function MainFrame:SetTab(name)
    if not view or InCombatLockdown() then return end
    currentTab = name
    rowScroll:SetVerticalScroll(0)
    infoView.scroll:SetVerticalScroll(0)
    self:Render()
end

function MainFrame:GetTab()
    return currentTab
end

--- Vuelve a evaluar la misión abierta (tras entregar/aceptar misiones), sin cambiar de pestaña.
function MainFrame:RefreshQuest()
    if not (frame and frame:IsShown() and view) or InCombatLockdown() then return end
    local result = ns:Evaluate(view.questId)
    if not result then return end
    view.result, view.plan, view.layout = result, nil, nil
    matchState.cards = nil
    self:Render()
end

--- "¿Qué falta?": seguir / dejar de seguir la misión abierta.
function MainFrame:ToggleTrack()
    if not view then return end
    if ns:IsTracking(view.questId) then ns:Untrack() else ns:Track(view.questId) end
    view.plan = nil
    self:Render()
end

--- "¿Qué falta?": agrupar los pasos por zona u orden sugerido.
function MainFrame:TogglePlanByZone()
    ns.db.planByZone = not ns.db.planByZone
    self:Render()
end

--- Compatibilidad: "¿Qué falta?" de la misión actual.
function MainFrame:ShowPlan()
    self:SetTab("plan")
end

--- Busca el texto. submit = true (Enter): si hay una sola coincidencia, la abre directamente.
function MainFrame:Search(text, submit)
    if InCombatLockdown() then return end
    if not frame then self:Create() end
    text = strtrim(text or "")
    if text == "" then return end
    if submit and tonumber(text) then return self:OpenQuest(tonumber(text)) end

    local matches, err = ns:Find(text, WINDOW_RESULTS)
    if not matches then
        matchState = { kind = "message", text = L[err], query = text }
    elseif #matches == 0 then
        local msg = L["NOT_FOUND"]:format(text)
        if matches.hidden and matches.hidden > 0 then msg = msg .. " " .. L["HIDDEN_COUNT"]:format(matches.hidden) end
        matchState = { kind = "message", text = msg, query = text, matches = matches }
    else
        matchState = { kind = "matches", matches = matches, query = text }
        listScroll:SetVerticalScroll(0)
        if #matches == 1 and submit then return self:OpenQuest(matches[1].id) end
    end
    self:Render()
end

--- Alterna la lista de resultados entre tarjetas y una línea por misión.
function MainFrame:ToggleListStyle()
    ns.db.listStyle = (ns.db.listStyle == "cards") and "compact" or "cards"
    self:Render()
end

--- Repite la última búsqueda (p.ej. tras cambiar "mostrar de otra raza/clase").
function MainFrame:RefreshSearch()
    if frame and matchState.query then self:Search(matchState.query, false) end
end

--- Muestra la URL de Wowhead de la misión, seleccionada para copiarla con Ctrl+C.
function MainFrame:ShowLink(questId)
    if InCombatLockdown() then return ns:Print(L["IN_COMBAT"]) end
    if not frame then self:Create() end
    if not view or view.questId ~= questId then self:OpenQuest(questId) end
    self:ShowURL(ns.Output.WowheadURL(questId))
end

--- Muestra una URL en el cuadro de copiar (WoW no deja abrir el navegador ni escribir en el portapapeles).
function MainFrame:ShowURL(url)
    if InCombatLockdown() then return ns:Print(L["IN_COMBAT"]) end
    if not frame then self:Create() end
    copyBox.url = url
    copyBox.questId = view and view.questId
    copyBox:SetText(url)
    copyBox:SetCursorPosition(0)
    copyBox:Show()
    frame:Show()
    copyBox:SetFocus()
    copyBox:HighlightText()
    ns:Print(L["COPY_HINT"])
end

---------------------------------------------------------------------------
-- Autocompletado
---------------------------------------------------------------------------
local function onTextChanged(self, userInput)
    if not userInput then return end
    if searchTimer then searchTimer:Cancel(); searchTimer = nil end
    local text = self:GetText() or ""
    if #ns.Search.Normalize(text) < MIN_CHARS or tonumber(strtrim(text)) then return end
    searchTimer = C_Timer.NewTimer(TYPE_DELAY, function()
        searchTimer = nil
        if frame and frame:IsShown() then MainFrame:Search(text, false) end
    end)
end

---------------------------------------------------------------------------
-- Creación
---------------------------------------------------------------------------
local function savePosition()
    local point, _, _, x, y = frame:GetPoint()
    ns.db.window.point, ns.db.window.x, ns.db.window.y = point, x, y
    ns.db.window.width, ns.db.window.height = frame:GetWidth(), frame:GetHeight()
end

--- Recoloca los paneles según el tamaño de la ventana y la posición del separador (ns.db.window.split).
local function applyLayout()
    local w = frame:GetWidth()
    local maxLeft = w - 2 * MARGIN - GAP - MIN_RIGHT
    local split = math.max(MIN_LEFT, math.min(ns.db.window.split or 280, maxLeft))
    leftW, rightW = split, w - 2 * MARGIN - GAP - split
    leftPanel:SetWidth(leftW)
    rightPanel:ClearAllPoints()
    rightPanel:SetPoint("TOPLEFT", frame, "TOPLEFT", MARGIN + leftW + GAP, -TOP)
    rightPanel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -MARGIN, MARGIN)
    splitter:ClearAllPoints()
    splitter:SetPoint("TOPLEFT", frame, "TOPLEFT", MARGIN + leftW, -TOP)
    splitter:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", MARGIN + leftW, MARGIN)
    listContent:SetWidth(leftW - 34)
    rowContent:SetWidth(rightW - 40)
end

-- Separador: arrastrar cambia la anchura del panel izquierdo.
local function onSplitterUpdate()
    local x = GetCursorPosition() / frame:GetEffectiveScale()
    ns.db.window.split = x - frame:GetLeft() - MARGIN - GAP / 2
    applyLayout()
    MainFrame:Render()
end

local function createSplitter()
    splitter = CreateFrame("Button", nil, frame)
    splitter:SetWidth(GAP)
    local tex = splitter:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()
    tex:SetColorTexture(0.5, 0.5, 0.5, 0.25)
    local hl = splitter:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 0.82, 0, 0.5)
    splitter:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" then self:SetScript("OnUpdate", onSplitterUpdate) end
    end)
    splitter:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
end

-- Esquina para redimensionar (dibujada con líneas: la textura del juego no está verificada).
local function createResizeGrip()
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip:SetFrameLevel(frame:GetFrameLevel() + 10)
    for _, o in ipairs({ 5, 9, 13 }) do
        local line = grip:CreateLine(nil, "OVERLAY")
        line:SetThickness(1.5)
        line:SetColorTexture(0.8, 0.8, 0.8, 0.8)
        line:SetStartPoint("BOTTOMRIGHT", grip, -o, 2)
        line:SetEndPoint("BOTTOMRIGHT", grip, -2, o)
    end
    grip:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" and not InCombatLockdown() then frame:StartSizing("BOTTOMRIGHT") end
    end)
    grip:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        savePosition()
    end)
end

local function createButton(parent, text, width)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    return b
end

local function createTab(parent, name, text, anchor)
    local tab = CreateFrame("Button", nil, parent, "BackdropTemplate")
    tab:SetSize(100, 24)
    if anchor then tab:SetPoint("LEFT", anchor, "RIGHT", 4, 0) end
    tab:SetBackdrop(BACKDROP)
    tab:RegisterForClicks("LeftButtonUp")
    tab:SetScript("OnClick", function() MainFrame:SetTab(name) end)
    local label = newText(tab, "GameFontNormal")
    label:SetPoint("CENTER")
    label:SetText(text)
    tabButtons[name] = tab
    return tab
end

--- Panel con fondo oscuro y borde (BackdropTemplate).
local function createPanel(parent)
    local p = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    p:SetBackdrop(BACKDROP)
    p:SetBackdropColor(0, 0, 0, 0.45)
    p:SetBackdropBorderColor(0.4, 0.4, 0.4)
    return p
end

function MainFrame:Create()
    if frame then return end
    frame = CreateFrame("Frame", "QuestPrereqFrame", UIParent, "BasicFrameTemplateWithInset")
    local w = ns.db.window
    frame:SetSize(math.max(MIN_W, w.width or 840), math.max(MIN_H, w.height or 540))
    frame:SetResizable(true)
    frame:SetResizeBounds(MIN_W, MIN_H, MAX_W, MAX_H)
    frame:SetPoint(w.point or "CENTER", UIParent, w.point or "CENTER", w.x or 0, w.y or 0)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(f) f:StopMovingOrSizing(); savePosition() end)
    frame:SetFrameStrata("DIALOG")
    frame:Hide()
    tinsert(UISpecialFrames, "QuestPrereqFrame") -- cerrar con Escape
    frame.TitleText:SetText("QuestPrereq")

    -- Iconos: atlas del juego si existen (C_Texture.GetAtlasInfo devuelve nil si no).
    if C_Texture and C_Texture.GetAtlasInfo then
        local chosen = ns.Output.UseAtlasIcons(function(atlas) return C_Texture.GetAtlasInfo(atlas) ~= nil end)
        ns:Debug("Iconos: hecha=%s no=%s disponible=%s en curso=%s", tostring(chosen.done), tostring(chosen.blocked),
            tostring(chosen.available), tostring(chosen.active))
    end

    ---------------- Panel izquierdo ----------------
    local left = createPanel(frame)
    left:SetPoint("TOPLEFT", MARGIN, -TOP)
    left:SetPoint("BOTTOMLEFT", MARGIN, MARGIN)
    leftPanel = left

    editBox = CreateFrame("EditBox", nil, left, "InputBoxTemplate")
    editBox:SetHeight(22)
    editBox:SetPoint("TOPLEFT", 14, -8)
    editBox:SetPoint("TOPRIGHT", -84, -8)
    editBox:SetAutoFocus(false)
    editBox:SetScript("OnTextChanged", onTextChanged)
    editBox:SetScript("OnEnterPressed", function(box)
        if searchTimer then searchTimer:Cancel(); searchTimer = nil end
        box:ClearFocus()
        MainFrame:Search(box:GetText(), true)
    end)
    editBox:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    self.editBox = editBox

    styleButton = createButton(left, "", 70)
    styleButton:SetPoint("TOPRIGHT", -8, -8)
    styleButton:SetScript("OnClick", function() MainFrame:ToggleListStyle() end)

    unavailableButton = createButton(left, "", 100)
    unavailableButton:SetHeight(20)
    unavailableButton:SetPoint("TOPLEFT", 8, -34)
    unavailableButton:SetPoint("TOPRIGHT", -8, -34)
    unavailableButton:SetScript("OnClick", function() ns:ToggleUnavailable() end)

    listScroll = CreateFrame("ScrollFrame", nil, left, "UIPanelScrollFrameTemplate")
    listScroll:SetPoint("TOPLEFT", 6, -58)
    listScroll:SetPoint("BOTTOMRIGHT", -26, 6)
    listContent = CreateFrame("Frame", nil, listScroll)
    listContent:SetSize(leftW - 34, 1)
    listScroll:SetScrollChild(listContent)

    ---------------- Panel derecho ----------------
    local right = createPanel(frame)
    rightPanel = right

    backButton = createButton(right, "<", 28)
    backButton:SetPoint("TOPLEFT", 8, -8)
    backButton:SetScript("OnClick", function() MainFrame:Back() end)

    titleText = newText(right, "GameFontNormalLarge")
    titleText:SetPoint("LEFT", backButton, "RIGHT", 8, 0)
    titleText:SetPoint("RIGHT", right, "RIGHT", -90, 0)
    titleText:SetJustifyH("LEFT")
    titleText:SetWordWrap(false)

    linkButton = createButton(right, "Wowhead", 76)
    linkButton:SetPoint("TOPRIGHT", -8, -8)
    linkButton:SetScript("OnClick", function() if view then MainFrame:ShowLink(view.questId) end end)

    subtitleText = newText(right, "GameFontHighlightSmall")
    subtitleText:SetPoint("TOPLEFT", 44, -32)
    subtitleText:SetPoint("TOPRIGHT", -8, -32)
    subtitleText:SetJustifyH("LEFT")

    local tReqs = createTab(right, "reqs", L["TAB_REQS"])
    tReqs:SetPoint("TOPLEFT", 8, -50)
    local tTree = createTab(right, "tree", L["TAB_TREE"], tReqs)
    local tPlan = createTab(right, "plan", L["PLAN_BUTTON"], tTree)
    createTab(right, "info", L["TAB_INFO"], tPlan)

    -- Contenido: filas de texto
    rowScroll = CreateFrame("ScrollFrame", nil, right, "UIPanelScrollFrameTemplate")
    rowScroll:SetPoint("TOPLEFT", 6, -80)
    rowScroll:SetPoint("BOTTOMRIGHT", -26, 36)
    rowContent = CreateFrame("Frame", nil, rowScroll)
    rowContent:SetSize(rightW - 40, 1)
    rowScroll:SetScrollChild(rowContent)

    -- Contenido: ficha (pestaña)
    infoView = createDetailView(right)
    infoView.scroll:SetPoint("TOPLEFT", 6, -80)
    infoView.scroll:SetPoint("BOTTOMRIGHT", -26, 36)
    infoView.scroll:Hide()

    -- Contenido: diagrama (sin barras; se mueve arrastrando y con la rueda)
    treeScroll = CreateFrame("ScrollFrame", nil, right)
    treeScroll:SetPoint("TOPLEFT", 4, -80)
    treeScroll:SetPoint("BOTTOMRIGHT", -4, 36)
    treeContent = CreateFrame("Frame", nil, treeScroll)
    treeContent:SetSize(1, 1)
    treeScroll:SetScrollChild(treeContent)
    -- Lienzo escalado (zoom) dentro del hijo del scroll, que no se escala: la wiki no documenta cómo
    -- se comporta el rango del scroll con un hijo escalado, así que se evita.
    treeCanvas = CreateFrame("Frame", nil, treeContent)
    treeCanvas:SetPoint("TOPLEFT")
    treeCanvas:SetSize(1, 1)
    treeScroll:EnableMouseWheel(true)
    treeScroll:SetScript("OnMouseWheel", function(_, delta)
        if IsControlKeyDown() then
            MainFrame:SetZoom((view and view.zoom or 1) * (delta > 0 and ZOOM_STEP or 1 / ZOOM_STEP))
        else
            if view and view.panX then setPan(view.panX, view.panY + delta * 40) end
        end
    end)
    treeScroll:SetScript("OnMouseDown", function(sf, button)
        if button ~= "LeftButton" then return end
        local x, y = GetCursorPosition()
        if not (view and view.panX) then return end
        sf.drag = { x = x, y = y, px = view.panX, py = view.panY }
        sf:SetScript("OnUpdate", onTreeDragUpdate)
    end)
    treeScroll:SetScript("OnMouseUp", function(sf)
        sf:SetScript("OnUpdate", nil)
        sf.drag = nil
    end)
    treeScroll:Hide()

    treeHint = newText(right, "GameFontDisableSmall")
    treeHint:SetPoint("BOTTOMLEFT", 10, 14)
    treeHint:SetText(L["TREE_HINT"])

    -- Herramientas del árbol: zoom (derecha, en columna) y opciones (abajo a la derecha).
    treeTools = CreateFrame("Frame", nil, right)
    treeTools:SetAllPoints(treeScroll)
    treeTools:SetFrameLevel(treeScroll:GetFrameLevel() + 20)
    treeTools:EnableMouse(false)
    local zIn = createButton(treeTools, "+", 36)
    zIn:SetPoint("TOPRIGHT", -4, -4)
    zIn:SetScript("OnClick", function() MainFrame:SetZoom((view and view.zoom or 1) * ZOOM_STEP) end)
    local zOut = createButton(treeTools, "-", 36)
    zOut:SetPoint("TOP", zIn, "BOTTOM", 0, -2)
    zOut:SetScript("OnClick", function() MainFrame:SetZoom((view and view.zoom or 1) / ZOOM_STEP) end)
    local zOne = createButton(treeTools, "1:1", 36)
    zOne:SetPoint("TOP", zOut, "BOTTOM", 0, -2)
    zOne:SetScript("OnClick", function() MainFrame:SetZoom(1) end)
    local zFit = createButton(treeTools, "[ ]", 36)
    zFit:SetPoint("TOP", zOne, "BOTTOM", 0, -2)
    zFit:SetScript("OnClick", function()
        MainFrame:SetZoom(nil)
        MainFrame:CenterTree()
    end)
    zFit:SetScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_LEFT")
        GameTooltip:AddLine(L["TREE_FIT"])
        GameTooltip:Show()
    end)
    zFit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local zCenter = createButton(treeTools, "C", 36)
    zCenter:SetPoint("TOP", zFit, "BOTTOM", 0, -2)
    zCenter:SetScript("OnClick", function() MainFrame:CenterTree() end)
    zCenter:SetScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_LEFT")
        GameTooltip:AddLine(L["TREE_CENTER"])
        GameTooltip:Show()
    end)
    zCenter:SetScript("OnLeave", function() GameTooltip:Hide() end)
    treeTools.zoomText = newText(treeTools, "GameFontHighlightSmall")
    treeTools.zoomText:SetPoint("TOP", zCenter, "BOTTOM", 0, -4)
    treeTools.route = createButton(right, "", 150)
    treeTools.route:SetPoint("BOTTOMRIGHT", -8, 8)
    treeTools.route:SetScript("OnClick", function() toggleTreeOption("treeRoute") end)
    treeTools.variants = createButton(right, "", 180)
    treeTools.variants:SetPoint("RIGHT", treeTools.route, "LEFT", -4, 0)
    treeTools.variants:SetScript("OnClick", function() toggleTreeOption("treeAllVariants") end)
    treeTools.route:SetParent(treeTools)
    treeTools.variants:SetParent(treeTools)

    -- Herramientas de "¿Qué falta?" (abajo a la derecha): seguir la misión y agrupar por zona.
    planTools = CreateFrame("Frame", nil, right)
    planTools:SetAllPoints(rowScroll)
    planTools:EnableMouse(false)
    planTools.track = createButton(planTools, "", 130)
    planTools.track:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -8, 8)
    planTools.track:SetScript("OnClick", function() MainFrame:ToggleTrack() end)
    planTools.zone = createButton(planTools, "", 140)
    planTools.zone:SetPoint("RIGHT", planTools.track, "LEFT", -4, 0)
    planTools.zone:SetScript("OnClick", function() MainFrame:TogglePlanByZone() end)
    planTools:Hide()

    -- Panel lateral del árbol: ficha de la caja pulsada con el botón derecho (a la izquierda del zoom).
    sidePanel = CreateFrame("Frame", nil, right, "BackdropTemplate")
    sidePanel:SetPoint("TOPRIGHT", treeScroll, "TOPRIGHT", -44, -2)
    sidePanel:SetPoint("BOTTOMRIGHT", treeScroll, "BOTTOMRIGHT", -44, 2)
    sidePanel:SetWidth(SIDE_W)
    sidePanel:SetFrameLevel(treeScroll:GetFrameLevel() + 30)
    sidePanel:SetBackdrop(BACKDROP)
    sidePanel:SetBackdropColor(0.03, 0.03, 0.03, 0.97)
    sidePanel:SetBackdropBorderColor(1, 0.82, 0)
    sidePanel:EnableMouse(true) -- que los clics no lleguen al árbol de debajo
    local sideClose = createButton(sidePanel, "X", 24)
    sideClose:SetPoint("TOPRIGHT", -6, -6)
    sideClose:SetScript("OnClick", function() MainFrame:ShowDetail(nil) end)
    sidePanel.title = newText(sidePanel, "GameFontNormalLarge")
    sidePanel.title:SetPoint("TOPLEFT", 10, -10)
    sidePanel.title:SetPoint("RIGHT", sideClose, "LEFT", -4, 0)
    sidePanel.title:SetJustifyH("LEFT")
    sidePanel.title:SetWordWrap(false)
    local sideHint = newText(sidePanel, "GameFontDisable")
    sideHint:SetPoint("BOTTOMLEFT", 8, 6)
    sideHint:SetPoint("BOTTOMRIGHT", -8, 6)
    sideHint:SetJustifyH("LEFT")
    sideHint:SetText(L["DETAIL_CLOSE_HINT"])
    sideView = createDetailView(sidePanel)
    sideView.scroll:SetPoint("TOPLEFT", 6, -36)
    sideView.scroll:SetPoint("BOTTOMRIGHT", -26, 26)
    sidePanel:Hide()

    -- Cuadro para copiar la URL (WoW no deja escribir en el portapapeles: el usuario hace Ctrl+C).
    copyBox = CreateFrame("EditBox", nil, right, "InputBoxTemplate")
    copyBox:SetHeight(22)
    copyBox:SetPoint("BOTTOMLEFT", 14, 8)
    copyBox:SetPoint("BOTTOMRIGHT", -10, 8)
    copyBox:SetAutoFocus(false)
    copyBox:SetScript("OnEditFocusGained", function(box) box:HighlightText() end)
    copyBox:SetScript("OnTextChanged", function(box, userInput)
        if userInput and box.url then box:SetText(box.url); box:HighlightText() end -- solo lectura
    end)
    local function closeCopy(box) box:ClearFocus(); box:Hide() end
    copyBox:SetScript("OnEscapePressed", closeCopy)
    copyBox:SetScript("OnEnterPressed", closeCopy)
    copyBox:Hide()
    self.copyBox = copyBox

    -- QUEST_DATA_LOAD_RESULT / ITEM_DATA_LOAD_RESULT verificados en warcraft.wiki.gg
    frame:RegisterEvent("QUEST_DATA_LOAD_RESULT")
    frame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    frame:SetScript("OnEvent", onDataLoaded)

    createSplitter()
    createResizeGrip()
    frame:SetScript("OnSizeChanged", function()
        applyLayout()
        MainFrame:Render()
    end)
    applyLayout()
    self:Render()
end

function MainFrame:IsShown()
    return frame ~= nil and frame:IsShown()
end

function MainFrame:Toggle()
    if InCombatLockdown() then return ns:Print(L["IN_COMBAT"]) end
    if not frame then self:Create() end
    frame:SetShown(not frame:IsShown())
    if frame:IsShown() then editBox:SetFocus() end
end
