local _, ns = ...
local L = ns.L

--[[
Ventana básica (Fase 1): buscador + texto con el resultado.
Fase 2 (ver docs/ROADMAP.md): lista clicable de coincidencias y árbol plegable.
]]

local MainFrame = {}
ns.MainFrame = MainFrame

local frame, editBox, text, scroll

local function savePosition()
    local point, _, _, x, y = frame:GetPoint()
    ns.db.window.point, ns.db.window.x, ns.db.window.y = point, x, y
end

local function create()
    frame = CreateFrame("Frame", "QuestPrereqFrame", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(460, 420)
    local w = ns.db.window
    frame:SetPoint(w.point or "CENTER", UIParent, w.point or "CENTER", w.x or 0, w.y or 0)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); savePosition() end)
    frame:SetFrameStrata("DIALOG")
    frame:Hide()
    tinsert(UISpecialFrames, "QuestPrereqFrame") -- cerrar con Escape

    frame.TitleText:SetText("QuestPrereq")

    editBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    editBox:SetSize(320, 22)
    editBox:SetPoint("TOPLEFT", 18, -34)
    editBox:SetAutoFocus(false)
    editBox:SetScript("OnEnterPressed", function(self)
        local q = strtrim(self:GetText() or "")
        self:ClearFocus()
        if q ~= "" then
            if tonumber(q) then ns:ShowQuestById(tonumber(q)) else ns:SearchAndShow(q) end
        end
    end)
    editBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    button:SetSize(90, 22)
    button:SetPoint("LEFT", editBox, "RIGHT", 8, 0)
    button:SetText(L["SEARCH"])
    button:SetScript("OnClick", function() editBox:GetScript("OnEnterPressed")(editBox) end)

    scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -64)
    scroll:SetPoint("BOTTOMRIGHT", -32, 12)

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(410, 1)
    scroll:SetScrollChild(content)

    text = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT", 4, -4)
    text:SetWidth(400)
    text:SetJustifyH("LEFT")
    text:SetSpacing(2)
end

local function setText(s)
    if not frame then create() end
    text:SetText(s)
    text:GetParent():SetHeight(text:GetStringHeight() + 8)
    scroll:SetVerticalScroll(0)
    frame:Show()
end

function MainFrame:Toggle()
    if InCombatLockdown() then return ns:Print(L["IN_COMBAT"]) end
    if not frame then create() end
    frame:SetShown(not frame:IsShown())
    if frame:IsShown() then editBox:SetFocus() end
end

function MainFrame:ShowResult(result)
    setText(table.concat(ns.Output.ToLines(result), "\n"))
end

function MainFrame:ShowMatches(matches)
    local lines = { L["MULTIPLE_FOUND"]:format(matches.total or #matches, editBox and editBox:GetText() or "", #matches) }
    for _, m in ipairs(matches) do
        lines[#lines + 1] = ("  [%d] %s (%s)"):format(m.id, m.name, m.level and tostring(m.level) or "?")
    end
    setText(table.concat(lines, "\n"))
end
