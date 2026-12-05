local ADDON_NAME, ns = ...
local L = ns.L

--[[
Ventana principal: dos paneles.

  Izquierda : buscador con autocompletado + lista de resultados (icono completada / pendiente).
  Derecha   : la misión elegida, con pestañas
                Ficha       → objetivos y recompensas (Output.DetailRows vía ns:DetailRows)
                Requisitos  → filas de Output.ToRows: lista de comprobación con barra de progreso
                ¿Qué falta? → filas de Output.PlanRows (clic en un paso → su Ficha)
                Árbol       → diagrama de cajas y líneas (disposición en UI/TreeLayout.lua, pura)
              En el Árbol, clic derecho en una caja abre su ficha en un panel lateral (sin tapar el árbol).
              y botones "<" (volver) y "Wowhead" (URL para copiar).

Al abrir una misión NO completada que tiene misiones previas se muestra directamente el Árbol.
Aspecto "oscuro moderno" (UI/Theme.lua: Theme.ui, Theme.Button, Theme.Input): marco propio con barra de título
(icono, nombre, engranaje y cerrar), cabecera fija de la misión (nombre, nivel y zona, etiqueta de estado de
Output.HeaderStatus y acciones Seguir / Waypoint / Wowhead) y pestañas subrayadas con el acento.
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
local TITLE_H = 32                                         -- barra de título
local MARGIN, GAP, TOP = 1, 9, TITLE_H + 1                 -- márgenes, hueco del separador, inicio de los paneles
local CONTENT_TOP = 122                                    -- panel derecho: cabecera + pestañas encima del contenido
local TAB_H = 28
local FONT_BUMP = 1                                        -- puntos de letra por encima de las del juego
local LIST_ROW_HEIGHT = 20
local INDENT = 14
local TOGGLE_SIZE = 14
local MIN_CHARS = 3
local CARD_H, CARD_GAP = 58, 4
local CHAIN_INDENT = 30        -- sangría de las misiones que cuelgan de la final de su cadena (lista)
local CHAIN_LINE, CHAIN_LINE_X = 2, 12   -- grosor y posición de las líneas acodadas
local TYPE_DELAY = 0.25
local WINDOW_RESULTS = 200     -- coincidencias que se listan en la ventana (el chat usa db.maxResults)
-- Diagrama
local NODE_W, NODE_H = 170, 42
local ANY_W, ANY_H = 64, 18
local COL_W, ROW_H = 190, 70
local TREE_PAD = 16
local MIN_ZOOM, MAX_ZOOM, ZOOM_STEP = 0.35, 2.0, 1.2
local FIT_MIN_ZOOM = 0.55     -- al abrir, "ajustar" no baja de aquí (por debajo no se lee)

-- Fondo liso con borde de 1 px (tarjetas, cajas del árbol, leyenda): UI/Theme.lua
local BACKDROP = ns.Theme.FLAT
local UI = ns.Theme.ui

-- Colores por estado de un nodo (fondo, borde y línea que sale de él): paleta común en UI/Theme.lua
local COLORS = ns.Theme.status

local frame, editBox, listScroll, listContent, unavailableButton
local leftPanel, rightPanel, splitter
local leftW, rightW = 280, 530 -- se recalculan en applyLayout()
local titleText, subtitleText, backButton, linkButton, copyBox
local statusPill, trackButton, wayButton, clearButton
local tabButtons = {}
local rowScroll, rowContent, treeScroll, treeContent, treeCanvas, treeHint, treeTools, planTools
local listPool, rowPool, nodePool, linePool, cardPool = {}, {}, {}, {}, {}
local styleButton
local searchTimer
local filterChips = {}                  -- filtros rápidos de la búsqueda (Output.MATCH_FILTERS)

-- Estado
local matchState = { kind = "hint" }   -- kind: "hint" | "message" | "matches"; cursor = elegido con el teclado
local view = nil                        -- { questId, result, expanded, plan, layout }
local currentTab = "reqs"               -- "reqs" | "tree" | "plan" | "info"
local infoView, sideView, sidePanel     -- ficha: pestaña y panel lateral del árbol
local DETAIL_ROW_H, ICON_SIZE, SIDE_W = 24, 24, 380
-- Ficha: puntos de letra sobre GameFontHighlight para el texto (títulos: GameFontNormalLarge; ver styleDetailLabel)
local DETAIL_FONT_BUMP = 2
local DETAIL_SECTION_GAP = 24         -- separación entre secciones de la ficha
local REWARD_ICON = 38                -- iconos de los objetos de recompensa (banda oscura)
local ROW_BUTTON = 22                 -- botones con icono de cada fila (Wowhead y waypoint), a la derecha
local ICON_WOWHEAD = "Interface\\Icons\\INV_Misc_Spyglass_03"   -- icono del juego (no el logo de Wowhead)
local ICON_WAYPOINT = "Interface\\Icons\\INV_Misc_Map_01"          -- respaldo si no está la chincheta
local ATLAS_WAYPOINT = "Waypoint-MapPin-ChatIcon"  -- chincheta de mapa del juego (la del waypoint)
local history = {}                       -- { {questId, tab}, ... } para el botón "<"
local appliedFontDelta = 0               -- tamaño de letra ya aplicado a los textos fijos (ApplyFontSize)
local scaledTitle                        -- fuente base del título del panel lateral
local setView                            -- se define más abajo (la usa también el clic del árbol)

--- FontString con la plantilla del juego y FONT_BUMP puntos más (GetFont/SetFont verificadas; sin
--- CreateFont, que obligaría a crear un global).
--- Se apuntan con su tamaño base para rehacerlos al cambiar el tamaño de letra (MainFrame:ApplyFontSize).
local scaledTexts = setmetatable({}, { __mode = "k" })
local function newText(parent, template, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY", template)
    local path, size, flags = fs:GetFont()
    if path and size then
        scaledTexts[fs] = { path, size + FONT_BUMP, flags or "" }
        fs:SetFont(path, size + FONT_BUMP + ns.Theme.FontDelta(), flags or "")
    end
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

    -- fondo de la fila elegida con las flechas del teclado
    b.cursorBg = b:CreateTexture(nil, "BACKGROUND")
    b.cursorBg:SetAllPoints()
    b.cursorBg:SetColorTexture(UI.accent[1], UI.accent[2], UI.accent[3], 0.16)
    b.cursorBg:Hide()

    -- franja de color del estado de la misión (solo filas de resultados)
    b.stripe = b:CreateTexture(nil, "ARTWORK")
    b.stripe:SetWidth(3)
    b.stripe:Hide()

    local label = newText(b, "GameFontHighlightSmall")
    label:SetHeight(height)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    b.label = label

    pool[i] = b
    return b
end

-- Estado de una misión (ns:QuestStatus) → colores de Theme.status (tarjetas y filas de resultados)
local CARD_COLORS = {
    done = COLORS.done, active = COLORS.inLog, available = COLORS.avail, blocked = COLORS.pending, unknown = COLORS.unknown,
}

local function fillTextRow(b, row, text, indent)
    b.data = row
    local x = 4 + (row.depth or 0) * (indent or INDENT)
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
    b.cursorBg:SetShown(row.cursor == true)
    local c = row.status and CARD_COLORS[row.status]
    if c then
        b.stripe:ClearAllPoints()
        b.stripe:SetPoint("TOPLEFT", b, "TOPLEFT", labelX, -3)
        b.stripe:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", labelX, 3)
        b.stripe:SetColorTexture(c.border[1], c.border[2], c.border[3], 1)
        b.stripe:Show()
        labelX = labelX + 8
    else
        b.stripe:Hide()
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
    if row and row.kind == "home" then return MainFrame:OpenQuest(row.questId, false) end
    if row and row.questId and row.kind ~= "header" then
        -- desde ¿Qué falta?, el paso se abre en su Ficha (qué hay que hacer y dónde)
        MainFrame:OpenQuest(row.questId, true, currentTab == "plan" and "info" or nil)
    end
end

--- Clic en la lista de resultados (izquierda): siempre al Árbol, sea cual sea la misión.
local function onListRowClick(self)
    local row = self.data
    if row and row.questId and row.kind ~= "header" then MainFrame:OpenQuest(row.questId, true, "tree") end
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
        -- estado de cada misión: una vez por búsqueda (se repinta a menudo)
        matchState.status = matchState.status or {}
        local memo = matchState.status
        local grouped = MainFrame:GetGroupedMatches()
        for i, e in ipairs(grouped) do
            local match = e.match
            memo[match.id] = memo[match.id] or ns:QuestStatus(match.id)
            rows[#rows + 1] = { kind = "match", depth = e.depth, questId = match.id, status = memo[match.id],
                                text = ns:MatchText(match, memo[match.id]), cursor = matchState.cursor == i,
                                completed = ns.PlayerState.IsQuestCompleted(match.id) }
        end
        if not grouped[1] then rows[2] = { kind = "header", depth = 0, text = L["FILTER_EMPTY"] } end
        return rows
    elseif matchState.kind == "message" then
        return { { kind = "header", depth = 0, text = matchState.text } }
    end
    return { { kind = "header", depth = 0, text = L["WINDOW_HINT"] } }
end

--- Resultados que deja el filtro rápido (ns.db.listFilter) y cuántos hay de cada filtro. Una vez por búsqueda.
function MainFrame:GetFilteredMatches()
    if matchState.kind ~= "matches" then return {}, nil end
    if not matchState.filtered then
        matchState.status = matchState.status or {}
        local memo = matchState.status
        local function statusOf(id)
            memo[id] = memo[id] or ns:QuestStatus(id)
            return memo[id]
        end
        matchState.filtered, matchState.counts = ns.Output.FilterMatches(matchState.matches, statusOf, ns.db.listFilter)
    end
    return matchState.filtered, matchState.counts
end

--- Resultados agrupados por línea de misiones ({match, depth}); una vez por búsqueda (y filtro).
function MainFrame:GetGroupedMatches()
    if matchState.kind ~= "matches" then return {} end
    matchState.grouped = matchState.grouped or ns:GroupMatches((self:GetFilteredMatches()))
    return matchState.grouped
end

--- Cambia el filtro rápido de los resultados ("all"|"available"|"blocked"|"done").
function MainFrame:SetFilter(key)
    ns.db.listFilter = key
    matchState.filtered, matchState.grouped, matchState.cards, matchState.cursor = nil, nil, nil, nil
    if listScroll then listScroll:SetVerticalScroll(0) end
    self:Render()
end

--- Tarjetas de los resultados (también las usan los tests). Se calculan una vez por búsqueda.
function MainFrame:GetCards()
    if matchState.kind ~= "matches" then return {} end
    if not matchState.cards then
        local cards, memo = {}, {}
        for _, e in ipairs(self:GetGroupedMatches()) do
            local m = e.match
            local c = ns:CardFor(m.id, memo)
            if c then
                c.depth = e.depth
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

local function onCardClick(self)
    if self.questId then MainFrame:OpenQuest(self.questId, true, "tree") end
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
    hl:SetColorTexture(unpack(ns.Theme.colors.highlight))
    card.stripe = card:CreateTexture(nil, "ARTWORK")   -- franja del color del estado
    card.stripe:SetPoint("TOPLEFT", 1, -1)
    card.stripe:SetPoint("BOTTOMLEFT", 1, 1)
    card.stripe:SetWidth(3)
    card.title = newText(card, "GameFontNormal")
    card.title:SetPoint("TOPLEFT", 12, -7)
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

--- Líneas acodadas de la lista: unen cada misión que cuelga (depth 1) con la final de su cadena.
--- entries = { {top, height, depth}, ... } en coordenadas de listContent (top hacia abajo, en positivo).
local elbowPool = {}
local function elbowTexture(i)
    local t = elbowPool[i]
    if not t then
        t = listContent:CreateTexture(nil, "BACKGROUND")
        elbowPool[i] = t
    end
    local c = ns.Theme.colors.chainLine
    t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    return t
end

local function drawElbows(entries, lineX, childX)
    local n = 0
    for i, e in ipairs(entries) do
        local prev = entries[i - 1]
        if e.depth == 1 and prev then
            local fromY = prev.top + (prev.depth == 1 and prev.height / 2 or prev.height)
            local midY = e.top + e.height / 2
            n = n + 1
            local v = elbowTexture(n)
            v:ClearAllPoints()
            v:SetPoint("TOPLEFT", listContent, "TOPLEFT", lineX, -fromY)
            v:SetSize(CHAIN_LINE, math.max(1, midY - fromY + CHAIN_LINE / 2))
            v:Show()
            n = n + 1
            local hz = elbowTexture(n)
            hz:ClearAllPoints()
            hz:SetPoint("TOPLEFT", listContent, "TOPLEFT", lineX, -(midY - CHAIN_LINE / 2))
            hz:SetSize(math.max(1, childX - lineX - 2), CHAIN_LINE)
            hz:Show()
            -- punto donde la línea llega a la misión (acento sin transparencia)
            n = n + 1
            local dot = elbowTexture(n)
            dot:ClearAllPoints()
            dot:SetPoint("TOPLEFT", listContent, "TOPLEFT", childX - 6, -(midY - 3))
            dot:SetSize(6, 6)
            dot:SetColorTexture(UI.accent[1], UI.accent[2], UI.accent[3], 1)
            dot:Show()
        end
    end
    for i = n + 1, #elbowPool do elbowPool[i]:Hide() end
end

local function renderCards(rows)
    -- cabecera (nº de resultados o mensaje) como primera fila de texto
    local header = listPool[1] or createTextRow(listContent, listPool, 1, LIST_ROW_HEIGHT, onListRowClick, false)
    fillTextRow(header, rows[1], rows[1].text)
    for i = 2, #listPool do listPool[i]:Hide() end
    local cards = MainFrame:GetCards()
    local y = LIST_ROW_HEIGHT + 2
    local entries = {}
    for i, c in ipairs(cards) do
        local card = getCard(i)
        card.questId = c.id
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", listContent, "TOPLEFT", (c.depth or 0) * CHAIN_INDENT, -y)
        entries[i] = { top = y, height = CARD_H, depth = c.depth or 0 }
        card:SetPoint("TOPRIGHT", listContent, "TOPRIGHT", 0, -y)
        card:SetBackdrop(BACKDROP)
        local col = CARD_COLORS[c.status] or COLORS.unknown
        card.stripe:SetColorTexture(col.border[1], col.border[2], col.border[3], 1)
        if matchState.cursor == i then          -- elegida con las flechas: borde del acento
            card:SetBackdropColor(UI.borderStrong[1], UI.borderStrong[2], UI.borderStrong[3], 0.4)
            card:SetBackdropBorderColor(UI.accent[1], UI.accent[2], UI.accent[3], 1)
        elseif view and view.questId == c.id then   -- la que se está viendo: más clara y con borde blanco
            card:SetBackdropColor(UI.borderStrong[1], UI.borderStrong[2], UI.borderStrong[3], 0.55)
            card:SetBackdropBorderColor(unpack(ns.Theme.colors.selected))
        else
            card:SetBackdropColor(unpack(UI.titleBar))
            card:SetBackdropBorderColor(unpack(UI.border))
        end
        card.title:SetText(c.title)
        card.level:SetText(c.levelText)
        card.meta:SetText(c.metaText)
        card:Show()
        y = y + CARD_H + CARD_GAP
    end
    for i = #cards + 1, #cardPool do cardPool[i]:Hide() end
    drawElbows(entries, CHAIN_LINE_X, CHAIN_INDENT)
    listContent:SetHeight(math.max(1, y))
end

local function renderList()
    local rows = MainFrame:GetMatchRows()
    if ns.db.listStyle == "cards" and matchState.kind == "matches" then
        renderCards(rows)
    else
        local entries = {}
        for i, row in ipairs(rows) do
            local b = listPool[i] or createTextRow(listContent, listPool, i, LIST_ROW_HEIGHT, onListRowClick, false)
            fillTextRow(b, row, row.text, CHAIN_INDENT)
            entries[i] = { top = (i - 1) * LIST_ROW_HEIGHT, height = LIST_ROW_HEIGHT, depth = row.depth or 0 }
        end
        drawElbows(entries, CHAIN_LINE_X + 4, CHAIN_INDENT + 4)
        for i = #rows + 1, #listPool do listPool[i]:Hide() end
        for _, card in ipairs(cardPool) do card:Hide() end
        listContent:SetHeight(math.max(1, #rows * LIST_ROW_HEIGHT))
    end
    -- filtros rápidos: el elegido resaltado y, con resultados, cuántos hay de cada uno
    local _, counts = MainFrame:GetFilteredMatches()
    local current = ns.db.listFilter or "all"
    local x = 0
    for _, chip in ipairs(filterChips) do
        local n = counts and counts[chip.key]
        local text = chip.key == "all" and L["FILTER_ALL"] or ns.Output.StatusIcon(chip.status)
        chip:SetText(n and (text .. " " .. n) or text)
        chip:SetWidth(math.floor((chip.label:GetStringWidth() or 30) + 16))
        ns.Theme.StyleButton(chip, chip.key == current and "chipOn" or "chip")
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", chip:GetParent(), "TOPLEFT", 10 + x, -40)
        x = x + chip:GetWidth() + 4
    end
    styleButton:SetText(ns.db.listStyle == "cards" and L["LIST_COMPACT"] or L["LIST_CARDS"])
    if ns.db.showUnavailable then
        unavailableButton:SetText(L["HIDE_UNAVAILABLE"])
    else
        local hidden = matchState.matches and matchState.matches.hidden or 0
        unavailableButton:SetText(L["SHOW_UNAVAILABLE"]:format(hidden))
    end
end

--- Botón de fila (Wowhead, waypoint): icono del juego en gris y medio transparente para que no compita con el
--- texto; al pasar el ratón recupera el color y se ilumina el fondo. Sin borde (tema plano).
--- atlas (opcional): se usa en vez de `texture` si existe en este cliente.
--- TextureBase:SetDesaturated y Region:SetAlpha verificadas en warcraft.wiki.gg (SetDesaturated figura en Forever).
local function iconButton(parent, texture, tooltip, onClick, atlas)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(ROW_BUTTON, ROW_BUTTON)
    local hover = btn:CreateTexture(nil, "BACKGROUND")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.08)
    hover:Hide()
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 3, -3)
    icon:SetPoint("BOTTOMRIGHT", -3, 3)
    if atlas and ns.Theme.HasAtlas(atlas) then
        icon:SetAtlas(atlas)
    else
        icon:SetTexture(texture)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)   -- sin el borde del icono
    end
    local function rest()
        icon:SetDesaturated(true)
        icon:SetAlpha(0.45)
        hover:Hide()
    end
    rest()
    btn.icon = icon
    btn:SetScript("OnClick", onClick)
    btn:SetScript("OnEnter", function(self)
        icon:SetDesaturated(false)
        icon:SetAlpha(1)
        hover:Show()
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(tooltip)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        rest()
        GameTooltip:Hide()
    end)
    return btn
end

--- Punto de waypoint de una fila de la ficha (quien da/recoge la misión, objetivo, objeto que se suelta), o nil.
local function rowWaypoint(row)
    if not row then return nil end
    if row.starter and row.starter.kind ~= "item" and ns:WaypointTarget(row.starter) then return row.starter end
    return ns:WaypointForLink(row.link)
end

---------------------------------------------------------------------------
-- Panel derecho: pestañas de texto
---------------------------------------------------------------------------
--- Filas de la pestaña de texto actual (Requisitos o ¿Qué falta?). También las usan los tests.
--- La primera es la cabecera (nombre de la misión: la ventana no la pinta, ya sale arriba); detrás va una fila
--- de progreso (requisitos cumplidos o pasos hechos) si hay algo que contar.
function MainFrame:GetRows()
    local O = ns.Output
    if not view then   -- pantalla de inicio
        local tracked = {}
        for i, e in ipairs(ns:GetTracked()) do tracked[i] = e.questId end
        local provider = ns.Provider.GetActive()
        return O.HomeRows(tracked, ns.db.recent or {}, function(id)
            return provider and provider:GetQuestName(id), ns:QuestStatus(id)
        end)
    end
    if currentTab == "plan" then
        view.plan = view.plan or ns:BuildPlan(view.result)
        local rows = O.PlanRows(view.result, view.plan,
            { byZone = ns.db.planByZone == true, tracking = ns:IsTracking(view.questId) })
        local hasSteps = false
        for _, r in ipairs(rows) do if r.kind == "step" then hasSteps = true end end
        if not hasSteps then return rows end
        local done, total = ns.Plan.Progress(view.plan)
        return O.WithProgress(rows, done, total, L["PLAN_PROGRESS"])
    end
    local met, total = O.ReqProgress(view.result)
    return O.WithProgress(O.ToRows(view.result, view.expanded), met, total, L["REQS_PROGRESS"])
end

-- Requisitos / ¿Qué falta?: filas de altura variable sobre la superficie oscura. Requisitos es una lista de
-- comprobación (casilla de color por fila: cumplido / no / sin datos) con una barra de progreso arriba;
-- ¿Qué falta? numera los pasos en insignias unidas por una línea (verde lo ya hecho, dorado el siguiente).
local RIGHT_INDENT, RIGHT_ROW_H, RIGHT_TOGGLE = 24, 24, 16
local RIGHT_TEXT_BUMP, RIGHT_SUB_BUMP, RIGHT_HEAD_BUMP = 2, 1, 4
local STEP_GAP = 10          -- aire entre pasos de ¿Qué falta? (cada paso con sus líneas forma un bloque)
local SECTION_KINDS = { group = true, zone = true }
local VERDICT_COLOR = { [true] = "done", [false] = "pending" }
local STEP_COLOR = { done = "done", available = "avail", active = "inLog", blocked = "pending", unknown = "unknown" }
local CHECK_BOX, STEP_BADGE = 18, 22
local PROGRESS_H, BAR_H = 46, 6
local DONE_TEXT = "|cff808080%s|r"
local PLUS_TEXTURE = "Interface\\Buttons\\UI-PlusButton-Up"
local MINUS_TEXTURE = "Interface\\Buttons\\UI-MinusButton-Up"

--- Colores (Theme.status) de la casilla de un requisito según su estado true/false/nil.
local function boxColors(state)
    if state == true then return COLORS.done end
    if state == false then return COLORS.pending end
    return COLORS.unknown
end

--- Enlace de Wowhead de una fila de Requisitos/¿Qué falta?: quien da la misión, o la misión.
local function rightRowLink(row)
    if row.starter then return { kind = row.starter.kind, id = row.starter.id } end
    if row.questId and row.kind ~= "header" then return { kind = "quest", id = row.questId } end
    return nil
end

local function getRightRow(i)
    local b = rowPool[i]
    if b then return b end
    local T = ns.Theme
    b = CreateFrame("Button", nil, rowContent)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", onRowClick)
    b:SetScript("OnEnter", onStarterEnter)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.highlight = b:CreateTexture(nil, "HIGHLIGHT")
    b.highlight:SetAllPoints()
    b.highlight:SetColorTexture(unpack(T.colors.highlight))
    b.pill = b:CreateTexture(nil, "BACKGROUND")      -- fondo del veredicto
    b.pill:Hide()
    b.rule = b:CreateTexture(nil, "ARTWORK")         -- raya bajo los títulos de sección
    b.rule:SetHeight(1)
    b.rule:Hide()
    -- casilla de requisito: cuadro de color con una marca, una X o "?"
    b.box = CreateFrame("Frame", nil, b, "BackdropTemplate")
    b.box:SetSize(CHECK_BOX, CHECK_BOX)
    b.box.check = T.DrawCheck(b.box, 12, UI.text)
    b.box.cross = T.DrawCross(b.box, 8, UI.text, 2)
    b.box.unknown = b.box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.box.unknown:SetPoint("CENTER", 0, 0)
    b.box.unknown:SetText("?")
    b.box:Hide()
    -- insignia de paso: número (o marca si está hecho)
    b.badge = CreateFrame("Frame", nil, b, "BackdropTemplate")
    b.badge:SetSize(STEP_BADGE, STEP_BADGE)
    b.badge.num = newText(b.badge, "GameFontHighlightSmall")
    b.badge.num:SetPoint("CENTER", 0, 0)
    b.badge.num:SetShadowOffset(0, 0)
    b.badge.check = T.DrawCheck(b.badge, 13, UI.text)
    b.badge:Hide()
    -- barra de progreso
    b.bar = b:CreateTexture(nil, "ARTWORK")
    b.bar:SetColorTexture(unpack(UI.border))
    b.bar:Hide()
    b.barFill = b:CreateTexture(nil, "OVERLAY")
    b.barFill:Hide()
    local toggle = CreateFrame("Button", nil, b)
    toggle:SetSize(RIGHT_TOGGLE, RIGHT_TOGGLE)
    toggle:RegisterForClicks("LeftButtonUp")
    toggle:SetScript("OnClick", function(self)
        local row = self:GetParent().data
        if not (row and row.collapsible and view) then return end
        view.expanded[row.key] = not row.expanded
        MainFrame:Render()
    end)
    toggle:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")
    b.toggle = toggle
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.fontPath, b.fontSize, b.fontFlags = b.label:GetFont()
    b.label:SetJustifyH("LEFT")
    b.label:SetJustifyV("TOP")
    b.label:SetWordWrap(true)
    b.wowhead = iconButton(b, ICON_WOWHEAD, L["DETAIL_WOWHEAD"], function(self)
        local link = self:GetParent().rowLink
        if link then MainFrame:ShowURL(ns.Output.WowheadURL(link.id, link.kind)) end
    end)
    b.way = iconButton(b, ICON_WAYPOINT, L["WAY_BUTTON"], function(self)
        local s = self:GetParent().wayPoint
        if s then ns:GoTo({ s }) end
    end, ATLAS_WAYPOINT)
    rowPool[i] = b
    return b
end

--- ¿Fila de detalle bajo un paso de ¿Qué falta? (quién la da, qué le falta)? Va más pequeña y atenuada.
local function isSubRow(row)
    return currentTab == "plan" and (row.depth or 0) >= 2
end

local function styleRightLabel(b, row)
    local T = ns.Theme
    local size = b.fontSize or 12
    if SECTION_KINDS[row.kind] then
        T.SetFont(b.label, "title", 0, b.fontPath, size + RIGHT_HEAD_BUMP, b.fontFlags)
        T.SetColor(b.label, "bandTitle")
    else
        local sub = isSubRow(row)
        if b.fontPath then
            b.label:SetFont(b.fontPath, size + (sub and RIGHT_SUB_BUMP or RIGHT_TEXT_BUMP) + T.FontDelta(),
                b.fontFlags or "")
        end
        T.SetColor(b.label, (row.kind == "progress" or sub) and "note" or "bandText")
    end
    b.label:SetSpacing(2)
    b.label:SetShadowOffset(0, 0)
end

--- Casilla de un requisito (Requisitos) junto al texto.
local function paintCheckBox(b, row, x, h)
    local T = ns.Theme
    local c = boxColors(row.state)
    b.box:ClearAllPoints()
    b.box:SetPoint("TOPLEFT", b, "TOPLEFT", x, -math.floor((h - CHECK_BOX) / 2))
    T.Flat(b.box, c.bg, c.border)
    T.PaintLines(b.box.check, c.border, row.state == true)
    T.PaintLines(b.box.cross, c.border, row.state == false)
    b.box.unknown:SetShown(row.state == nil)
    b.box.unknown:SetTextColor(c.border[1], c.border[2], c.border[3])
    b.box:Show()
end

--- Insignia de un paso (¿Qué falta?): hecho = marca verde, siguiente = dorado, resto = color de su estado.
--- Devuelve la y de su borde de arriba dentro de la fila.
local function paintStepBadge(b, row, x, h)
    local T = ns.Theme
    local top = math.floor((h - STEP_BADGE) / 2)
    b.badge:ClearAllPoints()
    b.badge:SetPoint("TOPLEFT", b, "TOPLEFT", x, -top)
    local st = row.stepState
    if st == "next" then
        T.Flat(b.badge, UI.accent, UI.accent)
        b.badge.num:SetTextColor(UI.accentText[1], UI.accentText[2], UI.accentText[3])
    else
        local c = COLORS[STEP_COLOR[st] or "unknown"]
        T.Flat(b.badge, c.bg, c.border)
        b.badge.num:SetTextColor(UI.text[1], UI.text[2], UI.text[3])
    end
    T.PaintLines(b.badge.check, COLORS.done.border, st == "done")
    b.badge.num:SetText(st == "done" and "" or tostring(row.num))
    b.badge:Show()
    return top
end

--- Barra de progreso bajo el texto de la fila "progress".
local function paintProgress(b, row, x, width)
    local barW = math.max(20, width - x - 12)
    local frac = (row.total and row.total > 0) and math.min(1, row.done / row.total) or 0
    b.bar:ClearAllPoints()
    b.bar:SetPoint("TOPLEFT", b, "TOPLEFT", x, -(PROGRESS_H - BAR_H - 10))
    b.bar:SetSize(barW, BAR_H)
    b.bar:Show()
    local c = frac >= 1 and COLORS.done.border or UI.accent
    b.barFill:ClearAllPoints()
    b.barFill:SetPoint("TOPLEFT", b.bar, "TOPLEFT", 0, 0)
    b.barFill:SetSize(math.max(1, barW * frac), BAR_H)
    b.barFill:SetColorTexture(c[1], c[2], c[3], 1)
    b.barFill:SetShown(frac > 0)
end

-- Línea que une las insignias de los pasos (texturas de rowContent)
local timelinePool = {}
local function timelineSegment(i, x, fromY, toY, done)
    local t = timelinePool[i]
    if not t then
        t = rowContent:CreateTexture(nil, "BACKGROUND")
        timelinePool[i] = t
    end
    local c = done and COLORS.done.border or UI.borderStrong
    t:SetColorTexture(c[1], c[2], c[3], done and 0.7 or 1)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", rowContent, "TOPLEFT", x - 1, -fromY)
    t:SetSize(2, math.max(1, toY - fromY))
    t:Show()
end

local function renderRows()
    local rows = MainFrame:GetRows()
    local NO_ICON = ns.Output.NO_ICON
    local width = math.max(200, rightW - 40)
    rowContent:SetWidth(width)
    local y = 0
    local segments, prevStep = 0, nil
    for i, row in ipairs(rows) do
        local b = getRightRow(i)
        b.data = row
        if row.kind == "header" then
            b:Hide()   -- el nombre de la misión ya está en la cabecera de la ventana
        else
            local section = SECTION_KINDS[row.kind]
            if section then prevStep = nil end   -- la línea de pasos no cruza los títulos (zonas)
            if (section or row.kind == "verdict") and y > 0 then y = y + 12 end
            if row.kind == "step" and prevStep then y = y + STEP_GAP end
            styleRightLabel(b, row)
            local x = 6 + (row.depth or 0) * RIGHT_INDENT
            -- [+]/[-] con los botones del juego
            b.toggle:ClearAllPoints()
            if row.collapsible then
                b.toggle:SetNormalTexture(row.expanded and MINUS_TEXTURE or PLUS_TEXTURE)
                b.toggle:Show()
            else
                b.toggle:Hide()
            end
            local markX = x + RIGHT_TOGGLE + 4
            local isStep = row.kind == "step" and row.num ~= nil
            local hasBox = not isStep and row.state ~= NO_ICON and row.kind ~= "verdict" and row.kind ~= "progress"
            local markW = (isStep and STEP_BADGE) or (hasBox and CHECK_BOX) or 0
            local labelX = markW > 0 and (markX + markW + 8) or markX
            -- botones: Wowhead (misión o quien la da) y waypoint (quien la da)
            -- (false y no nil: un campo nil de un marco no debe depender de lo que devuelva su metatabla)
            b.rowLink = rightRowLink(row) or false
            b.wayPoint = false
            if b.rowLink then
                b.wayPoint = (row.starter and rowWaypoint(row)) or ns:WaypointForLink(b.rowLink) or false
            end
            local buttons = (b.rowLink and 1 or 0) + (b.wayPoint and 1 or 0)
            local buttonsW = buttons * (ROW_BUTTON + 4)
            local maxW = math.max(60, width - labelX - buttonsW - 16)
            b.label:SetWidth(maxW)
            local text
            if isStep then
                text = row.done and DONE_TEXT:format(row.plain) or row.plain
            elseif row.kind == "starter" and row.starter then
                text = ns.Output.DescribeStarter(row.starter, true)   -- sin coordenadas: botón del waypoint
            elseif hasBox then
                text = row.text           -- el estado lo dice la casilla
            else
                text = row.text and ns.Output.RowText(row) or ""
            end
            b.label:SetText(text or "")
            local textH = b.label:GetStringHeight() or 0
            local textW = math.min(b.label:GetStringWidth() or maxW, maxW)
            local h = math.max(isSubRow(row) and 22 or RIGHT_ROW_H, textH + 10, buttons > 0 and (ROW_BUTTON + 2) or 0,
                markW + 6)
            if row.kind == "progress" then h = PROGRESS_H end
            local top = row.kind == "progress" and 6 or math.floor((h - textH) / 2)
            b.label:ClearAllPoints()
            b.label:SetPoint("TOPLEFT", b, "TOPLEFT", labelX, -top)
            b.toggle:SetPoint("TOPLEFT", b, "TOPLEFT", x, -math.floor((h - RIGHT_TOGGLE) / 2))
            -- botones en una columna a la derecha
            local bx, by = width - buttonsW, -math.floor((h - ROW_BUTTON) / 2)
            b.wowhead:ClearAllPoints()
            b.wowhead:SetPoint("TOPLEFT", b, "TOPLEFT", bx, by)
            b.wowhead:SetShown(b.rowLink and true or false)
            if b.rowLink then bx = bx + ROW_BUTTON + 4 end
            b.way:ClearAllPoints()
            b.way:SetPoint("TOPLEFT", b, "TOPLEFT", bx, by)
            b.way:SetShown(b.wayPoint and true or false)
            -- casilla, insignia y barra
            b.box:Hide()
            b.badge:Hide()
            if hasBox then paintCheckBox(b, row, markX, h) end
            if isStep then
                local badgeTop = y + paintStepBadge(b, row, markX, h)
                local cx = markX + STEP_BADGE / 2
                if prevStep then
                    segments = segments + 1
                    timelineSegment(segments, cx, prevStep.bottom, badgeTop, prevStep.done)
                end
                prevStep = { bottom = badgeTop + STEP_BADGE, done = row.stepState == "done" }
            end
            if row.kind == "progress" then
                paintProgress(b, row, markX, width)
            else
                b.bar:Hide()
                b.barFill:Hide()
            end
            -- veredicto: píldora del color del estado
            if row.kind == "verdict" then
                local c = ns.Theme.status[VERDICT_COLOR[row.state] or "inLog"]
                b.pill:ClearAllPoints()
                b.pill:SetPoint("TOPLEFT", b, "TOPLEFT", labelX - 8, -2)
                b.pill:SetPoint("BOTTOMRIGHT", b, "BOTTOMLEFT", labelX + textW + 10, 2)
                b.pill:SetColorTexture(c.bg[1], c.bg[2], c.bg[3], 0.9)
                b.pill:Show()
            else
                b.pill:Hide()
            end
            -- títulos de sección: raya debajo
            if section then
                b.rule:ClearAllPoints()
                b.rule:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", labelX, 1)
                b.rule:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -4, 1)
                b.rule:SetColorTexture(unpack(UI.border))
                b.rule:Show()
            else
                b.rule:Hide()
            end
            local clickable = (row.questId and row.kind ~= "header") or hasWaypoint(row)
            b.highlight:SetShown(clickable and true or false)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", rowContent, "TOPLEFT", 0, -y)
            b:SetSize(width, h)
            b:Show()
            y = y + h
        end
    end
    for i = #rows + 1, #rowPool do rowPool[i]:Hide() end
    for i = segments + 1, #timelinePool do timelinePool[i]:Hide() end
    rowContent:SetHeight(math.max(1, y + 8))
end

---------------------------------------------------------------------------
-- Ficha (objetivos y recompensas): pestaña "Ficha" y panel lateral del árbol
---------------------------------------------------------------------------
--- Ficha en un scroll: { scroll, content, pool }. Filas de altura variable (el texto se parte).
--- withBackground: pone la superficie lisa detrás del scroll (la pestaña; el panel lateral lleva la suya).
local function createDetailView(parent, withBackground)
    local T = ns.Theme
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    if withBackground then
        local bg = scroll:CreateTexture(nil, "BACKGROUND")
        bg:SetPoint("TOPLEFT", scroll, "TOPLEFT", -5, 3)
        bg:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", 25, -4)
        bg:SetColorTexture(unpack(T.colors.detailBg))
    end
    -- banda de recompensas, un poco más clara, con una raya del acento arriba (se coloca al pintar)
    local band = content:CreateTexture(nil, "BACKGROUND")
    band:SetColorTexture(unpack(T.colors.band))
    local bandTop = content:CreateTexture(nil, "BORDER")
    bandTop:SetColorTexture(UI.accent[1], UI.accent[2], UI.accent[3], 0.6)
    bandTop:SetHeight(1)
    band:Hide()
    bandTop:Hide()
    return { scroll = scroll, content = content, pool = {}, band = band, bandTop = bandTop }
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
    -- resaltado de las filas con botones (para ver a qué fila pertenecen) y raya bajo los títulos
    b.highlight = b:CreateTexture(nil, "HIGHLIGHT")
    b.highlight:SetAllPoints()
    b.highlight:SetColorTexture(1, 1, 1, 0.04)
    b.rule = b:CreateTexture(nil, "ARTWORK")
    b.rule:SetHeight(1)
    b.rule:SetColorTexture(unpack(UI.border))
    b.rule:Hide()
    -- fondo del nombre de un objeto de recompensa (liso, a la altura del icono)
    b.nameFrame = b:CreateTexture(nil, "BACKGROUND")
    b.nameFrame:SetColorTexture(1, 1, 1, 0.05)
    b.nameFrame:Hide()
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.fontPath, b.fontSize, b.fontFlags = b.label:GetFont()
    b.label:SetJustifyH("LEFT")
    b.label:SetJustifyV("TOP")
    b.label:SetWordWrap(true)
    b.wowhead = iconButton(b, ICON_WOWHEAD, L["DETAIL_WOWHEAD"], function(self)
        local row = self:GetParent().data
        if row and row.link then MainFrame:ShowURL(ns.Output.WowheadURL(row.link.id, row.link.kind)) end
    end)
    b.way = iconButton(b, ICON_WAYPOINT, L["WAY_BUTTON"], function(self)
        local s = self:GetParent().wayPoint
        if s then ns:GoTo({ s }) end
    end, ATLAS_WAYPOINT)
    dv.pool[i] = b
    return b
end

--- Fuente y color de una fila de la ficha (UI/Theme.lua). Títulos de sección en el acento; subtítulos
--- ("Se consigue de:") pequeños y atenuados; el texto largo de los objetivos con más interlineado. Sin sombra.
--- FontString:SetSpacing verificada en warcraft.wiki.gg.
local function styleDetailLabel(b, row, inBand)
    local T = ns.Theme
    local size = b.fontSize or 12
    if row.kind == "header" then
        T.SetFont(b.label, inBand and "band" or "title", 0, b.fontPath, size + 4, b.fontFlags)
        T.SetColor(b.label, "bandTitle")
    elseif row.kind == "label" then
        T.SetFont(b.label, "text", 0, b.fontPath, size, b.fontFlags)
        T.SetColor(b.label, "note")
    else
        T.SetFont(b.label, "text", DETAIL_FONT_BUMP, b.fontPath, size, b.fontFlags)
        if row.kind == "note" then
            T.SetColor(b.label, "note")
        elseif row.kind == "text" then
            T.SetColor(b.label, "text")
        else
            T.SetColor(b.label, "bandText")
        end
    end
    b.label:SetSpacing(row.kind == "text" and 4 or 2)
    b.label:SetShadowOffset(0, 0)
end

--- Pinta las filas de una ficha. width = anchura útil del contenido.
--- Desde la cabecera con section = "rewards" hasta el final va sobre la banda oscura, pegada abajo si sobra
--- sitio (como en el libro de misiones).
local function renderDetail(dv, rows, width)
    dv.content:SetWidth(width)
    local y = 0
    local inBand, bandIndex, bandY = false, nil, nil
    local placed = {}
    for i, row in ipairs(rows) do
        local b = getDetailRow(dv, i)
        b.data = row
        if row.kind == "header" and i > 1 then y = y + DETAIL_SECTION_GAP end
        if row.kind == "header" and row.section == "rewards" then
            inBand, bandIndex, bandY = true, i, y
            y = y + 10
        end
        styleDetailLabel(b, row, inBand)
        -- aire antes de cada subtítulo ("Se entrega a:", "Elige uno:") que no va justo tras el título
        if row.kind == "label" and i > 1 and rows[i - 1].kind ~= "header" then y = y + 10 end
        local x = 4 + (row.depth or 0) * (INDENT + 4)
        local iconSize = (inBand and row.itemId) and REWARD_ICON or ICON_SIZE
        if row.texture then
            b.icon:SetTexture(row.texture)
            b.icon:SetSize(iconSize, iconSize)
            b.icon:ClearAllPoints()
            b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", x, -2)
            b.icon:Show()
            x = x + iconSize + 8
        else
            b.icon:Hide()
        end
        b.wayPoint = row.link and rowWaypoint(row) or false
        local buttons = (row.link and 1 or 0) + (b.wayPoint and 1 or 0)
        local buttonsW = buttons * (ROW_BUTTON + 4)
        local maxW = math.max(40, width - x - buttonsW - 16)
        b.label:SetWidth(maxW)
        b.label:SetText(row.text)
        local textH = b.label:GetStringHeight() or 0
        local h = math.max(row.texture and (iconSize + 6) or DETAIL_ROW_H, textH + 10,
            buttons > 0 and ROW_BUTTON + 4 or 0)
        if row.kind == "header" and not inBand then h = h + 6 end   -- sitio para la raya
        b.label:ClearAllPoints()
        -- texto centrado en vertical junto a un icono; si no, arriba
        b.label:SetPoint("TOPLEFT", b, "TOPLEFT", x, row.texture and -math.max(3, (h - textH) / 2) or -5)
        local textW = math.min(b.label:GetStringWidth() or maxW, maxW)
        -- objetos de recompensa: fondo liso detrás del nombre (desde el icono hasta 8 px tras el texto)
        if inBand and row.itemId and row.texture then
            b.nameFrame:ClearAllPoints()
            b.nameFrame:SetPoint("LEFT", b.icon, "RIGHT", 0, 0)
            b.nameFrame:SetSize(textW + 16, iconSize)
            b.nameFrame:Show()
        else
            b.nameFrame:Hide()
        end
        -- botones en una columna a la derecha, centrados en la fila (o en el icono)
        local by = -math.max(1, math.floor((math.min(h, row.texture and (iconSize + 6) or h) - ROW_BUTTON) / 2))
        local bx = width - buttonsW
        b.wowhead:ClearAllPoints()
        b.wowhead:SetPoint("TOPLEFT", b, "TOPLEFT", bx, by)
        b.wowhead:SetShown(row.link ~= nil)
        if row.link then bx = bx + ROW_BUTTON + 4 end
        b.way:ClearAllPoints()
        b.way:SetPoint("TOPLEFT", b, "TOPLEFT", bx, by)
        b.way:SetShown(b.wayPoint and true or false)
        b.highlight:SetShown(buttons > 0)
        if row.kind == "header" and not inBand then
            b.rule:ClearAllPoints()
            b.rule:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", x, 2)
            b.rule:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 2)
            b.rule:Show()
        else
            b.rule:Hide()
        end
        b:SetSize(width, h)
        placed[i] = { b = b, y = y }
        y = y + h
    end
    for i = #rows + 1, #dv.pool do dv.pool[i]:Hide() end
    -- banda de recompensas abajo si la ficha no llena la vista
    local shift = 0
    if bandY then
        y = y + 12
        local viewH = dv.scroll:GetHeight() or 0
        if viewH > y then shift = viewH - y end
        y = y + shift
    end
    for i, p in ipairs(placed) do
        p.b:ClearAllPoints()
        p.b:SetPoint("TOPLEFT", dv.content, "TOPLEFT", 0, -(p.y + ((bandIndex and i >= bandIndex) and shift or 0)))
        p.b:Show()
    end
    if bandY then
        dv.band:ClearAllPoints()
        dv.band:SetPoint("TOPLEFT", dv.content, "TOPLEFT", -2, -(bandY + shift))
        dv.band:SetPoint("BOTTOMRIGHT", dv.content, "TOPRIGHT", 2, -y)
        dv.bandTop:ClearAllPoints()
        dv.bandTop:SetPoint("BOTTOMLEFT", dv.band, "TOPLEFT", 0, -2)
        dv.bandTop:SetPoint("BOTTOMRIGHT", dv.band, "TOPRIGHT", 0, -2)
        dv.band:Show()
        dv.bandTop:Show()
    else
        dv.band:Hide()
        dv.bandTop:Hide()
    end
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
    if not node or node.kind == "any" or node.kind == "virtual" then return end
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
    if not (view and node.id == view.questId) then GameTooltip:AddLine(L["TREE_CLICK"], 0.5, 0.8, 1) end
    GameTooltip:AddLine(L["TREE_RIGHT_CLICK"], 0.5, 0.8, 1)
    GameTooltip:Show()
