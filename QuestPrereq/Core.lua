local ADDON_NAME, ns = ...
local L = ns.L

ns.name = ADDON_NAME
ns.version = C_AddOns and C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version") or "dev"

local DEFAULTS = {
    debug = false,
    tooltip = true,
    maxResults = 8,
    window = { point = "CENTER", x = 0, y = 0 },
    minimap = { angle = 225, hide = false },
}

---------------------------------------------------------------------------
-- Utilidades de salida
---------------------------------------------------------------------------
local PREFIX = "|cff33ff99QuestPrereq|r: "

function ns:Print(msg, ...)
    if select("#", ...) > 0 then msg = msg:format(...) end
    DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. tostring(msg))
end

function ns:Debug(msg, ...)
    if not (self.db and self.db.debug) then return end
    if select("#", ...) > 0 then msg = msg:format(...) end
    DEFAULT_CHAT_FRAME:AddMessage("|cff999999[QP debug]|r " .. tostring(msg))
end

local function applyDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(target[k]) ~= "table" then target[k] = {} end
            applyDefaults(target[k], v)
        elseif target[k] == nil then
            target[k] = v
        end
    end
end

---------------------------------------------------------------------------
-- Acción principal: buscar y mostrar
---------------------------------------------------------------------------
--- Evalúa una misión para el personaje actual.
--- @return table|nil result, string|nil clave de L con el motivo del fallo
function ns:Evaluate(questId)
    local provider = ns.Provider.GetActive()
    if not provider then return nil, "NO_PROVIDER" end
    local quest = provider:GetQuest(questId)
    if not quest then return nil, "NOT_FOUND" end
    return ns.Requirements.Evaluate(quest, ns.PlayerState, provider)
end

--- Busca por nombre. @return lista de coincidencias (ver Search.Find) | nil, "NO_PROVIDER"
function ns:Find(text)
    local provider = ns.Provider.GetActive()
    if not provider then return nil, "NO_PROVIDER" end
    return ns.Search.Find(provider, text, self.db.maxResults)
end

--- "¿Qué me falta?" para un result de Evaluate.
function ns:BuildPlan(result)
    return ns.Plan.Build(result, ns.Provider.GetActive(), ns.PlayerState)
end

-- Acciones del slash command: salida al chat (y a la ventana si ya está abierta).
function ns:ShowQuestById(questId)
    local result, err = self:Evaluate(questId)
    if not result then return ns:Print(L[err], tostring(questId)) end
    ns.Output.ToChat(result)
    if ns.MainFrame and ns.MainFrame:IsShown() then ns.MainFrame:OpenQuest(questId) end
end

function ns:ShowPlanById(questId)
    local result, err = self:Evaluate(questId)
    if not result then return ns:Print(L[err], tostring(questId)) end
    for _, line in ipairs(ns.Output.RowsToLines(ns.Output.PlanRows(result, self:BuildPlan(result)))) do
        DEFAULT_CHAT_FRAME:AddMessage(line)
    end
end

--- Busca `text` y aplica `show(self, id)` (por defecto ShowQuestById) si hay una sola coincidencia.
function ns:SearchAndShow(text, show)
    show = show or self.ShowQuestById
    local matches, err = self:Find(text)
    if not matches then return ns:Print(L[err]) end
    if #matches == 0 then
        return ns:Print(L["NOT_FOUND"], text)
    elseif #matches == 1 then
        return show(self, matches[1].id)
    end

    ns:Print(L["MULTIPLE_FOUND"], matches.total or #matches, text, #matches)
    for _, m in ipairs(matches) do
        ns:Print("  [%d] %s (%s)", m.id, m.name, m.level and tostring(m.level) or "?")
    end
    ns:Print(L["PICK_ONE"])
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
SLASH_QUESTPREREQ1 = "/qp"
SLASH_QUESTPREREQ2 = "/questprereq"
SlashCmdList["QUESTPREREQ"] = function(input)
    input = strtrim(input or "")

    if InCombatLockdown() then return ns:Print(L["IN_COMBAT"]) end

    if input == "" then
        if ns.MainFrame then return ns.MainFrame:Toggle() end
        return ns:Print(L["USAGE"])
    end

    local cmd, rest = input:match("^(%S+)%s*(.-)$")
    cmd = cmd:lower()

    if cmd == "debug" then
        ns.db.debug = not ns.db.debug
        return ns:Print(ns.db.debug and L["DEBUG_ON"] or L["DEBUG_OFF"])
    elseif cmd == "minimap" then
        return ns.MinimapButton.Toggle()
    elseif cmd == "tooltip" then
        ns.db.tooltip = not ns.db.tooltip
        return ns:Print(ns.db.tooltip and L["TOOLTIP_ON"] or L["TOOLTIP_OFF"])
    elseif cmd == "help" or cmd == "?" then
        return ns:Print(L["USAGE"])
    elseif cmd == "wowhead" and rest ~= "" then
        local function link(_, id) ns.MainFrame:ShowLink(id) end
        if tonumber(rest) then return link(ns, tonumber(rest)) end
        return ns:SearchAndShow(rest, link)
    elseif cmd == "plan" and rest ~= "" then
        if tonumber(rest) then return ns:ShowPlanById(tonumber(rest)) end
        return ns:SearchAndShow(rest, ns.ShowPlanById)
    elseif cmd == "id" and tonumber(rest) then
        return ns:ShowQuestById(tonumber(rest))
    elseif tonumber(input) then
        return ns:ShowQuestById(tonumber(input))
    end

    ns:SearchAndShow(input)
end

---------------------------------------------------------------------------
-- Eventos
---------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        QuestPrereqDB = QuestPrereqDB or {}
        applyDefaults(QuestPrereqDB, DEFAULTS)
        ns.db = QuestPrereqDB
        events:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_LOGIN" then
        ns.Provider.Initialize()
        if ns.Tooltip then ns.Tooltip.Install() end
        if ns.MinimapButton then ns.MinimapButton.Refresh() end
        ns:Print("%s %s", ns.version, L["ADDON_LOADED"])
    end
end)
