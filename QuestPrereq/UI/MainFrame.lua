local _, ns = ...
local L = ns.L

--[[
Ventana principal: dos paneles.

  Izquierda : buscador con autocompletado + lista de resultados (icono completada / pendiente).
  Derecha   : la misión elegida, con pestañas
                Requisitos  → filas de Output.ToRows (árbol de texto plegable con [+]/[-])
                Árbol       → diagrama de cajas y líneas (disposición en UI/TreeLayout.lua, pura)
                ¿Qué falta? → filas de Output.PlanRows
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
local MIN_LEFT, MIN_RIGHT = 180, 320                       -- anchura mínima de cada panel
local MARGIN, GAP, TOP = 10, 8, 28                         -- márgenes, hueco del separador, barra de título
local FONT_BUMP = 1                                        -- puntos de letra por encima de las del juego
local ROW_HEIGHT = 18
local LIST_ROW_HEIGHT = 20
local INDENT = 14
local TOGGLE_SIZE = 14
local MIN_CHARS = 3
local TYPE_DELAY = 0.25
local WINDOW_RESULTS = 200     -- coincidencias que se listan en la ventana (el chat usa db.maxResults)
-- Diagrama
local NODE_W, NODE_H = 170, 42
local ANY_W, ANY_H = 64, 18
local COL_W, ROW_H = 190, 70
local TREE_PAD = 16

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
    pending = { bg = { 0.25, 0.08, 0.08, 0.90 }, border = { 0.90, 0.30, 0.30 }, line = { 0.75, 0.75, 0.75, 0.8 } },
    unknown = { bg = { 0.15, 0.15, 0.15, 0.90 }, border = { 0.60, 0.60, 0.60 }, line = { 0.60, 0.60, 0.60, 0.8 } },
    any     = { bg = { 0.05, 0.05, 0.05, 0.95 }, border = { 0.70, 0.70, 1.00 }, line = { 0.70, 0.70, 1.00, 0.8 } },
}

local frame, editBox, listScroll, listContent, unavailableButton
local leftPanel, rightPanel, splitter
local leftW, rightW = 280, 530 -- se recalculan en applyLayout()
local titleText, subtitleText, backButton, linkButton, copyBox
local tabButtons = {}
local rowScroll, rowContent, treeScroll, treeContent, treeHint
local listPool, rowPool, nodePool, linePool = {}, {}, {}, {}
local searchTimer

-- Estado
local matchState = { kind = "hint" }   -- kind: "hint" | "message" | "matches"
local view = nil                        -- { questId, result, expanded, plan, layout }
local currentTab = "reqs"               -- "reqs" | "tree" | "plan"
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
local function createTextRow(parent, pool, i, height, onClick, withToggle)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(height)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(i - 1) * height)
    b:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, -(i - 1) * height)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", onClick)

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
    if row.questId and row.kind ~= "header" then b.highlight:Show() else b.highlight:Hide() end
    b:Show()
end

local function onRowClick(self)
    local row = self.data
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

