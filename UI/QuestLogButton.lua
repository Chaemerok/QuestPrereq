local _, ns = ...
local L = ns.L

--[[
Registro de misiones del juego: botón "Cadena" a la derecha de "Volver" en los detalles de una misión. Al
pasar el ratón dice en qué paso de su cadena está la misión (Output.ChainTip); al pulsarlo abre la ventana en
el Árbol de esa misión.

Marcos de Blizzard (Interface/AddOns/Blizzard_UIPanels_Game/Mainline/QuestMapFrame.xml/.lua, rama "forever"
de Gethe/wow-ui-source; Forever carga los ficheros Mainline):
  - QuestMapFrame.DetailsFrame.BackFrame.BackButton: el botón "Volver" (UIPanelButtonTemplate, 90x22).
  - QuestMapFrame.DetailsFrame.questID / QuestMapFrame_GetDetailQuestID(): la misión que se está viendo.
No se toca nada de Blizzard: solo se añade un botón hijo del BackFrame (se muestra y se oculta con él), con la
plantilla del juego (UIPanelButtonTemplate) para que vaya a juego con "Volver" (no es la ventana del addon).
Si la estructura cambia en un parche y no se encuentra el botón "Volver", no se añade nada.
]]

local QuestLogButton = {}
ns.QuestLogButton = QuestLogButton

local BUTTON_W, BUTTON_H, GAP = 80, 22, 4
local button = nil

local function backButton()
    local qmf = _G.QuestMapFrame
    local details = qmf and qmf.DetailsFrame
    local back = details and details.BackFrame and details.BackFrame.BackButton
    return back, details
end

--- Misión que se está viendo en los detalles del registro (nil si ninguna).
function QuestLogButton.CurrentQuestId()
    local _, details = backButton()
    local id = details and details.questID
    if type(id) == "number" and id > 0 then return id end
    return nil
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
    local id = QuestLogButton.CurrentQuestId()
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

local function onClick()
    if InCombatLockdown() then return ns:Print(L["IN_COMBAT"]) end
    local id = QuestLogButton.CurrentQuestId()
    if id and ns.MainFrame then ns.MainFrame:OpenQuest(id, false, "tree") end
end

--- Añade el botón (una vez). @return true si está puesto
function QuestLogButton.Install()
    if button then return true end
    local back = backButton()
    if not back then
        ns:Debug("Registro de misiones: no se encuentra QuestMapFrame.DetailsFrame.BackFrame.BackButton")
        return false
    end
    button = CreateFrame("Button", nil, back:GetParent(), "UIPanelButtonTemplate")
    button:SetSize(BUTTON_W, BUTTON_H)
    button:SetPoint("LEFT", back, "RIGHT", GAP, 0)
    button:SetText(L["QUESTLOG_BUTTON"])
    button:SetScript("OnClick", onClick)
    button:SetScript("OnEnter", onEnter)
    button:SetScript("OnLeave", onLeave)
    return true
end

function QuestLogButton.GetButton()
    return button
end