end

local function onNodeClick(self, button)
    local node = self.node
    if not node or node.kind == "any" or node.kind == "virtual" then return end
    if button == "RightButton" then
        MainFrame:ShowDetail(node.id)
    else
        MainFrame:SelectInTree(node.id)
    end
end

local function getNodeBox(i)
    local box = nodePool[i]
    if box then return box end
    box = CreateFrame("Button", nil, treeCanvas, "BackdropTemplate")
    box:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    -- sombra suave: la misma forma redondeada, negra y desplazada, por debajo de la caja
    local shadow = CreateFrame("Frame", nil, treeCanvas, "BackdropTemplate")
    shadow:SetPoint("TOPLEFT", box, "TOPLEFT", 2, -3)
    shadow:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 3, -4)
    shadow:SetBackdrop(BACKDROP)
    shadow:SetBackdropColor(0, 0, 0, 0.45)
    shadow:SetBackdropBorderColor(0, 0, 0, 0.55)
    shadow:SetFrameLevel(math.max(0, box:GetFrameLevel() - 1))
    box:SetScript("OnShow", function() shadow:Show() end)
    box:SetScript("OnHide", function() shadow:Hide() end)
    box.shadow = shadow
    box:SetScript("OnClick", onNodeClick)
    box:SetScript("OnEnter", onNodeEnter)
    box:SetScript("OnLeave", function() GameTooltip:Hide() end)
    box.stripe = box:CreateTexture(nil, "ARTWORK")   -- franja del color del estado
    box.stripe:SetPoint("TOPLEFT", 1, -1)
    box.stripe:SetPoint("BOTTOMLEFT", 1, 1)
    box.stripe:SetWidth(4)
    box.label = newText(box, "GameFontHighlightSmall")
    box.label:SetPoint("TOPLEFT", 10, -4)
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
--- Diagrama de la cadena ENTERA de la misión ancla (la que se abrió): previas y las que van después
--- (ns:TreeChain). Seleccionar otra caja no lo rehace: solo cambia la misión resaltada (view.questId).
function MainFrame:GetTreeLayout()
    if not view then return nil end
    if not view.layout then
        local anchor = view.treeAnchor or view.questId
        local chain = ns:TreeChain(anchor) or view.result.chain
        local opts = treeOptions()
        opts.targetId = anchor
        view.layout = ns.TreeLayout.Build(chain, opts)
    end
    return view.layout
