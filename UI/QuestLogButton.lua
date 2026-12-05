local _, ns = ...
local L = ns.L

--[[
Botón "Cadena" en dos ventanas del juego: a la derecha de "Volver" en los detalles de una misión del registro, y
entre "Aceptar" y "Rechazar" en la ventana de la misión que ofrece un PNJ. Al pasar el ratón dice en qué paso de
su cadena está la misión (Output.ChainTip); al pulsarlo abre la ventana en el Árbol de esa misión.

Marcos de Blizzard (Interface/AddOns/Blizzard_UIPanels_Game/Mainline/QuestMapFrame.xml/.lua, rama "forever"
de Gethe/wow-ui-source; Forever carga los ficheros Mainline):
  - QuestMapFrame.DetailsFrame.BackFrame.BackButton: el botón "Volver" (UIPanelButtonTemplate, 90x22).
  - QuestMapFrame.DetailsFrame.questID / QuestMapFrame_GetDetailQuestID(): la misión que se está viendo.
Ventana del PNJ (Mainline/QuestFrame.xml, rama "forever"): QuestFrameDetailPanel con QuestFrameAcceptButton
(BOTTOMLEFT 6,4) y QuestFrameDeclineButton (BOTTOMRIGHT -6,4) sobre QuestFrame (338 de ancho). La misión que se
ofrece: GetQuestID() (warcraft.wiki.gg: válida tras QUEST_DETAIL y hasta QUEST_FINISHED).
No se toca nada de Blizzard: solo se añade un botón hijo del BackFrame / del DetailPanel (se muestra y se oculta con él), con la
plantilla del juego (UIPanelButtonTemplate) para que vaya a juego con "Volver" (no es la ventana del addon).
Si la estructura cambia en un parche y no se encuentra el botón "Volver", no se añade nada.
]]

local QuestLogButton = {}
ns.QuestLogButton = QuestLogButton

local BUTTON_W, BUTTON_H, GAP = 80, 22, 4
local QUEST_FRAME_Y = 4
local button, offerButton = nil, nil

local function backButton()
    local qmf = _G.QuestMapFrame
    local details = qmf and qmf.DetailsFrame
    local back = details and details.BackFrame and details.BackFrame.BackButton
    return back, details
end

local function validId(id)
    if type(id) == "number" and id > 0 then return id end
    return nil
end

--- Misión que se está viendo en los detalles del registro (nil si ninguna).
function QuestLogButton.CurrentQuestId()
    local _, details = backButton()
    return validId(details and details.questID)
end

--- Misión que ofrece el PNJ en su ventana (nil si ninguna).
function QuestLogButton.OfferedQuestId()
    if type(GetQuestID) ~= "function" then return nil end
    local ok, id = pcall(GetQuestID)
    return ok and validId(id) or nil
end

--- Líneas del tooltip para `questId`: paso de la cadena y cuántas vienen después (si ya se sabe).
function QuestLogButton.TipLines(questId)
    local result = ns:Evaluate(questId)
    if not result then return nil end
    local plan = ns.Plan.Build(result, ns.Provider.GetActive(), ns.PlayerState, { withDone = true })
    local done, total = ns.Plan.Progress(plan)
    local after, truncated = nil, false
    if ns:EnsureFollowerIndex() then
        local r = ns.Followers.Collect(questId, function(id) return ns:FollowersOf(id) end)
        after, truncated = r.count, r.truncated
    end
    return ns.Output.ChainTip(done, total, after, truncated)
end

local function onEnter(self)
    if InCombatLockdown() then return end
    local id = self.questIdOf()
    if not id then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("QuestPrereq")
    for _, line in ipairs(QuestLogButton.TipLines(id) or {}) do
        GameTooltip:AddLine(line, 1, 1, 1, true)
    end
    GameTooltip:AddLine(L["QUESTLOG_HINT"], 0.55, 0.58, 0.64, true)
    GameTooltip:Show()
end

local function onLeave()
    GameTooltip:Hide()
end

local function onClick(self)
    if InCombatLockdown() then return ns:Print(L["IN_COMBAT"]) end
    local id = self.questIdOf()
    if id and ns.MainFrame then ns.MainFrame:OpenQuest(id, false, "tree") end
end

local function newButton(parent, questIdOf)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(BUTTON_W, BUTTON_H)
    b:SetText(L["QUESTLOG_BUTTON"])
    b.questIdOf = questIdOf
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", onEnter)
    b:SetScript("OnLeave", onLeave)
    return b
end

--- Botón en el registro de misiones (una vez). @return true si está puesto
function QuestLogButton.InstallQuestLog()
    if button then return true end
    local back = backButton()
    if not back then
        ns:Debug("Registro de misiones: no se encuentra QuestMapFrame.DetailsFrame.BackFrame.BackButton")
        return false
    end
    button = newButton(back:GetParent(), QuestLogButton.CurrentQuestId)
    button:SetPoint("LEFT", back, "RIGHT", GAP, 0)
    return true
end

--- Botón en la ventana de la misión que ofrece un PNJ (una vez). @return true si está puesto
function QuestLogButton.InstallQuestFrame()
    if offerButton then return true end
    local questFrame, panel = _G.QuestFrame, _G.QuestFrameDetailPanel
    if not (questFrame and panel and _G.QuestFrameAcceptButton) then
        ns:Debug("Ventana de misión del PNJ: no se encuentra QuestFrameDetailPanel")
        return false
    end
    offerButton = newButton(panel, QuestLogButton.OfferedQuestId)
    offerButton:SetPoint("BOTTOM", questFrame, "BOTTOM", 0, QUEST_FRAME_Y)
    return true
end

--- Pone los dos botones. @return true si está el del registro de misiones
function QuestLogButton.Install()
    QuestLogButton.InstallQuestFrame()
    return QuestLogButton.InstallQuestLog()
end

function QuestLogButton.GetButton()
    return button
end

function QuestLogButton.GetOfferButton()
    return offerButton
end
