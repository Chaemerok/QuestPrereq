local ADDON_NAME, ns = ...
local L = ns.L

ns.name = ADDON_NAME
ns.version = C_AddOns and C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version") or "dev"
-- sin empaquetar, el .toc trae la palabra clave del empaquetador (@project-version@) tal cual
if type(ns.version) ~= "string" or ns.version:find("@", 1, true) then ns.version = "dev" end

local DEFAULTS = {
    debug = false,
    tooltip = true,
    showUnavailable = false,   -- mostrar en la búsqueda las misiones de otra raza o clase
    treeRoute = false,         -- árbol: solo la ruta sugerida
    treeAllVariants = false,   -- árbol: mostrar también las alternativas de otra raza o clase
    treeLegend = true,         -- árbol: leyenda de colores desplegada
    listStyle = "cards",       -- lista de resultados: "cards" (tarjetas) | "compact" (una línea)
    listFilter = "all",        -- filtro rápido de los resultados: "all" | "available" | "blocked" | "done"
    recent = {},               -- últimas misiones abiertas en la ventana (IDs, la más reciente primero; máx. 8)
    planByZone = false,        -- "¿Qué falta?": agrupar los pasos por zona
    trackWaypoint = true,      -- seguimiento: poner waypoint al siguiente paso al avanzar
    useTomTom = true,          -- waypoints con TomTom si está instalado (false: siempre la chincheta del juego)
    language = "auto",         -- idioma de los textos: "auto" (el del juego; inglés si no es español) | "enUS" | "esES"
    tracking = {},             -- misiones seguidas por personaje: { ["Nombre-Reino"] = { list = { {questId, keep, ready} } } }
    -- panel de seguimiento (posición, plegado, oculto, escala y opacidad del fondo)
    tracker = { point = "RIGHT", x = -60, y = 120, hide = false, collapsed = false, scale = 1, alpha = 0.9 },
    scale = 1,                 -- escala de la ventana principal
    fontSize = 0,              -- puntos de letra de más (o de menos) en la ventana y el panel de seguimiento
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
        -- objetos para buscar por objeto: hasta que el índice (por tramos) termine, nil y se pone en marcha
        ItemEntries = function()
            local list = provider.GetItemSearchList and provider:GetItemSearchList()
            if not list then
                ns:EnsureRewardIndex()
                list = provider:GetItemSearchList()   -- por si ya terminó (p.ej. con pocos objetos)
            end
            return list
        end,
        ItemName = function(itemId)
            return provider.GetItemName and provider:GetItemName(itemId)
        end,
        NpcName = function(npcId)
            if provider.GetNpcName then
                local name = provider:GetNpcName(npcId)
                if name then return name end
            end
            local npc = provider.GetNpc and provider:GetNpc(npcId)
            return npc and npc.name
        end,
    }
end

--- Busca por nombre (español o inglés), zona, mazmorra, banda o clase. Salvo db.showUnavailable,
--- oculta las misiones que el personaje no puede hacer por raza o clase (el nº va en .hidden).
--- @return lista de coincidencias (ver Search.Find) | nil, "NO_PROVIDER"
local VIA_KEYS = {
    starter = "VIA_NPC_STARTER", ender = "VIA_NPC_ENDER", both = "VIA_NPC_BOTH",
    reward = "VIA_ITEM_REWARD", item = "VIA_ITEM_NEEDED", starts = "VIA_ITEM_STARTS",
}
function ns:Find(text, maxResults)
    local provider = ns.Provider.GetActive()
    if not provider then return nil, "NO_PROVIDER" end
    local filter = nil
    if not self.db.showUnavailable then
        filter = { raceId = ns.PlayerState.GetRaceId(), classId = ns.PlayerState.GetClassId() }
    end
    local matches = ns.Search.Find(provider, text, maxResults or self.db.maxResults, searchResolver(provider), filter)
    -- coincidencia por un PNJ ("Nombre (la da)") o por un objeto ("Molleja de buitre (la pide)")
    for _, m in ipairs(matches) do
        local key = m.viaKind and VIA_KEYS[m.viaKind]
        if key and m.via then m.via = L[key]:format(m.via) end
    end
    return matches
end

