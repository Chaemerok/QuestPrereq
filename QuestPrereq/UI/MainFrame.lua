local _, ns = ...
local L = ns.L

--[[
Ventana (Fase 2): buscador con autocompletado + árbol plegable de requisitos.

- Al escribir (≥ MIN_CHARS), tras una pausa corta, se listan las coincidencias.
- Clic en una misión (coincidencia, misión previa, excluyente, breadcrumb) → muestra sus requisitos.
  El botón "<" vuelve a la anterior.
- [+]/[-] pliega o despliega la cadena de una misión previa.

Las filas salen de Output.ToRows (puro, testeado); aquí solo se pintan.
Nada de esto es un frame protegido, pero por la regla del addon no se abre ni se busca en combate.
]]

local MainFrame = {}
ns.MainFrame = MainFrame

local ROW_HEIGHT = 16
local INDENT = 14
local TOGGLE_SIZE = 14
local CONTENT_WIDTH = 430
local MIN_CHARS = 3
local TYPE_DELAY = 0.25 -- segundos sin teclear antes de buscar

local frame, editBox, backButton, scroll, content
local rowPool = {}
local searchTimer

-- Estado de lo que se muestra
local view = { kind = "empty" }   -- kind: "empty" | "message" | "matches" | "quest"
local history = {}                -- IDs de misiones visitadas antes de la actual

---------------------------------------------------------------------------
-- Filas
---------------------------------------------------------------------------
local function onRowClick(self)
    local row = self.data
    if row and row.questId and row.kind ~= "header" then MainFrame:OpenQuest(row.questId, true) end
end

local function onToggleClick(self)
    local row = self:GetParent().data
    if not (row and row.collapsible and view.kind == "quest") then return end
    view.expanded[row.key] = not row.expanded
    MainFrame:Render()
end

local function createRow(i)
    local b = CreateFrame("Button", nil, content)
    b:SetHeight(ROW_HEIGHT)
    b:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
    b:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -(i - 1) * ROW_HEIGHT)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", onRowClick)

    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    b.highlight = hl

    local toggle = CreateFrame("Button", nil, b)
    toggle:SetSize(TOGGLE_SIZE, TOGGLE_SIZE)
    toggle:RegisterForClicks("LeftButtonUp")
    toggle:SetScript("OnClick", onToggleClick)
    toggle.label = toggle:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    toggle.label:SetAllPoints()
    b.toggle = toggle

    local label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetHeight(ROW_HEIGHT)
    label:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    label:SetJustifyH("LEFT")
    b.label = label

    rowPool[i] = b
    return b
end

local function fillRow(b, row)
    b.data = row
    local x = 4 + (row.depth or 0) * INDENT
    b.toggle:ClearAllPoints()
    b.toggle:SetPoint("LEFT", b, "LEFT", x, 0)
    if row.collapsible then
        b.toggle.label:SetText(row.expanded and "[-]" or "[+]")
        b.toggle:Show()
    else
        b.toggle:Hide()
    end
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", b, "LEFT", x + TOGGLE_SIZE + 2, 0)
    b.label:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    b.label:SetText(row.text and ns.Output.RowText(row) or "")
    -- solo las filas que llevan a otra misión se resaltan al pasar el ratón
    if row.questId and row.kind ~= "header" then b.highlight:Show() else b.highlight:Hide() end
    b:Show()
end