end

--- Clic en una caja del árbol: esa misión pasa a ser la de la cabecera y las pestañas, resaltada, sin
--- rehacer el árbol ni moverlo. "<" vuelve a la anterior.
function MainFrame:SelectInTree(questId)
    if not view or InCombatLockdown() or view.questId == questId then return end
    local result = ns:Evaluate(questId)
    if not result then return end
    local keep = view
    history[#history + 1] = { questId = view.questId, tab = currentTab }
    setView(questId, result)
    currentTab = "tree"
    view.layout, view.treeAnchor = keep.layout, keep.treeAnchor or keep.questId
    view.zoom, view.panX, view.panY, view.sideId = keep.zoom, keep.panX, keep.panY, keep.sideId
    self:Render()
end

--- El índice de misiones siguientes ya está: se rehace el árbol abierto con la cadena entera.
function MainFrame:OnFollowersReady()
    if not (frame and view) then return end
    view.layout, view.zoom, view.panX, view.panY = nil, nil, nil, nil
    if frame:IsShown() and currentTab == "tree" then self:Render() end
end

--- El índice de objetos ya está (buscar por objeto): se repite la búsqueda que hubiera en la lista.
function MainFrame:OnItemIndexReady()
    if not (frame and frame:IsShown()) or InCombatLockdown() then return end
    local query = matchState and matchState.query
    if query and query ~= "" then self:Search(query, false) end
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

    local function drawNode(box, node)
        local w, h = NODE_W, NODE_H
        if node.kind == "any" then w, h = ANY_W, ANY_H end
        local cx, cy = center(node.col, node.row)
        box:SetSize(w, h)
        box:SetPoint("CENTER", treeCanvas, "TOPLEFT", cx, -cy)
        local c = nodeColors(node)
        if node.kind == "any" then
            backdrop(box, c)
            box.stripe:Hide()
            box.label:SetText(L["TREE_ANY"])
            return
        end
        -- caja neutra con borde tenue y franja del color del estado; la seleccionada, más clara y con borde blanco
        box:SetBackdrop(BACKDROP)
        box.stripe:SetColorTexture(c.border[1], c.border[2], c.border[3], 1)
        box.stripe:Show()
        local text = ("%s %s"):format(ns.Output.StatusIcon(nodeStatus(node)), node.name or ("#" .. node.id))
        if node.variants then text = text .. (" |cffaaaaaa(x%d)|r"):format(node.variants) end
        if node.id == view.questId then
            text = "|cffffd100" .. text .. "|r"
            box:SetBackdropColor(0.16, 0.17, 0.205, 1)
            box:SetBackdropBorderColor(unpack(ns.Theme.colors.selected))
        else
            box:SetBackdropColor(UI.titleBar[1], UI.titleBar[2], UI.titleBar[3], 0.97)
            box:SetBackdropBorderColor(c.border[1] * 0.55, c.border[2] * 0.55, c.border[3] * 0.55, 1)
        end
        box.label:SetText(text)
    end

    for i, node in ipairs(layout.nodes) do
        local box = getNodeBox(i)
        box.node = node
        box:ClearAllPoints()
        if node.kind == "virtual" then   -- raíz que une los finales de la cadena: no se dibuja
            box:Hide()
        else
            drawNode(box, node)
            box:Show()
        end
    end
    for i = #layout.nodes + 1, #nodePool do nodePool[i]:Hide() end

    -- Líneas en codo (TreeLayout.Route): de la caja de arriba a la de abajo, cruzando por el hueco entre filas.
    local used = 0
    local routes = ns.TreeLayout.Route(layout, {
        center = center,
        halfH = function(node) return (node.kind == "any" and ANY_H or NODE_H) / 2 end,
        rowTop = function(row) return TREE_PAD + row * ROW_H end,
        gap = ROW_H - NODE_H,
        chamfer = 5,
    })
    -- camino de la misión elegida (sus previas y las que la necesitan) en el acento; el resto, apagado
    local selected
    for i, node in ipairs(layout.nodes) do
        if node.id == view.questId and node.kind ~= "any" and node.kind ~= "virtual" then selected = i; break end
    end
    local path = ns.TreeLayout.PathEdges(layout, selected)
    local highlight = next(path) ~= nil
    for _, r in ipairs(routes) do
        local c = nodeColors(layout.nodes[r.from]).line
        local onPath = path[r.from .. ">" .. r.to]
        local thickness = 2
        if onPath then
            c, thickness = { UI.accent[1], UI.accent[2], UI.accent[3], 1 }, 3
        elseif highlight then
            c = { c[1], c[2], c[3], (c[4] or 1) * 0.35 }
        end
        for k = 2, #r.points do
            local p0, p1 = r.points[k - 1], r.points[k]
            used = used + 1
            local line = getLine(used)
            line:ClearAllPoints()
            line:SetStartPoint("TOPLEFT", treeCanvas, p0[1], -p0[2])
            line:SetEndPoint("TOPLEFT", treeCanvas, p1[1], -p1[2])
            line:SetColorTexture(c[1], c[2], c[3], c[4])
            line:SetThickness(thickness)
            line:SetDrawLayer(onPath and "BORDER" or "BACKGROUND")
            line:Show()
        end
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
    local T = ns.Theme
    if view then
        local q = view.result.quest
        titleText:SetText(q.name or "?")
        local parts = {}
        if q.level then parts[#parts + 1] = L["HEADER_LEVEL"]:format(q.level) end
        if q.zone then parts[#parts + 1] = ns.PlayerState.GetZoneName(q.zone) or ("#" .. q.zone) end
        parts[#parts + 1] = ("ID %d"):format(q.id)
        subtitleText:SetText(table.concat(parts, "  \194\183  "))   -- "·" en UTF-8
        local st = ns.Output.HeaderStatus(view.result)
        local c = T.status[st.color] or T.status.unknown
        T.Flat(statusPill, c.bg, c.border)
        statusPill.text:SetText(st.text)
        statusPill.text:SetTextColor(c.border[1], c.border[2], c.border[3])
        statusPill:SetWidth((statusPill.text:GetStringWidth() or 0) + 18)
        statusPill.status = st.key
        statusPill:Show()
        local tracking = ns:IsTracking(view.questId)
        trackButton:SetText(tracking and L["PLAN_UNTRACK"] or L["PLAN_TRACK"])
        T.StyleButton(trackButton, tracking and "secondary" or "primary")
        if view.result.alreadyDone then trackButton:Disable() else trackButton:Enable() end
        trackButton:Show()
        wayButton:Show()
        linkButton:Show()
    else
        titleText:SetText(L["HOME_TITLE"])
        subtitleText:SetText(L["RIGHT_HINT"])
        statusPill:Hide()
        trackButton:Hide()
        wayButton:Hide()
        linkButton:Hide()
    end
    for name, tab in pairs(tabButtons) do
        local selected = view ~= nil and name == currentTab
        local col = selected and UI.text or (view and UI.textDim or UI.textMuted)
        tab.label:SetTextColor(col[1], col[2], col[3])
        tab.underline:SetShown(selected)
        if view then tab:Enable() else tab:Disable() end
    end
    -- "<": a la misión anterior; sin anterior, a la pantalla de inicio
    if view then backButton:Enable() else backButton:Disable() end
end

function MainFrame:Render()
    if not frame then return end
    renderList()
    updateHeader()
    local showTree = view ~= nil and currentTab == "tree"
    local showInfo = view ~= nil and currentTab == "info"
    rowScroll:SetShown(not showTree and not showInfo)   -- sin misión: pantalla de inicio
    infoView.scroll:SetShown(showInfo)
    treeScroll:SetShown(showTree)
    treeHint:SetShown(showTree)
    treeTools:SetShown(showTree)
    local showPlan = view ~= nil and currentTab == "plan"
    planTools:SetShown(showPlan)
    if showPlan then
        planTools.zone:SetText(ns.db.planByZone and L["PLAN_BY_ORDER"] or L["PLAN_BY_ZONE"])
    end
    if view then
        if showTree then
            renderTree()
        elseif showInfo then
            renderDetail(infoView, MainFrame:GetDetailRows("info"), rightW - 40)
        else
            renderRows()
        end
    else
        renderRows()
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

setView = function(questId, result)
    view = { questId = questId, result = result, expanded = {} }
    currentTab = defaultTab(result)
    rowScroll:SetVerticalScroll(0)
    infoView.scroll:SetVerticalScroll(0)
    treeScroll:SetHorizontalScroll(0)
    treeScroll:SetVerticalScroll(0)
    view.panX, view.panY = nil, nil
end

--- Muestra una misión. pushHistory: guardar la actual para el botón "<". tab: pestaña con la que se abre
--- (por defecto, defaultTab).
function MainFrame:OpenQuest(questId, pushHistory, tab)
    if InCombatLockdown() then return ns:Print(L["IN_COMBAT"]) end
    if not frame then self:Create() end
    local result, err = ns:Evaluate(questId)
    if not result then
        matchState = { kind = "message", text = L[err]:format(tostring(questId)) }
    else
        if pushHistory and view and view.questId ~= questId then
            history[#history + 1] = { questId = view.questId, tab = currentTab }
        elseif not pushHistory then
            wipe(history)
        end
        setView(questId, result)
        if tab then currentTab = tab end
        ns.db.recent = ns.Output.PushRecent(ns.db.recent or {}, questId, 8)
    end
    self:Render()
    self:ApplyScale()
    self:ApplyFontSize()
    frame:Show()
end

function MainFrame:Back()
    local entry = table.remove(history)
    if not entry then return self:ShowHome() end
    local result = ns:Evaluate(entry.questId)
    if not result then return end
    setView(entry.questId, result)
    if entry.tab then currentTab = entry.tab end
    self:Render()
end

--- Pantalla de inicio: misiones seguidas, vistas hace poco y consejos (Output.HomeRows).
function MainFrame:ShowHome()
    if InCombatLockdown() then return end
    view = nil
    wipe(history)
    if rowScroll then rowScroll:SetVerticalScroll(0) end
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
    if ns:IsTracking(view.questId) then ns:Untrack(view.questId) else ns:Track(view.questId) end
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
        if #matches == 1 and submit then return self:OpenQuest(matches[1].id, false, "tree") end
    end
    self:Render()
end

--- Flechas del buscador: mueve la elección por los resultados (delta -1 / +1) y la deja a la vista.
function MainFrame:MoveCursor(delta)
    local list = self:GetGroupedMatches()
    local n = #list
    if n == 0 or delta == 0 then return end
    local c = math.max(1, math.min(n, (matchState.cursor or 0) + delta))
    matchState.cursor = c
    local top, h
    if ns.db.listStyle == "cards" then
        top, h = LIST_ROW_HEIGHT + 2 + (c - 1) * (CARD_H + CARD_GAP), CARD_H
    else
        top, h = c * LIST_ROW_HEIGHT, LIST_ROW_HEIGHT
    end
    local scroll, viewH = listScroll:GetVerticalScroll() or 0, listScroll:GetHeight() or 0
    local maxScroll = listScroll:GetVerticalScrollRange() or 0
    if top < scroll then
        listScroll:SetVerticalScroll(math.max(0, top - 4))
    elseif top + h > scroll + viewH then
        listScroll:SetVerticalScroll(math.min(maxScroll, top + h - viewH + 4))
    end
    renderList()
end

--- Misión elegida con el teclado (o nil).
function MainFrame:GetCursorQuest()
    local e = matchState.cursor and self:GetGroupedMatches()[matchState.cursor]
    return e and e.match.id or nil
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
    -- una línea de 1 px en medio del hueco; al pasar el ratón, 3 px del acento
    local tex = splitter:CreateTexture(nil, "ARTWORK")
    tex:SetPoint("TOP")
    tex:SetPoint("BOTTOM")
    tex:SetWidth(1)
    tex:SetColorTexture(unpack(UI.border))
    local hl = splitter:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOP")
    hl:SetPoint("BOTTOM")
    hl:SetWidth(3)
    hl:SetColorTexture(UI.accent[1], UI.accent[2], UI.accent[3], 0.7)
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
        line:SetColorTexture(UI.textMuted[1], UI.textMuted[2], UI.textMuted[3], 1)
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

--- Botón plano del tema (UI/Theme.lua): "secondary" por defecto; "primary" con el acento; "ghost" sin borde.
local function createButton(parent, text, width, kind)
    return ns.Theme.Button(parent, text, width, kind, newText)
end

--- Pone un icono pequeño a la izquierda del texto de un botón (atlas si existe; si no, la textura).
local function buttonIcon(b, texture, atlas)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(14, 14)
    icon:SetPoint("LEFT", 8, 0)
    if atlas and ns.Theme.HasAtlas(atlas) then
        icon:SetAtlas(atlas)
    else
        icon:SetTexture(texture)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", icon, "RIGHT", 5, 0)
    b.icon = icon
    return icon
end

--- Tooltip sencillo (una línea de título y, opcional, una de texto).
local function setTooltip(b, title, text)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(title)
        if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

--- Cambia el texto de un botón por un icono (atlas) del juego si existe en este cliente.
local function useAtlasIcon(btn, atlas)
    if not ns.Theme.HasAtlas(atlas) then return end
    btn:SetText("")
    local icon = btn:CreateTexture(nil, "OVERLAY")
    icon:SetSize(16, 16)
    icon:SetPoint("CENTER")
    icon:SetAtlas(atlas)
end

--- Botón del engranaje en la barra de título: abre el menú de opciones propio, dentro de la ventana
--- (UI/Options.lua: Options.CreateMenu); se cierra con otro clic o al cerrar la ventana.
local function createOptionsButton()
    local b = CreateFrame("Button", nil, frame)
    b:SetSize(24, 24)
    local close = rawget(frame, "CloseButton")   -- rawget: en los tests un campo ausente es una función
    if close then
        b:SetPoint("RIGHT", close, "LEFT", -2, 0)
    else
        b:SetPoint("TOPRIGHT", -34, -4)
    end
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("CENTER")
    local atlas
    for _, name in ipairs(ns.Theme.ICONS.gear) do
        if ns.Theme.HasAtlas(name) then atlas = name; break end
    end
    if atlas then icon:SetAtlas(atlas) else icon:SetTexture(ns.Theme.ICONS.gearFallback) end
    b.icon = icon
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(unpack(UI.hover))
    ns.Options.CreateMenu(frame, b)
    b:SetScript("OnClick", function() ns.Options.ToggleMenu() end)
    frame:HookScript("OnHide", function()
        local m = ns.Options.GetMenu()
        if m then m:Hide() end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(L["OPTIONS_BUTTON"])
        GameTooltip:AddLine(L["OPTIONS_BUTTON_TIP"], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

--- Dibuja un icono sencillo con rectángulos (sin texturas ni atlas que puedan faltar) en lugar del texto.
---   "fit":    cuatro esquinas, como un marco (ajustar al panel)
---   "center": punto de mira (centrar)
local function drawGlyph(btn, kind)
    btn:SetText("")
    local holder = CreateFrame("Frame", nil, btn)
    holder:SetSize(14, 14)
    holder:SetPoint("CENTER")
    local col = ns.Theme.colors.tabText
    local function bar(w, h, point)
        local t = holder:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(col[1], col[2], col[3], 1)
        t:SetSize(w, h)
        t:SetPoint(point)
        return t
    end
    if kind == "fit" then
        for _, corner in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
            bar(5, 2, corner)
            bar(2, 5, corner)
        end
    else
        bar(4, 2, "LEFT"); bar(4, 2, "RIGHT"); bar(2, 4, "TOP"); bar(2, 4, "BOTTOM")
        bar(4, 4, "CENTER")
    end
    btn.glyph = kind
end

--- Leyenda de colores del árbol (arriba a la izquierda): una muestra por estado; clic en el título la pliega
--- (QuestPrereqDB.treeLegend).
local LEGEND = {
    { "done", "LEGEND_DONE" }, { "inLog", "LEGEND_IN_LOG" }, { "avail", "LEGEND_AVAIL" },
    { "pending", "LEGEND_PENDING" }, { "unknown", "LEGEND_UNKNOWN" }, { "any", "LEGEND_ANY" },
    { "selected", "LEGEND_SELECTED" },
}

local function createLegend(parent)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    box:SetBackdrop(BACKDROP)
    local bg, bd = ns.Theme.colors.panelBg, ns.Theme.colors.panelBorder
    box:SetBackdropColor(bg[1], bg[2], bg[3], 0.85)
    box:SetBackdropBorderColor(bd[1], bd[2], bd[3], 1)
    box:SetPoint("TOPLEFT", 6, -6)
    box:SetWidth(150)
    local title = CreateFrame("Button", nil, box)
    title:SetPoint("TOPLEFT", 6, -4)
    title:SetPoint("TOPRIGHT", -6, -4)
    title:SetHeight(16)
    title.text = newText(title, "GameFontNormalSmall")
    title.text:SetPoint("LEFT")
    box.title = title
    box.rows = {}
    local y = -22
    for _, e in ipairs(LEGEND) do
        local key, label = e[1], e[2]
        -- muestra: cuadrado relleno con el color del borde de las cajas (el que se distingue) y, dentro, su
        -- fondo; la seleccionada, solo el marco dorado. Texturas lisas: el borde de BACKDROP se comía el color.
        local sw = CreateFrame("Frame", nil, box)
        sw:SetSize(18, 12)
        sw:SetPoint("TOPLEFT", 8, y)
        local outer = sw:CreateTexture(nil, "ARTWORK")
        outer:SetAllPoints()
        local inner = sw:CreateTexture(nil, "OVERLAY")
        inner:SetPoint("TOPLEFT", 2, -2)
        inner:SetPoint("BOTTOMRIGHT", -2, 2)
        if key == "selected" then
            local c = ns.Theme.colors.selected
            outer:SetColorTexture(c[1], c[2], c[3], 1)
            inner:SetColorTexture(0.06, 0.04, 0.02, 1)
        else
            local c = ns.Theme.status[key]
            outer:SetColorTexture(c.border[1], c.border[2], c.border[3], 1)
            inner:SetColorTexture(c.border[1] * 0.75, c.border[2] * 0.75, c.border[3] * 0.75, 1)
        end
        sw.outer, sw.inner = outer, inner
        local text = newText(box, "GameFontHighlightSmall")
        text:SetPoint("LEFT", sw, "RIGHT", 6, 0)
        text:SetText(L[label])
        box.rows[#box.rows + 1] = { swatch = sw, text = text, key = key }
        y = y - 15
    end
    local fullH = -y + 6
    function box:Refresh()
        local open = ns.db.treeLegend ~= false
        title.text:SetText((open and "- " or "+ ") .. L["LEGEND_TITLE"])
        for _, r in ipairs(self.rows) do
            r.swatch:SetShown(open)
            r.text:SetShown(open)
        end
        self:SetHeight(open and fullH or 24)
    end
    title:SetScript("OnClick", function()
        ns.db.treeLegend = ns.db.treeLegend == false
        box:Refresh()
    end)
    box:Refresh()
    return box
end

--- Pestaña: texto y, la elegida, una línea del acento debajo (updateHeader).
local function createTab(parent, name, text, anchor)
    local tab = CreateFrame("Button", nil, parent)
    tab:SetHeight(TAB_H)
    if anchor then tab:SetPoint("LEFT", anchor, "RIGHT", 2, 0) end
    tab:RegisterForClicks("LeftButtonUp")
    tab:SetScript("OnClick", function() MainFrame:SetTab(name) end)
    local label = newText(tab, "GameFontNormal")
    label:SetPoint("CENTER", 0, 1)
    label:SetText(text)
    label:SetShadowOffset(0, 0)
    tab.label = label
    local hl = tab:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(unpack(UI.hover))
    local line = tab:CreateTexture(nil, "OVERLAY")
    line:SetHeight(2)
    line:SetPoint("BOTTOMLEFT", 6, 0)
    line:SetPoint("BOTTOMRIGHT", -6, 0)
    line:SetColorTexture(UI.accent[1], UI.accent[2], UI.accent[3], 1)
    line:Hide()
    tab.underline = line
    tabButtons[name] = tab
    return tab
end

--- Anchura de cada pestaña según su texto (al crearla y al cambiar el tamaño de letra).
local function sizeTabs()
    for _, tab in pairs(tabButtons) do
        tab:SetWidth(math.max(64, (tab.label:GetStringWidth() or 0) + 26))
    end
end

--- Panel sin fondo propio: la ventana ya es el fondo; el separador dibuja la línea entre los dos.
local function createPanel(parent)
    return CreateFrame("Frame", nil, parent)
end

--- Barra de título: icono del addon, nombre, engranaje (createOptionsButton) y cerrar.
local function createTitleBar()
    local bar = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(TITLE_H - 1)
    bar:SetColorTexture(unpack(UI.titleBar))
    local line = frame:CreateTexture(nil, "BORDER")
    line:SetPoint("TOPLEFT", 1, -TITLE_H)
    line:SetPoint("TOPRIGHT", -1, -TITLE_H)
    line:SetHeight(1)
    line:SetColorTexture(unpack(UI.border))
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("TOPLEFT", 10, -7)
    icon:SetTexture("Interface/AddOns/" .. ADDON_NAME .. "/Media/icon-round")
    local title = newText(frame, "GameFontNormal")
    title:SetPoint("LEFT", icon, "RIGHT", 7, 0)
    title:SetText("QuestPrereq")
    title:SetTextColor(UI.text[1], UI.text[2], UI.text[3])
    title:SetShadowOffset(0, 0)
    frame.title = title

    local close = CreateFrame("Button", nil, frame)
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", -6, -4)
    local hl = close:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(0.82, 0.38, 0.31, 0.35)
    ns.Theme.DrawCross(close, 9, UI.textDim)
    close:SetScript("OnClick", function() frame:Hide() end)
    setTooltip(close, L["CLOSE"])
    frame.CloseButton = close
end

local function createSearchBox(left)
    -- Buscador: caja plana con lupa, texto de ayuda y botón para borrar (UI/Theme.lua: Theme.Input)
    editBox = ns.Theme.Input(left, L["SEARCH_PLACEHOLDER"], 26, newText)
    editBox:SetPoint("TOPLEFT", 10, -10)
    editBox:SetPoint("TOPRIGHT", -84, -10)
    do
        local glass = editBox:CreateTexture(nil, "OVERLAY")
        glass:SetSize(14, 14)
        glass:SetPoint("LEFT", 8, 0)
        if ns.Theme.HasAtlas(ns.Theme.ICONS.search) then
            glass:SetAtlas(ns.Theme.ICONS.search)
        else
            glass:SetTexture(ns.Theme.ICONS.searchFallback)
            glass:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
    end
    clearButton = CreateFrame("Button", nil, editBox)
    clearButton:SetSize(20, 20)
    clearButton:SetPoint("RIGHT", -2, 0)
    ns.Theme.DrawCross(clearButton, 7, UI.textDim)
    local clearHl = clearButton:CreateTexture(nil, "HIGHLIGHT")
    clearHl:SetAllPoints()
    clearHl:SetColorTexture(unpack(UI.hover))
    clearButton:SetScript("OnClick", function()
        editBox:SetText("")
        editBox:SetFocus()
        matchState = { kind = "hint" }
        MainFrame:Render()
    end)
    setTooltip(clearButton, L["SEARCH_CLEAR"])
    clearButton:Hide()
    editBox:SetScript("OnTextChanged", function(box, userInput)
        clearButton:SetShown((box:GetText() or "") ~= "")
        box:RefreshPlaceholder()
        onTextChanged(box, userInput)
    end)
    editBox:SetScript("OnEnterPressed", function(box)
        if searchTimer then searchTimer:Cancel(); searchTimer = nil end
        box:ClearFocus()
        local chosen = MainFrame:GetCursorQuest()   -- elegida con las flechas → se abre
        if chosen then return MainFrame:OpenQuest(chosen, true, "tree") end
        MainFrame:Search(box:GetText(), true)
    end)
    editBox:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    -- Flechas arriba/abajo: recorren los resultados. EditBox:SetAltArrowKeyMode verificada (por defecto false:
    -- las flechas llegan al EditBox); OnArrowPressed(self, key) figura en "Widget script handlers" de la wiki sin
    -- página propia. TODO(verificar-api): OnArrowPressed; si el cliente no lo admite, se ignora (pcall).
    editBox:SetAltArrowKeyMode(false)
    pcall(editBox.SetScript, editBox, "OnArrowPressed", function(_, key)
        if key == "UP" then MainFrame:MoveCursor(-1) elseif key == "DOWN" then MainFrame:MoveCursor(1) end
    end)

    -- Filtros rápidos (debajo del buscador): todas / disponibles o en curso / aún no / completadas
    local status = { available = "available", blocked = "blocked", done = "done" }
    local tips = { all = "FILTER_ALL", available = "FILTER_AVAILABLE", blocked = "FILTER_BLOCKED", done = "FILTER_DONE" }
    for i, key in ipairs(ns.Output.MATCH_FILTERS) do
        local chip = createButton(left, "", 40, "chip")
        chip:SetHeight(20)
        chip.key, chip.status = key, status[key] or false
        chip:SetScript("OnClick", function() MainFrame:SetFilter(key) end)
        setTooltip(chip, L[tips[key]])
        filterChips[i] = chip
    end
end

-- Cabecera de la misión. Va aparte de MainFrame:Create: Lua 5.1 no deja más de 60 upvalues por función.
local function createHeader(right)
    -- Cabecera de la misión: "<", nombre y etiqueta de estado; nivel, zona e ID; acciones.
    backButton = createButton(right, "<", 24, "ghost")
    backButton:SetHeight(24)
    backButton:SetPoint("TOPLEFT", 8, -10)
    backButton:SetScript("OnClick", function() MainFrame:Back() end)
    setTooltip(backButton, L["BACK"])

    statusPill = CreateFrame("Frame", nil, right, "BackdropTemplate")
    statusPill:SetHeight(22)
    statusPill:SetPoint("TOPRIGHT", -10, -11)
    statusPill.text = newText(statusPill, "GameFontHighlightSmall")
    statusPill.text:SetPoint("CENTER")
    statusPill.text:SetShadowOffset(0, 0)
    statusPill:Hide()

    titleText = newText(right, "GameFontNormalLarge")
    titleText:SetPoint("LEFT", backButton, "RIGHT", 8, 0)
    titleText:SetPoint("RIGHT", statusPill, "LEFT", -10, 0)
    titleText:SetJustifyH("LEFT")
    titleText:SetWordWrap(false)
    titleText:SetTextColor(UI.text[1], UI.text[2], UI.text[3])
    titleText:SetShadowOffset(0, 0)

    subtitleText = newText(right, "GameFontHighlightSmall")
    subtitleText:SetPoint("TOPLEFT", 40, -38)
    subtitleText:SetPoint("TOPRIGHT", -10, -38)
    subtitleText:SetJustifyH("LEFT")
    subtitleText:SetTextColor(UI.textDim[1], UI.textDim[2], UI.textDim[3])

    trackButton = createButton(right, "", 120, "primary")
    trackButton:SetHeight(24)
    trackButton:SetPoint("TOPLEFT", 40, -58)
    trackButton:SetScript("OnClick", function() MainFrame:ToggleTrack() end)

    wayButton = createButton(right, L["HEADER_WAYPOINT"], 104)
    wayButton:SetHeight(24)
    wayButton:SetPoint("LEFT", trackButton, "RIGHT", 6, 0)
    buttonIcon(wayButton, ICON_WAYPOINT, ATLAS_WAYPOINT)
    wayButton:SetScript("OnClick", function() if view then ns:WayToQuest(view.questId) end end)
    setTooltip(wayButton, L["HEADER_WAYPOINT"], L["HEADER_WAYPOINT_TIP"])

    linkButton = createButton(right, "Wowhead", 100)
    linkButton:SetHeight(24)
    linkButton:SetPoint("LEFT", wayButton, "RIGHT", 6, 0)
    buttonIcon(linkButton, ICON_WOWHEAD)
    linkButton:SetScript("OnClick", function() if view then MainFrame:ShowLink(view.questId) end end)
    setTooltip(linkButton, "Wowhead", L["HEADER_WOWHEAD_TIP"])

    -- Pestañas, subrayadas; debajo, una línea que separa la cabecera del contenido
    local tInfo = createTab(right, "info", L["TAB_INFO"])
    tInfo:SetPoint("TOPLEFT", 10, -(CONTENT_TOP - TAB_H - 4))
    local tReqs = createTab(right, "reqs", L["TAB_REQS"], tInfo)
    local tPlan = createTab(right, "plan", L["PLAN_BUTTON"], tReqs)
    createTab(right, "tree", L["TAB_TREE"], tPlan)
    sizeTabs()
    local tabLine = right:CreateTexture(nil, "BORDER")
    tabLine:SetPoint("TOPLEFT", 0, -(CONTENT_TOP - 4))
    tabLine:SetPoint("TOPRIGHT", 0, -(CONTENT_TOP - 4))
    tabLine:SetHeight(1)
    tabLine:SetColorTexture(unpack(UI.border))
end

local function createTreeTools(right)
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
    useAtlasIcon(zIn, ns.Theme.ICONS.zoomIn)
    useAtlasIcon(zOut, ns.Theme.ICONS.zoomOut)
    local zOne = createButton(treeTools, "1:1", 36)
    zOne:SetPoint("TOP", zOut, "BOTTOM", 0, -2)
    zOne:SetScript("OnClick", function() MainFrame:SetZoom(1) end)
    local zFit = createButton(treeTools, "[ ]", 36)
    drawGlyph(zFit, "fit")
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
    drawGlyph(zCenter, "center")
    treeTools.fit, treeTools.center = zFit, zCenter
    zCenter:SetPoint("TOP", zFit, "BOTTOM", 0, -2)
    zCenter:SetScript("OnClick", function() MainFrame:CenterTree() end)
    zCenter:SetScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_LEFT")
        GameTooltip:AddLine(L["TREE_CENTER"])
        GameTooltip:Show()
    end)
    zCenter:SetScript("OnLeave", function() GameTooltip:Hide() end)
    treeTools.legend = createLegend(treeTools)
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
end

local function createSidePanel(right)
    -- Panel lateral del árbol: ficha de la caja pulsada con el botón derecho (a la izquierda del zoom).
    sidePanel = CreateFrame("Frame", nil, right, "BackdropTemplate")
    sidePanel:SetPoint("TOPRIGHT", treeScroll, "TOPRIGHT", -44, -2)
    sidePanel:SetPoint("BOTTOMRIGHT", treeScroll, "BOTTOMRIGHT", -44, 2)
    sidePanel:SetWidth(SIDE_W)
    sidePanel:SetFrameLevel(treeScroll:GetFrameLevel() + 30)
    -- panel oscuro un poco más claro que el árbol, con borde (UI/Theme.lua)
    local T = ns.Theme
    T.Flat(sidePanel, UI.titleBar, UI.borderStrong)
    sidePanel:EnableMouse(true) -- que los clics no lleguen al árbol de debajo
    local sideClose = createButton(sidePanel, "", 24, "ghost")
    sideClose:SetPoint("TOPRIGHT", -6, -6)
    T.DrawCross(sideClose, 9, UI.textDim)
    setTooltip(sideClose, L["CLOSE"])
    sideClose:SetScript("OnClick", function() MainFrame:ShowDetail(nil) end)
    sidePanel.title = newText(sidePanel, "GameFontNormalLarge")
    local tPath, tSize, tFlags = sidePanel.title:GetFont()
    tSize = tSize and (tSize - T.FontDelta())   -- newText ya sumó el tamaño elegido; SetFont lo vuelve a sumar
    T.SetFont(sidePanel.title, "title", 0, tPath, tSize, tFlags)
    scaledTitle = { tPath, tSize, tFlags }
    T.SetColor(sidePanel.title, "title")
    sidePanel.title:SetPoint("TOPLEFT", 10, -10)
    sidePanel.title:SetPoint("RIGHT", sideClose, "LEFT", -4, 0)
    sidePanel.title:SetJustifyH("LEFT")
    sidePanel.title:SetWordWrap(false)
    local sideHint = newText(sidePanel, "GameFontDisable")
    T.SetColor(sideHint, "note")
    -- la pista ocupa dos líneas con la fuente del tema: se reserva su sitio (probado en el juego)
    sideHint:SetPoint("BOTTOMLEFT", 10, 10)
    sideHint:SetPoint("BOTTOMRIGHT", -10, 10)
    sideHint:SetJustifyH("LEFT")
    sideHint:SetWordWrap(true)
    sideHint:SetText(L["DETAIL_CLOSE_HINT"])
    sideView = createDetailView(sidePanel)
    sideView.scroll:SetPoint("TOPLEFT", 6, -40)
    sideView.scroll:SetPoint("BOTTOMRIGHT", -26, 44)
    sidePanel:Hide()
end

function MainFrame:Create()
    if frame then return end
    frame = CreateFrame("Frame", "QuestPrereqFrame", UIParent, "BackdropTemplate")
    ns.Theme.Flat(frame, UI.window, UI.border)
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
    frame:SetScale(ns.Options.Clamp(ns.db.scale, "scale"))
    frame:Hide()
    tinsert(UISpecialFrames, "QuestPrereqFrame") -- cerrar con Escape
    createTitleBar()
    self.optionsButton = createOptionsButton()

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

    createSearchBox(left)
    self.editBox = editBox

    styleButton = createButton(left, "", 66)
    styleButton:SetHeight(24)
    styleButton:SetPoint("TOPRIGHT", -10, -10)
    styleButton:SetScript("OnClick", function() MainFrame:ToggleListStyle() end)

    unavailableButton = createButton(left, "", 100, "ghost")
    unavailableButton:SetHeight(20)
    unavailableButton:SetPoint("TOPLEFT", 6, -64)
    unavailableButton:SetPoint("TOPRIGHT", -6, -64)
    unavailableButton:SetScript("OnClick", function() ns:ToggleUnavailable() end)

    listScroll = CreateFrame("ScrollFrame", nil, left, "UIPanelScrollFrameTemplate")
    listScroll:SetPoint("TOPLEFT", 6, -88)
    listScroll:SetPoint("BOTTOMRIGHT", -26, 6)
    listContent = CreateFrame("Frame", nil, listScroll)
    listContent:SetSize(leftW - 34, 1)
    listScroll:SetScrollChild(listContent)

    ---------------- Panel derecho ----------------
    local right = createPanel(frame)
    rightPanel = right

    createHeader(right)

    -- Contenido: filas de texto
    rowScroll = CreateFrame("ScrollFrame", nil, right, "UIPanelScrollFrameTemplate")
    rowScroll:SetPoint("TOPLEFT", 6, -CONTENT_TOP)
    rowScroll:SetPoint("BOTTOMRIGHT", -26, 36)
    do  -- fondo: superficie lisa, un poco más oscura que la ventana
        local bg = rowScroll:CreateTexture(nil, "BACKGROUND")
        bg:SetPoint("TOPLEFT", rowScroll, "TOPLEFT", -5, 3)
        bg:SetPoint("BOTTOMRIGHT", rowScroll, "BOTTOMRIGHT", 25, -4)
        bg:SetColorTexture(unpack(UI.surface))
    end
    rowContent = CreateFrame("Frame", nil, rowScroll)
    rowContent:SetSize(rightW - 40, 1)
    rowScroll:SetScrollChild(rowContent)

    -- Contenido: ficha (pestaña)
    infoView = createDetailView(right, true)
    infoView.scroll:SetPoint("TOPLEFT", 6, -CONTENT_TOP)
    infoView.scroll:SetPoint("BOTTOMRIGHT", -26, 36)
    infoView.scroll:Hide()

    -- Contenido: diagrama (sin barras; se mueve arrastrando y con la rueda)
    treeScroll = CreateFrame("ScrollFrame", nil, right)
    treeScroll:SetPoint("TOPLEFT", 1, -(CONTENT_TOP - 3))
    treeScroll:SetPoint("BOTTOMRIGHT", -1, 36)
    do  -- fondo: superficie lisa
        local bg = treeScroll:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(unpack(UI.surface))
    end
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

    createTreeTools(right)

    -- Herramientas de "¿Qué falta?" (abajo a la derecha): seguir la misión y agrupar por zona.
    planTools = CreateFrame("Frame", nil, right)
    planTools:SetAllPoints(rowScroll)
    planTools:EnableMouse(false)
    planTools.zone = createButton(planTools, "", 150)
    planTools.zone:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -8, 8)
    planTools.zone:SetScript("OnClick", function() MainFrame:TogglePlanByZone() end)
    planTools:Hide()

    createSidePanel(right)

    -- Cuadro para copiar la URL (WoW no deja escribir en el portapapeles: el usuario hace Ctrl+C).
    copyBox = ns.Theme.Input(right, nil, 8, newText)
    copyBox:SetPoint("BOTTOMLEFT", 10, 6)
    copyBox:SetPoint("BOTTOMRIGHT", -10, 6)
    copyBox:SetFrameLevel(right:GetFrameLevel() + 40)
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

--- Para los tests: botones de la lista (tarjetas y filas del estilo compacto).
function MainFrame:GetListButtons()
    return cardPool, listPool
end

--- Para los tests: filas pintadas de Requisitos / ¿Qué falta? y cajas del árbol.
function MainFrame:GetRowButtons()
    return rowPool, nodePool
end

function MainFrame:GetTreeTools()
    return treeTools
end

function MainFrame:GetFrame()
    return frame
end

--- Para los tests: piezas de la cabecera de la misión y del buscador.
function MainFrame:GetHeader()
    return {
        title = titleText, subtitle = subtitleText, status = statusPill, track = trackButton, way = wayButton,
        link = linkButton, back = backButton, clear = clearButton, tabs = tabButtons,
    }
end

--- Opciones → tamaño de letra (QuestPrereqDB.fontSize): rehace los textos fijos y vuelve a pintar las filas.
--- En combate no: se aplica al volver a abrir la ventana.
function MainFrame:ApplyFontSize()
    if not frame or InCombatLockdown() then return end
    local delta = ns.Theme.FontDelta()
    if appliedFontDelta == delta then return end
    appliedFontDelta = delta
    for fs, base in pairs(scaledTexts) do fs:SetFont(base[1], base[2] + delta, base[3]) end
    sizeTabs()
    if sidePanel and scaledTitle then
        ns.Theme.SetFont(sidePanel.title, "title", 0, scaledTitle[1], scaledTitle[2], scaledTitle[3])
    end
    if frame:IsShown() then self:Render() end
end

--- Opciones → escala de la ventana (QuestPrereqDB.scale). Nunca en combate: se aplica al volver a crearla/abrirla.
function MainFrame:ApplyScale()
    if frame and not InCombatLockdown() then frame:SetScale(ns.Options.Clamp(ns.db.scale, "scale")) end
end

function MainFrame:Toggle()
    if InCombatLockdown() then return ns:Print(L["IN_COMBAT"]) end
    if not frame then self:Create() end
    frame:SetShown(not frame:IsShown())
    if frame:IsShown() then self:ApplyScale(); self:ApplyFontSize(); editBox:SetFocus() end
end