local function renderList()
    local rows = MainFrame:GetMatchRows()
    for i, row in ipairs(rows) do
        local b = listPool[i] or createTextRow(listContent, listPool, i, LIST_ROW_HEIGHT, onRowClick, false)
        fillTextRow(b, row, row.text)
    end
    for i = #rows + 1, #listPool do listPool[i]:Hide() end
    listContent:SetHeight(math.max(1, #rows * LIST_ROW_HEIGHT))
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
        return ns.Output.PlanRows(view.result, view.plan)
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
-- Panel derecho: diagrama
---------------------------------------------------------------------------
local function nodeColors(node)
    if node.kind == "any" then return COLORS.any end
    if node.unknown then return COLORS.unknown end
    if node.completed then return COLORS.done end
    if node.inLog then return COLORS.inLog end
    return COLORS.pending
end

local function nodeState(node)
    if node.completed then return true end
    if node.unknown then return nil end
    return false
end

local function onNodeEnter(self)
    local node = self.node
    if not node or node.kind == "any" then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(("%s [%d]"):format(node.name or "?", node.id))
    local status = L["TREE_PENDING"]
    if node.completed then status = L["ALREADY_DONE"]
    elseif node.inLog then status = L["IN_LOG"]
    elseif node.unknown then status = L["CHAIN_NO_DATA"] end
    GameTooltip:AddLine(status, 1, 1, 1, true)
    -- quién la da y dónde
    local provider = ns.Provider.GetActive()
    local quest = provider and provider:GetQuest(node.id)
    if quest and ns.Starters then
        local s = ns.Starters.Describe(quest, provider, ns.PlayerState)[1]
        if s then GameTooltip:AddLine(L["STARTED_BY"] .. " " .. ns.Output.DescribeStarter(s), 0.8, 0.8, 0.8, true) end
    end
    if node.kind ~= "target" then GameTooltip:AddLine(L["TREE_CLICK"], 0.5, 0.8, 1) end
    GameTooltip:Show()
end

local function onNodeClick(self)
    local node = self.node
    if node and node.kind ~= "any" and node.kind ~= "target" then MainFrame:OpenQuest(node.id, true) end
end

local function getNodeBox(i)
    local box = nodePool[i]
    if box then return box end
    box = CreateFrame("Button", nil, treeContent, "BackdropTemplate")
    box:RegisterForClicks("LeftButtonUp")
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
    line = treeContent:CreateLine(nil, "BACKGROUND")
    line:SetThickness(2)
    linePool[i] = line
    return line
end

--- Disposición del diagrama de la misión actual (también la usan los tests).
function MainFrame:GetTreeLayout()
    if not view then return nil end
    view.layout = view.layout or ns.TreeLayout.Build(view.result.chain)
    return view.layout
end

local function renderTree()
    local layout = MainFrame:GetTreeLayout()
    if not layout then return end
    local contentW = layout.cols * COL_W - (COL_W - NODE_W) + TREE_PAD * 2
    local contentH = layout.rows * ROW_H - (ROW_H - NODE_H) + TREE_PAD * 2
    local viewW = rightW - 8
    -- centrar si cabe de ancho
    local offsetX = TREE_PAD + math.max(0, (viewW - contentW) / 2)
    treeContent:SetSize(math.max(contentW, viewW), math.max(contentH, 1))

    for i, node in ipairs(layout.nodes) do
        local box = getNodeBox(i)
        box.node = node
        box:ClearAllPoints()
        local w, h = NODE_W, NODE_H
        if node.kind == "any" then w, h = ANY_W, ANY_H end
        local cx = offsetX + node.col * COL_W + NODE_W / 2
        local cy = TREE_PAD + node.row * ROW_H + NODE_H / 2
        box:SetSize(w, h)
        box:SetPoint("CENTER", treeContent, "TOPLEFT", cx, -cy)
        backdrop(box, nodeColors(node))
        if node.kind == "any" then
            box.label:SetText(L["TREE_ANY"])
        else
            local text = ("%s %s"):format(ns.Output.Icon(nodeState(node)), node.name or ("#" .. node.id))
            if node.kind == "target" then text = "|cffffd100" .. text .. "|r" end
            box.label:SetText(text)
        end
        box:Show()
    end
    for i = #layout.nodes + 1, #nodePool do nodePool[i]:Hide() end

    for i, e in ipairs(layout.edges) do
        local line = getLine(i)
        local from, to = nodePool[e.from], nodePool[e.to]
        line:ClearAllPoints()
        line:SetStartPoint("BOTTOM", from, 0, 0)
        line:SetEndPoint("TOP", to, 0, 0)
        local c = nodeColors(layout.nodes[e.from]).line
        line:SetColorTexture(c[1], c[2], c[3], c[4])
        line:Show()
    end
    for i = #layout.edges + 1, #linePool do linePool[i]:Hide() end
end

-- Arrastrar el fondo del diagrama para moverse; la rueda desplaza en vertical.
local function clampScroll(sf, h, v)
    h = math.max(0, math.min(h, sf:GetHorizontalScrollRange()))
    v = math.max(0, math.min(v, sf:GetVerticalScrollRange()))
    sf:SetHorizontalScroll(h)
    sf:SetVerticalScroll(v)
end

local function onTreeDragUpdate(sf)
    local x, y = GetCursorPosition()
    local scale = sf:GetEffectiveScale()
    local d = sf.drag
    clampScroll(sf, d.h - (x - d.x) / scale, d.v + (y - d.y) / scale)
end

---------------------------------------------------------------------------
-- Render general
---------------------------------------------------------------------------
local function updateHeader()
    if view then
        local q = view.result.quest
        titleText:SetText(("%s %s"):format(ns.Output.Icon(view.result.alreadyDone and true or false), q.name or "?"))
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
    rowScroll:SetShown(view ~= nil and not showTree)
    treeScroll:SetShown(showTree)
    treeHint:SetShown(showTree)
    if view then
        if showTree then renderTree() else renderRows() end
    end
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
    treeScroll:SetHorizontalScroll(0)
    treeScroll:SetVerticalScroll(0)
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
    self:Render()
end

function MainFrame:GetTab()
    return currentTab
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

--- Repite la última búsqueda (p.ej. tras cambiar "mostrar de otra raza/clase").
function MainFrame:RefreshSearch()
    if frame and matchState.query then self:Search(matchState.query, false) end
end

--- Muestra la URL de Wowhead de la misión, seleccionada para copiarla con Ctrl+C.
function MainFrame:ShowLink(questId)
    if InCombatLockdown() then return ns:Print(L["IN_COMBAT"]) end
    if not frame then self:Create() end
    if not view or view.questId ~= questId then self:OpenQuest(questId) end
    local url = ns.Output.WowheadURL(questId)
    copyBox.url = url
    copyBox.questId = questId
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
    tab:SetSize(110, 24)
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
        ns:Debug("Iconos: OK=%s X=%s ?=%s", tostring(chosen[true]), tostring(chosen[false]), tostring(chosen.unknown))
    end

    ---------------- Panel izquierdo ----------------
    local left = createPanel(frame)
    left:SetPoint("TOPLEFT", MARGIN, -TOP)
    left:SetPoint("BOTTOMLEFT", MARGIN, MARGIN)
    leftPanel = left

    editBox = CreateFrame("EditBox", nil, left, "InputBoxTemplate")
    editBox:SetHeight(22)
    editBox:SetPoint("TOPLEFT", 14, -8)
    editBox:SetPoint("TOPRIGHT", -10, -8)
    editBox:SetAutoFocus(false)
    editBox:SetScript("OnTextChanged", onTextChanged)
    editBox:SetScript("OnEnterPressed", function(box)
        if searchTimer then searchTimer:Cancel(); searchTimer = nil end
        box:ClearFocus()
        MainFrame:Search(box:GetText(), true)
    end)
    editBox:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    self.editBox = editBox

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
    createTab(right, "plan", L["PLAN_BUTTON"], tTree)

    -- Contenido: filas de texto
    rowScroll = CreateFrame("ScrollFrame", nil, right, "UIPanelScrollFrameTemplate")
    rowScroll:SetPoint("TOPLEFT", 6, -80)
    rowScroll:SetPoint("BOTTOMRIGHT", -26, 36)
    rowContent = CreateFrame("Frame", nil, rowScroll)
    rowContent:SetSize(rightW - 40, 1)
    rowScroll:SetScrollChild(rowContent)

    -- Contenido: diagrama (sin barras; se mueve arrastrando y con la rueda)
    treeScroll = CreateFrame("ScrollFrame", nil, right)
    treeScroll:SetPoint("TOPLEFT", 4, -80)
    treeScroll:SetPoint("BOTTOMRIGHT", -4, 36)
    treeContent = CreateFrame("Frame", nil, treeScroll)
    treeContent:SetSize(1, 1)
    treeScroll:SetScrollChild(treeContent)
    treeScroll:EnableMouseWheel(true)
    treeScroll:SetScript("OnMouseWheel", function(sf, delta)
        clampScroll(sf, sf:GetHorizontalScroll(), sf:GetVerticalScroll() - delta * 40)
    end)
    treeScroll:SetScript("OnMouseDown", function(sf, button)
        if button ~= "LeftButton" then return end
        local x, y = GetCursorPosition()
        sf.drag = { x = x, y = y, h = sf:GetHorizontalScroll(), v = sf:GetVerticalScroll() }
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