--- Resultados de búsqueda agrupados por línea de misiones (Logic/Chains.lua):
--- { {match, depth}, ... } con la final de cada cadena en depth 0 y lo que lleva a ella en depth 1.
function ns:GroupMatches(matches)
    local provider = ns.Provider.GetActive()
    if not provider or not matches then return {} end
    local byId, ids = {}, {}
    for _, m in ipairs(matches) do
        if not byId[m.id] then
            byId[m.id] = m
            ids[#ids + 1] = m.id
        end
    end
    local function prereqs(id)
        local q = provider:GetQuest(id)
        if not q then return nil end
        if not q.preAny then return q.preAll end
        if not q.preAll then return q.preAny end
        local all = {}
        for _, p in ipairs(q.preAll) do all[#all + 1] = p end
        for _, p in ipairs(q.preAny) do all[#all + 1] = p end
        return all
    end
    local function breadcrumbOf(id)
        local q = provider:GetQuest(id)
        return q and q.breadcrumbOf
    end
    local out = {}
    for _, e in ipairs(ns.Chains.Group(ids, prereqs, breadcrumbOf)) do
        out[#out + 1] = { match = byId[e.id], depth = e.depth }
    end
    return out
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

--- Construye en segundo plano (por tramos, un tramo por frame; se para en combate y sigue en la próxima petición) el índice de
--- objetos de QuestieDB (misión → recompensas y objetos para buscar por objeto) y, al terminar, repinta la
--- ficha abierta y repite la búsqueda de la ventana.
local REWARD_INDEX_BUDGET = 2000
local indexing, indexDone = false, false
function ns:EnsureRewardIndex()
    local provider = ns.Provider.GetActive()
    if indexing or indexDone or not (provider and provider.RewardIndexStep) then return end
    indexing = true
    local function step()
        if InCombatLockdown() then indexing = false; return end   -- se sigue en la próxima petición
        local done = provider:RewardIndexStep(REWARD_INDEX_BUDGET)
        if done == nil then indexing, indexDone = false, true; return end  -- ningún proveedor tiene el índice
        if done then
            indexing, indexDone = false, true
            if ns.MainFrame and ns.MainFrame.RefreshDetail then ns.MainFrame:RefreshDetail() end
            if ns.MainFrame and ns.MainFrame.OnItemIndexReady then ns.MainFrame:OnItemIndexReady() end
        else
            C_Timer.After(0, step)
        end
    end
    step()
end

--- Índice de misiones siguientes (Logic/Followers.lua): se construye por tramos la primera vez que hace falta,
--- en pausa durante el combate. Al terminar, la ventana repinta el árbol (MainFrame:OnFollowersReady).
--- @return true si ya está listo
local FOLLOWER_BUDGET = 3000
local followerIndex, followerBuilding = nil, false
function ns:EnsureFollowerIndex()
    if followerIndex and followerIndex.done then return true end
    if followerBuilding then return false end
    local provider = ns.Provider.GetActive()
    if not (provider and provider.GetAllQuestIds and provider.GetQuestPrereqs) then return false end
    followerIndex = ns.Followers.NewIndex(provider:GetAllQuestIds() or {},
        function(id) return provider:GetQuestPrereqs(id) end)
    followerBuilding = true
    local function step()
        if InCombatLockdown() then return C_Timer.After(1, step) end
        if ns.Followers.Step(followerIndex, FOLLOWER_BUDGET) then
            followerBuilding = false
            if ns.MainFrame and ns.MainFrame.OnFollowersReady then ns.MainFrame:OnFollowersReady() end
        else
            C_Timer.After(0, step)
        end
    end
    step()
    return followerIndex.done
end

--- Misiones que tienen a `questId` como previa (nil si no hay o si el índice no está listo).
function ns:FollowersOf(questId)
    return followerIndex and followerIndex.done and ns.Followers.Get(followerIndex, questId) or nil
end

--- Cadena que dibuja el árbol para una misión: la ENTERA (previas y las que van después) si se conoce, con una
--- raíz virtual que une los finales (UI/TreeLayout.lua); si no (índice sin terminar, sin siguientes o cadena
--- demasiado grande), solo sus previas, como antes. Los finales que tu raza/clase no puede hacer se omiten
--- (salvo "ver otras variantes").
--- @return chain, isFull
local MAX_FOLLOWERS, MAX_ENDS = 60, 8
function ns:TreeChain(questId)
    local provider = ns.Provider.GetActive()
    if not provider then return nil, false end
    local P = ns.PlayerState
    if self:EnsureFollowerIndex() then
        local r = ns.Followers.Collect(questId, function(id) return self:FollowersOf(id) end, MAX_FOLLOWERS)
        if #r.ends > 0 and not r.truncated then
            local children = {}
            for _, e in ipairs(r.ends) do
                local c = ns.Requirements.BuildChain(e, provider, P)
                if c and (c.allowed ~= false or self.db.treeAllVariants) then children[#children + 1] = c end
            end
            if #children > 0 and #children <= MAX_ENDS then
                return { virtual = true, groups = { { mode = "all", children = children } } }, true
            end
        end
    end
    return ns.Requirements.BuildChain(questId, provider, P), false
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
function ns:MatchText(m, status)   -- status: el de ns:QuestStatus si ya se tiene
    local text = ("%s %s (%s) [%d]"):format(ns.Output.StatusIcon(status or self:QuestStatus(m.id)),
        m.name, m.level and tostring(m.level) or "?", m.id)
    if m.via then text = text .. " |cff999999- " .. m.via .. "|r" end
    return text
end

---------------------------------------------------------------------------
-- Seguimiento de varias misiones objetivo (Logic/Tracking.lua; panel en UI/Tracker.lua)
---------------------------------------------------------------------------
--- Estado del seguimiento del personaje: { list = { {questId, keep, ready}, ... } } (migra el formato antiguo).
function ns:GetTrackingState()
    local key = ns.PlayerState.GetCharacterKey()
    if not key then return { list = {} } end
    local state = ns.Tracking.Normalize(self.db.tracking[key])
    self.db.tracking[key] = state
    return state
end

--- Entradas seguidas, en orden.
function ns:GetTracked()
    return self:GetTrackingState().list
end

function ns:IsTracking(questId)
    return ns.Tracking.Find(self:GetTrackingState(), questId) ~= nil
end

--- "¿Qué me falta?" para un result de Evaluate. Si es una misión seguida, conserva sus pasos ya hechos.
function ns:BuildPlan(result)
    local entry = ns.Tracking.Find(self:GetTrackingState(), result.quest.id)
    local opts = nil
    if entry then opts = { keep = entry.keep } end
    return ns.Plan.Build(result, ns.Provider.GetActive(), ns.PlayerState, opts)
end

--- "Nombre [id] - Zona (x, y)" de un paso del plan.
local function stepLabel(step)
    local text = ("|cffffd100%s|r [%d]"):format(step.name or "?", step.id)
    if step.starter then text = text .. " - " .. ns.Output.DescribeStarter(step.starter) end
    return text
end

---------------------------------------------------------------------------
-- Waypoints (Logic/Waypoint.lua; TomTom si está, si no la chincheta del juego)
---------------------------------------------------------------------------
local mapIndex = nil
local function getMapIndex()
    mapIndex = mapIndex or ns.Waypoint.BuildIndex(ns.PlayerState.GetAllMaps())
    return mapIndex
end

--- UiMapID de una zona de QuestieDB (AreaId), o nil.
function ns:ResolveMap(areaId)
    local fixed = ns.Overrides.MapForArea(areaId)
    if fixed then return fixed end
    return ns.Waypoint.Resolve(getMapIndex(), ns.PlayerState.GetZoneName(areaId))
end

--- Destino de waypoint de un starter (Logic/Starters.lua), o nil, motivo.
function ns:WaypointTarget(starter)
    return ns.Waypoint.Target(starter, function(areaId) return ns:ResolveMap(areaId) end)
end

--- Punto de waypoint de un enlace de la ficha ({kind, id}): un NPC u objeto del mundo donde está; un objeto
--- (ítem), donde está el primer NPC/objeto que lo suelta con coordenadas (un punto general, no exacto).
--- @return starter (Logic/Starters.lua) con mapa, o nil. Se guarda en caché por sesión.
local wayCache = {}
function ns:WaypointForLink(link)
    if not (link and link.id) then return nil end
    local key = tostring(link.kind) .. ":" .. link.id
    if wayCache[key] ~= nil then return wayCache[key] or nil end
    local provider = ns.Provider.GetActive()
    local found = false
    local function first(starters)
        for _, s in ipairs(ns.Starters.Describe({ starters = starters }, provider, nil)) do
            if s.kind ~= "item" and self:WaypointTarget(s) then return s end
        end
    end
    if provider then
        if link.kind == "npc" then
            found = first({ npcs = { link.id } }) or false
        elseif link.kind == "object" then
            found = first({ objects = { link.id } }) or false
        elseif link.kind == "item" and provider.GetItemSources then
            local src = provider:GetItemSources(link.id)
            found = src and first(src) or false
        elseif link.kind == "quest" then
            -- quien da la misión; si la inicia un objeto, donde se suelta
            local quest = provider:GetQuest(link.id)
            for _, s in ipairs(quest and ns.Starters.Describe(quest, provider, nil) or {}) do
                if s.kind == "item" then
                    found = self:WaypointForLink({ kind = "item", id = s.id }) or false
                elseif self:WaypointTarget(s) then
                    found = s
                end
                if found then break end
            end
        end
    end
    wayCache[key] = found
    return found or nil
end

--- Pone waypoints a una lista de starters (el primero lleva la flecha) y lo dice en el chat.
--- quiet: no avisar si no se puede (seguimiento automático).
function ns:GoTo(starters, quiet)
    if InCombatLockdown() then
        if not quiet then ns:Print(L["IN_COMBAT"]) end
        return nil
    end
    local points, why = {}, nil
    for _, s in ipairs(starters or {}) do
        local t, reason = self:WaypointTarget(s)
        if t then points[#points + 1] = t else why = why or reason end
    end
    if not points[1] then
        if not quiet then ns:Print(L["WAY_NONE"], L["WAY_WHY_" .. (why or "nozone")]) end
        return nil
    end
    local mode, n = ns.PlayerState.SetWaypoints(points, ns.db.useTomTom)
    if not mode then
        if not quiet then ns:Print(L["WAY_NONE"], L["WAY_WHY_" .. tostring(n)] or tostring(n)) end
        return nil
    end
    local first = points[1]
    local where = ("%s (%.1f, %.1f)"):format(first.title or "?", first.x * 100, first.y * 100)
    if mode == "tomtom" and n > 1 then
        ns:Print(L["WAY_ROUTE"], n, where)
    else
        ns:Print(mode == "tomtom" and L["WAY_SET_TOMTOM"] or L["WAY_SET"], where)
    end
    return mode
end

--- ¿Se ponen los waypoints con TomTom? (instalado y elegido en las opciones)
function ns:UseTomTom()
    return ns.db.useTomTom ~= false and ns.PlayerState.HasTomTom()
end

--- Cambia entre TomTom y la chincheta del juego (opción del panel y /qp waymode).
--- /qp opciones y el engranaje de la ventana: abre la página en Opciones → AddOns.
function ns:OpenOptions()
    if InCombatLockdown() then return ns:Print(L["IN_COMBAT"]) end
    if not (ns.Options and ns.Options.Open()) then return ns:Print(L["OPTIONS_UNAVAILABLE"]) end
    return true
end

function ns:SetUseTomTom(value)
    ns.db.useTomTom = value and true or false
    if not ns.db.useTomTom then ns.PlayerState.ClearWaypoints() end
end

--- Nombre del idioma para mostrarlo: "English", "Español" o "Juego (Español)" con "auto".
function ns:LanguageLabel(choice)
    local lang = ns.ResolveLanguage(choice, ns.locale)
    if choice == "auto" then return L["LANGUAGE_AUTO"]:format(ns.LANGUAGE_NAMES[lang]) end
    return ns.LANGUAGE_NAMES[lang]
end

--- Lo que el usuario escribe tras /qp idioma → opción ("auto"|"enUS"|"esES") o nil si no se reconoce.
local LANGUAGE_WORDS = {
    auto = "auto", game = "auto", juego = "auto",
    en = "enUS", enus = "enUS", english = "enUS", ingles = "enUS", ["inglés"] = "enUS",
    es = "esES", eses = "esES", esmx = "esES", spanish = "esES", espanol = "esES", ["español"] = "esES",
}
function ns.ParseLanguage(text)
    return LANGUAGE_WORDS[(text or ""):lower()]
end

--- Cambia la opción de idioma. Los textos se cambian al recargar la interfaz (/reload): se avisa en el chat,
--- ya en el idioma nuevo. @return la opción guardada.
function ns:SetLanguage(choice)
    if not ns.LANGUAGE_NAMES[choice] then choice = "auto" end
    local before = ns.db.language
    ns.db.language = choice
    if choice ~= before then
        local lang = ns.ResolveLanguage(choice, ns.locale)
        local msg = (ns.Translations[lang] or {}).LANGUAGE_RELOAD or ns.Translations.enUS.LANGUAGE_RELOAD
        ns:Print(msg:format(ns:LanguageLabel(choice)))
    end
    if ns.Options and ns.Options.RefreshMenu then ns.Options.RefreshMenu() end
    return choice
end

--- ¿Hay un idioma elegido distinto del que se ve? (hace falta /reload)
function ns:LanguagePending()
    return ns.db ~= nil and ns.ResolveLanguage(ns.db.language, ns.locale) ~= ns.language
end

function ns:PrintWaypointMode()
    if not ns.db.useTomTom then return ns:Print(L["WAYMODE_GAME"]) end
    ns:Print(ns.PlayerState.HasTomTom() and L["WAYMODE_TOMTOM"] or L["WAYMODE_TOMTOM_MISSING"])
end

--- Waypoint a quien da una misión.
function ns:WayToQuest(questId)
    local provider = ns.Provider.GetActive()
    local quest = provider and provider:GetQuest(questId)
    if not quest then return ns:Print(L["NOT_FOUND"], tostring(questId)) end
    local starters = ns.Starters.Describe(quest, provider, ns.PlayerState)
    -- primero uno con destino; si ninguno vale, GoTo dice por qué
    for _, s in ipairs(starters) do
        if self:WaypointTarget(s) then return self:GoTo({ s }) end
    end
    return self:GoTo(starters)
end

--- Seguimiento: waypoint al siguiente paso de una misión seguida (sin questId: la primera). Con TomTom, toda
--- la ruta pendiente con la flecha en el siguiente; si el paso está hecho, a quien lo recoge.
function ns:WayToTracked(questId, quiet)
    local list = self:GetTracked()
    local entry = questId and ns.Tracking.Find(self:GetTrackingState(), questId) or list[1]
    if not entry then
        if not quiet then ns:Print(L["TRACK_NONE"]) end
        return nil
    end
    local result = self:Evaluate(entry.questId)
    if not result then return nil end
    local plan = self:BuildPlan(result)
    local view = ns.Tracking.View(entry, result, plan, ns.Provider.GetActive(), ns.PlayerState)
    local starters = {}
    local nxt = view.next
    if nxt then starters[1] = (nxt.complete and nxt.ender) or nxt.starter end
    if ns:UseTomTom() then
        for _, step in ipairs(plan.steps) do
            if not step.done and step ~= plan.next and step.starter then starters[#starters + 1] = step.starter end
        end
    end
    return self:GoTo(starters, quiet)
end

--- Diagnóstico: de quienes dan misiones, cuántos tienen mapa para un waypoint (y qué zonas no).
--- Recorre todas las misiones: es lento (unos segundos) y solo se usa a mano.
function ns:MapCheck()
    local provider = ns.Provider.GetActive()
    if not provider then return ns:Print(L["NO_PROVIDER"]) end
    local P = ns.PlayerState
    local maps = P.GetAllMaps()
    local starters = {}
    provider:ForEachQuest(function(id)
        local quest = provider:GetQuest(id)
        if quest then
            for _, s in ipairs(ns.Starters.Describe(quest, provider, nil)) do starters[#starters + 1] = s end
        end
    end)
    local cov = ns.Waypoint.StarterCoverage(starters, function(areaId) return ns:ResolveMap(areaId) end)
    local pct = cov.total > 0 and math.floor(cov.ok * 100 / cov.total + 0.5) or 0
    ns:Print(L["MAPCHECK"], #maps, cov.total, cov.ok, pct, cov.noCoords)
    local MAX_SHOWN = 20
    for i, m in ipairs(cov.missing) do
        if i > MAX_SHOWN then
            ns:Print(L["STARTER_MORE"], #cov.missing - MAX_SHOWN)
            break
        end
        ns:Print("  %d %s (%d)", m.id, P.GetZoneName(m.id) or "?", m.count)
    end
end

local function refreshWindow()
    if ns.MainFrame and ns.MainFrame.RefreshQuest then ns.MainFrame:RefreshQuest() end
end

local function refreshTracker()
    if ns.Tracker and ns.Tracker.Refresh then ns.Tracker:Refresh() end
end

function ns:Track(questId)
    local result, err = self:Evaluate(questId)
    if not result then return ns:Print(L[err], tostring(questId)) end
    if result.alreadyDone then return ns:Print(L["ALREADY_DONE"]) end
    local label = stepLabel({ id = questId, name = result.quest.name })
    local plan = ns.Plan.Build(result, ns.Provider.GetActive(), ns.PlayerState)
    local entry, why = ns.Tracking.Add(self:GetTrackingState(), questId, ns.Plan.StepIds(plan), result.status == true)
    if not entry then
        if why == "max" then return ns:Print(L["TRACK_MAX"], ns.Tracking.MAX) end
        return ns:Print(L["TRACK_ALREADY"], label)
    end
    ns:Print(L["TRACK_STARTED"], label)
    if ns.Tracker then ns.Tracker:ShowPanel() end
    refreshWindow()
    refreshTracker()
end

--- Deja de seguir una misión; sin questId, todas.
function ns:Untrack(questId)
    local state = self:GetTrackingState()
    if not state.list[1] then return ns:Print(L["TRACK_NONE"]) end
    local provider = ns.Provider.GetActive()
    local function name(id) return provider and provider:GetQuestName(id) or ("#" .. id) end
    if questId then
        local entry = ns.Tracking.Remove(state, questId)
        if not entry then return ns:Print(L["TRACK_NOT_TRACKED"], name(questId)) end
        ns:Print(L["TRACK_STOPPED"], name(questId))
    else
        wipe(state.list)
        ns:Print(L["TRACK_STOPPED_ALL"])
    end
    refreshWindow()
    refreshTracker()
end

--- Progreso de las misiones seguidas en el chat.
function ns:TrackStatus()
    local list = self:GetTracked()
    if not list[1] then return ns:Print(L["TRACK_NONE"]) end
    for _, entry in ipairs(list) do
        local result = self:Evaluate(entry.questId)
        if result then
            local plan = self:BuildPlan(result)
            local done, total = ns.Plan.Progress(plan)
            ns:Print(L["TRACK_STATUS"], stepLabel({ id = entry.questId, name = result.quest.name }), done, total)
            if plan.next then ns:Print("  " .. L["TRACK_NEXT"], stepLabel(plan.next)) end
        end
    end
end

--- Tras entregar/aceptar/abandonar misiones. El progreso se ve en el panel; al chat solo va lo importante:
--- ya se puede aceptar la objetivo, objetivo completada o imposible (y entonces se deja de seguir).
--- turnedIn = { [questId] = true } entregadas desde la última comprobación.
function ns:CheckTracking(turnedIn)
    local state = self:GetTrackingState()
    local finished, advanced = {}, nil
    for _, entry in ipairs(state.list) do
        local result = self:Evaluate(entry.questId)
        if result then
            local label = stepLabel({ id = entry.questId, name = result.quest.name })
            for _, ev in ipairs(ns.Tracking.Update(entry, result, self:BuildPlan(result), turnedIn)) do
                if ev.kind == "done" then
                    finished[#finished + 1] = entry.questId
                    ns:Print(L["TRACK_TARGET_DONE"], label)
                elseif ev.kind == "blocked" then
                    finished[#finished + 1] = entry.questId
                    ns:Print(L["TRACK_BLOCKED"], label)
                elseif ev.kind == "ready" then
                    ns:Print(L["TRACK_READY"], label)
                elseif ev.kind == "step" then
                    advanced = advanced or entry.questId
                end
            end
        end
    end
    for _, id in ipairs(finished) do ns.Tracking.Remove(state, id) end
    if advanced and ns.db.trackWaypoint and ns:IsTracking(advanced) then ns:WayToTracked(advanced, true) end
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
    elseif cmd == "track" then
        if rest == "" then return ns:TrackStatus() end
        if tonumber(rest) then return ns:Track(tonumber(rest)) end
        return ns:SearchAndShow(rest, ns.Track)
    elseif cmd == "untrack" then
        if rest == "" then return ns:Untrack() end
        if tonumber(rest) then return ns:Untrack(tonumber(rest)) end
        return ns:SearchAndShow(rest, ns.Untrack)
    elseif cmd == "tracker" then
        return ns.Tracker:TogglePanel()
    elseif cmd == "way" then
        if rest == "" then return ns:WayToTracked() end
        if tonumber(rest) then return ns:WayToQuest(tonumber(rest)) end
        return ns:SearchAndShow(rest, ns.WayToQuest)
    elseif cmd == "waymode" then
        local arg = rest:lower()
        if arg == "tomtom" then
            ns:SetUseTomTom(true)
        elseif arg == "game" or arg == "juego" then
            ns:SetUseTomTom(false)
        else
            ns:SetUseTomTom(not ns.db.useTomTom)
        end
        return ns:PrintWaypointMode()
    elseif cmd == "language" or cmd == "lang" or cmd == "idioma" then
        if rest == "" then return ns:Print(L["LANGUAGE_CURRENT"]:format(ns:LanguageLabel(ns.db.language))) end
        local choice = ns.ParseLanguage(rest)
        if not choice then return ns:Print(L["LANGUAGE_UNKNOWN"]) end
        return ns.Options and ns.Options.Set("language", choice) or ns:SetLanguage(choice)
    elseif cmd == "options" or cmd == "opciones" or cmd == "config" then
        return ns:OpenOptions()
    elseif cmd == "mapcheck" then
        return ns:MapCheck()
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

-- Cambios en el registro de misiones (eventos verificados en warcraft.wiki.gg, mainline):
--   QUEST_TURNED_IN(questID, xp, money), QUEST_ACCEPTED(questId), QUEST_REMOVED(questID, wasReplay).
-- La wiki no dice si las marcas de completada ya están al día cuando llega el evento: se comprueba
-- 1 s después, y nunca en combate (se espera a PLAYER_REGEN_ENABLED).
local QUEST_EVENTS = { QUEST_TURNED_IN = true, QUEST_ACCEPTED = true, QUEST_REMOVED = true }
local CHECK_DELAY = 1
local checkPending, waitingCombat, turnedIn = false, false, {}

local function runQuestCheck()
    if InCombatLockdown() then waitingCombat = true; return end
    checkPending = false
    local done = turnedIn
    turnedIn = {}
    ns:CheckTracking(done)
    refreshWindow()
    refreshTracker()
end

local function onQuestEvent(event, questId)
    if event == "QUEST_TURNED_IN" and questId then turnedIn[questId] = true end
    if checkPending then return end
    checkPending = true
    C_Timer.After(CHECK_DELAY, runQuestCheck)
end

events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        QuestPrereqDB = QuestPrereqDB or {}
        applyDefaults(QuestPrereqDB, DEFAULTS)
        ns.db = QuestPrereqDB
        if not ns.LANGUAGE_NAMES[ns.db.language] then ns.db.language = "auto" end
        ns:ApplyLanguage(ns.db.language)
        events:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_LOGIN" then
        ns.Provider.Initialize()
        if ns.Tooltip then ns.Tooltip.Install() end
        if ns.MinimapButton then ns.MinimapButton.Refresh() end
        if ns.QuestLogButton then ns.QuestLogButton.Install() end
        if ns.Options then ns.Options.Register() end
        ns:Print("%s %s", ns.version, L["ADDON_LOADED"])
        for name in pairs(QUEST_EVENTS) do events:RegisterEvent(name) end
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        if ns.Tracker then ns.Tracker:Init() end
    elseif QUEST_EVENTS[event] then
        onQuestEvent(event, arg1)
    elseif event == "PLAYER_REGEN_ENABLED" and waitingCombat then
        waitingCombat = false
        runQuestCheck()
    end
end)