local function matchRows(matches, query)
    local rows = {
        { kind = "header", depth = 0, state = ns.Output.NO_ICON,
          text = L["MULTIPLE_FOUND"]:format(matches.total or #matches, query, #matches) },
    }
    for _, m in ipairs(matches) do
        rows[#rows + 1] = { kind = "match", depth = 0, state = ns.Output.NO_ICON, questId = m.id,
                            text = ("%s (%s) [%d]"):format(m.name, m.level and tostring(m.level) or "?", m.id) }
    end
    return rows
end

--- Filas de lo que se está mostrando (también lo usan los tests).
function MainFrame:GetRows()
    if view.kind == "quest" then
        return ns.Output.ToRows(view.result, view.expanded)
    elseif view.kind == "matches" then
        return matchRows(view.matches, view.query)
    elseif view.kind == "message" then
        return { { kind = "header", depth = 0, state = ns.Output.NO_ICON, text = view.text } }
    end
    return {}
end

function MainFrame:Render()
    if not frame then return end
    local rows = self:GetRows()
    for i, row in ipairs(rows) do
        fillRow(rowPool[i] or createRow(i), row)
    end
    for i = #rows + 1, #rowPool do rowPool[i]:Hide() end
    content:SetHeight(math.max(1, #rows * ROW_HEIGHT))
    if #history > 0 then backButton:Enable() else backButton:Disable() end
end

---------------------------------------------------------------------------
-- Navegación
---------------------------------------------------------------------------
local function showMessage(text)
    view = { kind = "message", text = text }
    MainFrame:Render()
end

--- Muestra los requisitos de una misión. pushHistory: guardar la actual para el botón "<".
function MainFrame:OpenQuest(questId, pushHistory)
    if InCombatLockdown() then return ns:Print(L["IN_COMBAT"]) end
    if not frame then self:Create() end
    local result, err = ns:Evaluate(questId)
    if not result then
        showMessage(L[err]:format(tostring(questId)))
    else
        if pushHistory and view.kind == "quest" and view.questId ~= questId then
            history[#history + 1] = view.questId
        elseif not pushHistory then
            wipe(history)
        end
        view = { kind = "quest", questId = questId, result = result, expanded = {} }
        scroll:SetVerticalScroll(0)
        self:Render()
    end
    frame:Show()
end

function MainFrame:Back()
    local id = table.remove(history)
    if not id then return end
    local result = ns:Evaluate(id)
    if not result then return end
    view = { kind = "quest", questId = id, result = result, expanded = {} }
    scroll:SetVerticalScroll(0)
    self:Render()
end

--- Busca el texto. submit = true (Enter): si hay una sola coincidencia, la abre directamente.
function MainFrame:Search(text, submit)
    if InCombatLockdown() then return end
    text = strtrim(text or "")
    if text == "" then return end
    if submit and tonumber(text) then return self:OpenQuest(tonumber(text)) end

    local matches, err = ns:Find(text)
    if not matches then return showMessage(L[err]) end
    if #matches == 0 then
        return showMessage(L["NOT_FOUND"]:format(text))
    elseif #matches == 1 and submit then
        return self:OpenQuest(matches[1].id)
    end
    view = { kind = "matches", matches = matches, query = text }
    scroll:SetVerticalScroll(0)
    self:Render()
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
end

function MainFrame:Create()
    if frame then return end
    frame = CreateFrame("Frame", "QuestPrereqFrame", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(CONTENT_WIDTH + 50, 460)
    local w = ns.db.window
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

    backButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    backButton:SetSize(28, 22)
    backButton:SetPoint("TOPLEFT", 12, -32)
    backButton:SetText("<")
    backButton:SetScript("OnClick", function() MainFrame:Back() end)
    backButton:Disable()

    editBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    editBox:SetSize(300, 22)
    editBox:SetPoint("LEFT", backButton, "RIGHT", 10, 0)
    editBox:SetAutoFocus(false)
    editBox:SetScript("OnTextChanged", onTextChanged)
    editBox:SetScript("OnEnterPressed", function(box)
        if searchTimer then searchTimer:Cancel(); searchTimer = nil end
        box:ClearFocus()
        MainFrame:Search(box:GetText(), true)
    end)
    editBox:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    self.editBox = editBox

    local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    button:SetSize(80, 22)
    button:SetPoint("LEFT", editBox, "RIGHT", 6, 0)
    button:SetText(L["SEARCH"])
    button:SetScript("OnClick", function() editBox:GetScript("OnEnterPressed")(editBox) end)

    scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -62)
    scroll:SetPoint("BOTTOMRIGHT", -32, 12)

    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(CONTENT_WIDTH, 1)
    scroll:SetScrollChild(content)

    showMessage(L["WINDOW_HINT"])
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
