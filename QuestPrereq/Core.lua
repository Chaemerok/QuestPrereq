local ADDON_NAME, ns = ...
local L = ns.L

ns.name = ADDON_NAME
ns.version = C_AddOns and C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version") or "dev"

local DEFAULTS = {
    debug = false,
    tooltip = true,
    showUnavailable = false,   -- mostrar en la búsqueda las misiones de otra raza o clase
    treeRoute = false,         -- árbol: solo la ruta sugerida
    treeAllVariants = false,   -- árbol: mostrar también las alternativas de otra raza o clase
    listStyle = "cards",       -- lista de resultados: "cards" (tarjetas) | "compact" (una línea)
    maxResults = 8,
    window = { point = "CENTER", x = 0, y = 0, width = 840, height = 540, split = 280 },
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

-- Classic usa los classID 1..11; se recorren hasta 13 (tabla de GetClassInfo en la wiki).
local NUM_CLASS_IDS = 13

--- Traduce zonas y clases a nombres buscables (idioma del cliente + inglés). Ver Search.categoryTags.
local function searchResolver(provider)
    return {
        NumClasses = NUM_CLASS_IDS,
        ZoneNames = function(zoneId)
            local names = {}
            local localName = ns.PlayerState.GetZoneName(zoneId)
            if localName then names[1] = localName end
            for _, alias in ipairs(provider.GetZoneAliases and provider:GetZoneAliases(zoneId) or {}) do
                names[#names + 1] = alias
            end
            return names
        end,
        ClassNames = ns.PlayerState.GetClassNames,
    }
end

--- Busca por nombre (español o inglés), zona, mazmorra, banda o clase. Salvo db.showUnavailable,
--- oculta las misiones que el personaje no puede hacer por raza o clase (el nº va en .hidden).
--- @return lista de coincidencias (ver Search.Find) | nil, "NO_PROVIDER"
function ns:Find(text, maxResults)
    local provider = ns.Provider.GetActive()
    if not provider then return nil, "NO_PROVIDER" end
    local filter = nil
    if not self.db.showUnavailable then
        filter = { raceId = ns.PlayerState.GetRaceId(), classId = ns.PlayerState.GetClassId() }
    end
    return ns.Search.Find(provider, text, maxResults or self.db.maxResults, searchResolver(provider), filter)
end

--- Alterna mostrar/ocultar las misiones de otra raza o clase.
function ns:ToggleUnavailable()
    self.db.showUnavailable = not self.db.showUnavailable
    if ns.MainFrame then ns.MainFrame:RefreshSearch() end
    return self.db.showUnavailable
end

--- Estado rápido de una misión ("done"|"active"|"available"|"blocked"|"unknown"), sin su árbol.
function ns:QuestStatus(questId)
    local provider = ns.Provider.GetActive()
    local quest = provider and provider:GetQuest(questId)
    if not quest then return "unknown" end
    return (ns.Requirements.Status(quest, ns.PlayerState, provider))
end

--- Clase de una misión "de clase" (máscara con una sola clase), o nil.
local function singleClass(mask)
    if not mask then return nil end
    local found
    for classId = 1, NUM_CLASS_IDS do
        if math.floor(mask / 2 ^ (classId - 1)) % 2 == 1 then
            if found then return nil end
            found = classId
        end
    end
    return found
end

--- Modelo de tarjeta (Output.CardModel) de una misión. `memo` se comparte en una misma lista.
function ns:CardFor(questId, memo)
    local provider = ns.Provider.GetActive()
    local quest = provider and provider:GetQuest(questId)
    if not quest then return nil end
    local P = ns.PlayerState
    local status = ns.Requirements.Status(quest, P, provider)
    local classId = singleClass(quest.classes)
    local card = ns.Output.CardModel(quest, {
        status = status,
        playerLevel = P.GetLevel(),
        levelColor = quest.level and P.GetDifficultyColor(quest.level),
        zoneName = quest.zone and P.GetZoneName(quest.zone),
        className = classId and P.GetClassLabel(classId),
        pending = status ~= "done" and ns.Requirements.PendingPrereqs(questId, provider, P, memo) or 0,
        factionName = P.GetFactionName,
    })
    card.id, card.status = questId, status
    return card
end

--- Construye en segundo plano (por tramos, un tramo por frame) el índice misión → objetos de QuestieDB
--- y, al terminar, repinta la ficha abierta.
local REWARD_INDEX_BUDGET = 2000
local indexing = false
function ns:EnsureRewardIndex()
    local provider = ns.Provider.GetActive()
    if indexing or not (provider and provider.RewardIndexStep) then return end
    indexing = true
    local function step()
        if provider:RewardIndexStep(REWARD_INDEX_BUDGET) then
            indexing = false
            if ns.MainFrame and ns.MainFrame.RefreshDetail then ns.MainFrame:RefreshDetail() end
        else
            C_Timer.After(0, step)
        end
    end
    step()
end

--- Filas de la ficha (objetivos y recompensas) de una misión. Pide al servidor los datos que falten:
--- cuando llegan (QUEST_DATA_LOAD_RESULT / ITEM_DATA_LOAD_RESULT) la ventana vuelve a pintar la ficha.
--- Cada misión y cada objeto se piden UNA vez por sesión: si no, repintar → pedir → evento → repintar
--- sería un bucle.
local requestedQuests, requestedItems = {}, {}
local MAX_QUEST_REQUESTS = 3
function ns:DetailRows(questId)
    local provider = ns.Provider.GetActive()
    local quest = provider and provider:GetQuest(questId)
    local P = ns.PlayerState
    if not requestedQuests[questId] then
        requestedQuests[questId] = 1
        P.RequestQuestData(questId)
    end
    local rewards = P.GetQuestRewards(questId)
    -- objetos de recompensa aún sin datos: se vuelve a pedir la misión, con tope (evita el bucle)
    if rewards.pending and requestedQuests[questId] < MAX_QUEST_REQUESTS then
        requestedQuests[questId] = requestedQuests[questId] + 1
        P.RequestQuestData(questId)
    end
    for _, list in ipairs({ rewards.items or {}, rewards.choices or {} }) do
        for _, it in ipairs(list) do
            if it.id and not it.name and not requestedItems[it.id] then
                requestedItems[it.id] = true
                P.RequestItemData(it.id)
            end
        end
    end
    -- El juego no da objetos de muchas misiones fuera del registro: se buscan en QuestieDB.
    if not (rewards.items or rewards.choices) and provider and provider.GetQuestRewardItems then
        local db = provider:GetQuestRewardItems(questId)
        if db and not db.ready then
            ns:EnsureRewardIndex()
            db = provider:GetQuestRewardItems(questId)
        end
        if db and db.ready then
            rewards.dbItems = db.items
        elseif db then
            rewards.dbLoading = true
        end
    end
    local function entityName(method)
        return function(id)
            local e = provider and provider[method] and provider[method](provider, id)
            return e and e.name
        end
    end
    local details = provider and provider.GetQuestDetails and provider:GetQuestDetails(questId)
    -- dónde se consigue (y, si la inicia un objeto, quién lo suelta) y dónde se entrega
    local starts = quest and ns.Starters.Describe(quest, provider, P) or {}
    for _, s in ipairs(starts) do
        if s.kind == "item" and provider and provider.GetItemSources then
            local src = provider:GetItemSources(s.id)
            if src then s.drops = ns.Starters.Describe({ starters = src }, provider, P) end
        end
    end
    local ends = details and details.enders and ns.Starters.Describe({ starters = details.enders }, provider, P) or {}
    return ns.Output.DetailRows(quest, details, rewards, P.GetQuestProgress(questId), {
            where = { starts = starts, ends = ends },
            itemIcon = P.GetItemIcon,
            npcName = entityName("GetNpc"),
            objectName = entityName("GetObject"),
            itemName = function(id) return provider and provider:GetItemName(id) end,
            factionName = P.GetFactionName,
            money = P.FormatMoney,
        })
end

--- Texto de una coincidencia para listas: "[icono] Nombre (nivel) [id] - Zona".
function ns:MatchText(m)
    local text = ("%s %s (%s) [%d]"):format(ns.Output.StatusIcon(self:QuestStatus(m.id)),
        m.name, m.level and tostring(m.level) or "?", m.id)
    if m.via then text = text .. " |cff999999- " .. m.via .. "|r" end
    return text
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
        if matches.hidden and matches.hidden > 0 then ns:Print(L["HIDDEN_COUNT"], matches.hidden) end
        return ns:Print(L["NOT_FOUND"], text)
    elseif #matches == 1 then
        return show(self, matches[1].id)
    end

    ns:Print(L["MULTIPLE_FOUND"], matches.total or #matches, text, #matches)
    for _, m in ipairs(matches) do
        ns:Print("  " .. ns:MatchText(m))
    end
    ns:Print(L["PICK_ONE"])
    if matches.hidden and matches.hidden > 0 then ns:Print(L["HIDDEN_COUNT"], matches.hidden) end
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
    elseif cmd == "all" then
        return ns:Print(ns:ToggleUnavailable() and L["UNAVAILABLE_SHOWN"] or L["UNAVAILABLE_HIDDEN"])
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
