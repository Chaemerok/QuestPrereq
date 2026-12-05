local _, ns = ...

--[[
Adaptador sobre la librería QuestieDB (addon independiente, `## OptionalDeps: QuestieDB`).
API pública documentada: https://github.com/Questie/QuestieDB/blob/master/docs/api.md
Nombres de campo: src/types/Quest.t.lua de QuestieDB.

Este addon NO incluye ni copia datos de QuestieDB: solo los lee en tiempo de ejecución,
así que la licencia de QuestieDB no condiciona la nuestra.

Semántica de QuestieDB que hay que respetar (docs/api.md, "Nil and empty semantics"):
  * campo numérico ausente → 0 (nunca nil) en una misión que existe → aquí se pasa a nil
  * tabla vacía → nil;  par {0, 0} → nil
  * ID desconocido → GetAll devuelve nil
  * las máscaras de raza pueden pasar de 32 bits (Skyborne = bits 32 y 33):
    nada de bit.band y nada de deducir el bit como raceId - 1; se usa Enum.raceMaskById.
El idioma de los nombres lo elige QuestieDB solo con GetLocale(); no hay que llamar a SetLocale.
]]

-- Contrato 3 = Enum.raceMaskById (codificación de razas con Skyborne).
local REQUIRED_CONTRACT = 3

local QuestieDBProvider = {
    name = "QuestieDB",
    priority = 100,
}

-- Campos que pedimos con Quest.GetAll, en este orden.
local FIELDS = {
    "name",                 -- 1
    "questLevel",           -- 2
    "requiredLevel",        -- 3
    "requiredRaces",        -- 4  máscara; 0 = todas
    "requiredClasses",      -- 5  máscara (bit classId - 1); 0 = todas
    "preQuestGroup",        -- 6  {ids} TODAS
    "preQuestSingle",       -- 7  {ids} UNA
    "exclusiveTo",          -- 8  {ids}
    "requiredSkill",        -- 9  {skillId, valor}
    "requiredMinRep",       -- 10 {factionId, valor}
    "requiredMaxRep",       -- 11 {factionId, valor}
    "breadcrumbForQuestId", -- 12 id; 0 = ninguna
    "startedBy",            -- 13 {[1]=npcIds, [2]=objectIds, [3]=itemIds} (General.t.lua); {} si no hay
    "zoneOrSort",           -- 14 >0 AreaId de la zona/mazmorra/banda; <0 categoría (QuestSort); 0 = ninguna
    "reputationReward",     -- 15 {{factionId, valor}, ...} (única recompensa en la API pública de QuestieDB)
}

-- Campos para el índice de búsqueda (ForEachQuest), en este orden.
-- startedBy / finishedBy: PNJ que la dan y que la recogen, para buscar por el nombre del PNJ.
-- objectives / sourceItemId / requiredSourceItems: objetos de la misión, para buscar por objeto (Item.relatedQuests
-- de QuestieDB está incompleto: "Jarra de termitas vacía" no la tiene).
local INDEX_FIELDS = { "name", "questLevel", "zoneOrSort", "requiredClasses", "requiredRaces", "startedBy",
                       "finishedBy", "objectives", "sourceItemId", "requiredSourceItems" }
-- Solo las previas, para el índice inverso de misiones siguientes (Logic/Followers.lua).
local PREREQ_FIELDS = { "preQuestGroup", "preQuestSingle" }

-- Campos de NPC / objeto del mundo (src/types/Npc.t.lua, Object.t.lua).
local NPC_FIELDS = { "name", "subName", "zoneID", "spawns" }
local OBJECT_FIELDS = { "name", "zoneID", "spawns" }
local NPC_NAME_FIELDS = { "name" }

local lib          -- LibQuestieDB, se resuelve en Init()
local warnedContract = false

local function num(v)
    if type(v) == "number" and v ~= 0 then return v end
    return nil
end

local function positive(v)
    if type(v) == "number" and v > 0 then return v end
    return nil
end

local function list(v)
    if type(v) == "table" and v[1] ~= nil then return v end
    return nil
end

local function pair(v, a, b)
    if type(v) == "table" and type(v[1]) == "number" and type(v[2]) == "number" then
        return { [a] = v[1], [b] = v[2] }
    end
    return nil
end

--- reputationReward {{factionId, valor}, ...} → {{factionId=, value=}, ...} sin los de valor 0 (nil si ninguno).
local function repRewards(v)
    if type(v) ~= "table" then return nil end
    local out = {}
    for _, pr in ipairs(v) do
        local r = pair(pr, "factionId", "value")
        if r and r.value ~= 0 then out[#out + 1] = r end
    end
    if out[1] then return out end
    return nil
end

--- startedBy posicional de QuestieDB → { npcs, objects, items } (nil si no hay ninguno).
local function starters(v)
    if type(v) ~= "table" then return nil end
    local s = { npcs = list(v[1]), objects = list(v[2]), items = list(v[3]) }
    if not (s.npcs or s.objects or s.items) then return nil end
    return s
end

--- spawns {[AreaId] = {{x, y[, fase]}, ...}} → igual, o nil si no hay ninguno.
local function spawnList(v)
    if type(v) ~= "table" or next(v) == nil then return nil end
    return v
end

--- Objetos de una misión para la búsqueda, sin repetir: los de sus objetivos (objectives[3]), los que se usan en
--- un objetivo (objectives[6], {spellId, texto, itemId}), el que da al empezar (sourceItemId) y los que hacen
--- falta para empezarla (requiredSourceItems). nil si ninguno.
local function questItemIds(objectives, sourceItem, requiredItems)
    local out, seen = {}, {}
    local function add(id)
        if type(id) == "number" and id > 0 and not seen[id] then seen[id] = true; out[#out + 1] = id end
    end
    if type(objectives) == "table" then
        for _, e in ipairs(type(objectives[3]) == "table" and objectives[3] or {}) do
            if type(e) == "table" then add(e[1]) end
        end
        for _, e in ipairs(type(objectives[6]) == "table" and objectives[6] or {}) do
            if type(e) == "table" then add(e[3]) end
        end
    end
    add(sourceItem)
    for _, id in ipairs(type(requiredItems) == "table" and requiredItems or {}) do add(id) end
    if out[1] then return out end
    return nil
end

--- requiredRaces (máscara de QuestieDB) → { [raceId] = true }.
--- Aritmética en coma flotante (exacta hasta 2^53) en vez de operaciones de 32 bits.
local function raceSet(mask, maskById)
    if not num(mask) or type(maskById) ~= "table" then return nil end
    local set = {}
    for raceId, m in pairs(maskById) do
        if type(m) == "number" and m > 0 and math.floor(mask / m) % 2 == 1 then
            set[raceId] = true
        end
    end
    return set
end

function QuestieDBProvider:IsAvailable()
    local l = LibQuestieDB
    if type(l) ~= "table" or type(l.Quest) ~= "table" or type(l.RequireContract) ~= "function" then
        return false
    end
    local ok, message = l.RequireContract(REQUIRED_CONTRACT)
    if not ok then
        if not warnedContract then
            warnedContract = true
            ns:Print(ns.L["QUESTIEDB_OUTDATED"])
            ns:Debug("QuestieDB: %s", tostring(message))
        end
        return false
    end
    return true
end

function QuestieDBProvider:Init()
    lib = LibQuestieDB
    ns:Debug("QuestieDB en modo %s", tostring(lib.readMode))
end

function QuestieDBProvider:GetQuest(id)
    if not lib then return nil end
    local ok, r = pcall(lib.Quest.GetAll, id, FIELDS)
    if not ok then
        ns:Debug("QuestieDB GetAll(%s) error: %s", tostring(id), tostring(r))
        return nil
    end
    if type(r) ~= "table" or type(r[1]) ~= "string" or r[1] == "" then return nil end

    return {
        id = id,
        name = r[1],
        level = num(r[2]),
        minLevel = num(r[3]),
        races = raceSet(r[4], lib.Enum and lib.Enum.raceMaskById),
        classes = num(r[5]),
        preAll = list(r[6]),
        preAny = list(r[7]),
        exclusiveTo = list(r[8]),
        skill = pair(r[9], "id", "value"),
        repMin = pair(r[10], "factionId", "value"),
        repMax = pair(r[11], "factionId", "value"),
        breadcrumbOf = num(r[12]),
        starters = starters(r[13]),
        zone = positive(r[14]),
        repRewards = repRewards(r[15]),
        source = "QuestieDB",
    }
end

--- Lee una entidad (Npc u Object) con GetAll protegido. @return tabla empaquetada o nil
local function getAll(entity, id, fields)
    if not (lib and type(lib[entity]) == "table" and lib[entity].GetAll) then return nil end
    local ok, r = pcall(lib[entity].GetAll, id, fields)
    if not ok then
        ns:Debug("QuestieDB %s.GetAll(%s) error: %s", entity, tostring(id), tostring(r))
        return nil
    end
    if type(r) ~= "table" or type(r[1]) ~= "string" or r[1] == "" then return nil end
    return r
end

--- NPC normalizado: { id, name, subName, zoneId (AreaId), spawns = {[AreaId] = {{x, y}, ...}} }
function QuestieDBProvider:GetNpc(id)
    local r = getAll("Npc", id, NPC_FIELDS)
    if not r then return nil end
    local sub = r[2]
    if sub == "" then sub = nil end
    return { id = id, name = r[1], subName = sub, zoneId = num(r[3]), spawns = spawnList(r[4]) }
end

--- Solo el nombre de un PNJ (sin spawns: la búsqueda pide miles de nombres al construir su índice).
function QuestieDBProvider:GetNpcName(id)
    local r = getAll("Npc", id, NPC_NAME_FIELDS)
    return r and r[1] or nil
end

--- Objeto del mundo normalizado: { id, name, zoneId, spawns }
function QuestieDBProvider:GetObject(id)
    local r = getAll("Object", id, OBJECT_FIELDS)
    if not r then return nil end
    return { id = id, name = r[1], zoneId = num(r[2]), spawns = spawnList(r[3]) }
end

function QuestieDBProvider:GetItemName(id)
    if not (lib and type(lib.Item) == "table" and lib.Item.name) then return nil end
    local ok, name = pcall(lib.Item.name, id)
    if ok and type(name) == "string" and name ~= "" then return name end
    return nil
end

-- Campos de la ficha de una misión (solo se piden al abrirla, no en GetQuest).
local DETAIL_FIELDS = { "objectivesText", "objectives", "triggerEnd", "finishedBy" }
-- Fuentes de un objeto (Item.t.lua): quién lo suelta.
local ITEM_SOURCE_FIELDS = { "npcDrops", "objectDrops" }

local function str(v)
    if type(v) == "string" and v ~= "" then return v end
    return nil
end

--- objectives posicional de QuestieDB (src/types/General.t.lua):
---   [1] criaturas {npcId, texto?, icono}   [2] objetos {objectId, texto?, icono}   [3] ítems {itemId, texto?, icono}
---   [4] reputación {factionId, valor}      [5] créditos {npcIds[], npcId, texto?, icono}
---   [6] hechizos {spellId, texto?, itemId}
--- No hay cantidad requerida: la da el texto (objectivesText) o el registro de misiones.
local function objectiveList(v, trigger)
    local out = {}
    if type(v) == "table" then
        local kinds = { [1] = "npc", [2] = "object", [3] = "item" }
        for slot = 1, 3 do
            for _, e in ipairs(type(v[slot]) == "table" and v[slot] or {}) do
                if type(e) == "table" and positive(e[1]) then
                    out[#out + 1] = { kind = kinds[slot], id = e[1], text = str(e[2]) }
                end
            end
        end
        local rep = pair(v[4], "factionId", "value")
        if rep and positive(rep.factionId) then
            out[#out + 1] = { kind = "rep", factionId = rep.factionId, value = rep.value }
        end
        for _, e in ipairs(type(v[5]) == "table" and v[5] or {}) do
            if type(e) == "table" and positive(e[2]) then
                out[#out + 1] = { kind = "npc", id = e[2], text = str(e[3]) }
            end
        end
        for _, e in ipairs(type(v[6]) == "table" and v[6] or {}) do
            if type(e) == "table" then
                out[#out + 1] = { kind = "spell", id = positive(e[1]), text = str(e[2]), itemId = positive(e[3]) }
            end
        end
    end
    if type(trigger) == "table" and str(trigger[1]) then
        out[#out + 1] = { kind = "event", text = trigger[1] }
    end
    if out[1] then return out end
    return nil
end

--- Ficha: { objectivesText = {líneas}|nil, objectives = {{kind, id, text}, ...}|nil,
---          enders = { npcs, objects } | nil  (finishedBy {[1]=npcIds, [2]=objectIds}: quién la recoge) } o nil.
function QuestieDBProvider:GetQuestDetails(id)
    local Quest = lib and lib.Quest
    if not (Quest and Quest.GetAll) then return nil end
    local ok, r = pcall(Quest.GetAll, id, DETAIL_FIELDS)
    if not ok then
        ns:Debug("QuestieDB GetAll(%s, detalles) error: %s", tostring(id), tostring(r))
        return nil
    end
    if not r then return nil end
    local texts
    if type(r[1]) == "table" then
        texts = {}
        for _, line in ipairs(r[1]) do
            if str(line) then texts[#texts + 1] = line end
        end
        if not texts[1] then texts = nil end
    end
    return { objectivesText = texts, objectives = objectiveList(r[2], r[3]), enders = starters(r[4]) }
end

--- Quién suelta un objeto: { npcs = {ids}, objects = {ids} } o nil (para misiones que empiezan con un objeto).
function QuestieDBProvider:GetItemSources(id)
    if not (lib and type(lib.Item) == "table" and lib.Item.GetAll) then return nil end
    local ok, r = pcall(lib.Item.GetAll, id, ITEM_SOURCE_FIELDS)
    if not ok or not r then return nil end
    local s = { npcs = list(r[1]), objects = list(r[2]) }
    if s.npcs or s.objects then return s end
    return nil
end

-- Un solo recorrido por tramos de todos los objetos (unos 20-25k) llena dos índices:
--  - misión → objetos de recompensa (QuestieDB solo tiene objeto → misiones: Item.questRewards). No distingue
--    objetos fijos de "elige uno" (la API pública no lo dice).
--  - lista para buscar misiones por el nombre de un objeto (Logic/Search.lua): los que son recompensa
--    (questRewards), los que pide la misión (relatedQuests: objetivos y objetos que se entregan; ver las
--    correcciones de QuestieDB, p.ej. Healing Potion → 715) y los que la empiezan (startQuest).
local ITEM_INDEX_FIELDS = { "name", "questRewards", "relatedQuests", "startQuest" }
local rewardIndex, itemSearch, itemIds, itemPos, itemDone = {}, {}, nil, 1, false

--- Procesa hasta `budget` objetos del índice. @return true cuando el índice está completo.
function QuestieDBProvider:RewardIndexStep(budget)
    if itemDone then return true end
    local Item = lib and lib.Item
    if not itemIds then
        local ok, ids = false, nil
        if Item and Item.GetAllIds and Item.GetAll then ok, ids = pcall(Item.GetAllIds) end
        if not ok or type(ids) ~= "table" then
            itemDone = true
            return true
        end
        itemIds = ids -- compartida por QuestieDB: solo lectura
    end
    local getRaw = Item.GetRaw
    local last = math.min(#itemIds, itemPos + (budget or 2000) - 1)
    for i = itemPos, last do
        local itemId = itemIds[i]
        local ok, r = pcall(Item.GetAll, itemId, ITEM_INDEX_FIELDS)
        if ok and type(r) == "table" then
            local rewards, related, starts = list(r[2]), list(r[3]), positive(r[4])
            for _, q in ipairs(rewards or {}) do
                local bucket = rewardIndex[q]
                if not bucket then bucket = {}; rewardIndex[q] = bucket end
                bucket[#bucket + 1] = itemId
            end
            if str(r[1]) and (rewards or related or starts) then
                local e = { id = itemId, name = r[1], rewards = rewards, related = related, starts = starts }
                if getRaw then
                    local okRaw, raw = pcall(getRaw, itemId, "name")
                    if okRaw and str(raw) and raw ~= r[1] then e.altName = raw end
                end
                itemSearch[#itemSearch + 1] = e
            end
        end
    end
    itemPos = last + 1
    if itemPos > #itemIds then
        itemDone, itemIds = true, nil
    end
    return itemDone
end

--- Objetos que QuestieDB dice que da la misión: { ready = bool, items = {itemIds} | nil }.
function QuestieDBProvider:GetQuestRewardItems(questId)
    if not itemDone then return { ready = false } end
    return { ready = true, items = rewardIndex[questId] }
end

--- Objetos para buscar misiones por su nombre: { {id, name, altName?, rewards?, related?, starts?}, ... },
--- o nil mientras el índice no esté completo (RewardIndexStep).
function QuestieDBProvider:GetItemSearchList()
    if not itemDone then return nil end
    return itemSearch
end

--- Todos los IDs de misión (tabla compartida de QuestieDB: solo lectura). Para índices por tramos.
function QuestieDBProvider:GetAllQuestIds()
    if not lib then return nil end
    local ok, ids = pcall(lib.Quest.GetAllIds)
    if ok and type(ids) == "table" then return ids end
    return nil
end

--- Solo las previas de una misión ({preAll, preAny}), sin construir ni cachear la misión entera.
function QuestieDBProvider:GetQuestPrereqs(id)
    if not lib then return nil end
    local ok, r = pcall(lib.Quest.GetAll, id, PREREQ_FIELDS)
    if not ok or type(r) ~= "table" then return nil end
    local all, any = list(r[1]), list(r[2])
    if not (all or any) then return nil end
    return { preAll = all, preAny = any }
end

--- Solo para tests.
function QuestieDBProvider._ResetRewardIndex()
    rewardIndex, itemSearch, itemIds, itemPos, itemDone = {}, {}, nil, 1, false
end

--- fn(id, nombre, nivel, info) con info = { zoneId, classes, races, altName } para el índice de búsqueda.
--- altName: nombre base de QuestieDB (inglés) con Quest.GetRaw, que según docs/api.md se salta la
--- localización ("para herramientas"); se usa solo como alias de búsqueda, nunca para mostrar.
function QuestieDBProvider:ForEachQuest(fn)
    if not lib then return end
    local Quest = lib.Quest
    -- GetAllIds devuelve una tabla compartida: solo lectura.
    local ok, ids = pcall(Quest.GetAllIds)
    if not ok or type(ids) ~= "table" then
        ns:Debug("QuestieDB GetAllIds no disponible")
        return
    end
    local getRaw = Quest.GetRaw
    for i = 1, #ids do
        local id = ids[i]
        local okAll, r = pcall(Quest.GetAll, id, INDEX_FIELDS)
        if okAll and type(r) == "table" and type(r[1]) == "string" and r[1] ~= "" then
            local info = { zoneId = positive(r[3]), classes = num(r[4]),
                           races = raceSet(r[5], lib.Enum and lib.Enum.raceMaskById),
                           starterNpcs = type(r[6]) == "table" and list(r[6][1]) or nil,
                           enderNpcs = type(r[7]) == "table" and list(r[7][1]) or nil,
                           itemIds = questItemIds(r[8], r[9], r[10]) }
            if getRaw then
                local okRaw, raw = pcall(getRaw, id, "name")
                if okRaw and type(raw) == "string" and raw ~= "" and raw ~= r[1] then info.altName = raw end
            end
            fn(id, r[1], num(r[2]), info)
        end
    end
end

--- Nombres en inglés de una zona (AreaId) a partir de los símbolos públicos LibQuestieDB.Enum.zoneIDs
--- (p.ej. BLACKROCK_DEPTHS = 1584 → "blackrock depths"). Incluye mazmorras, bandas y zonas de Forever.
local zoneAliases -- [AreaId] = { "blackrock depths", ... }, se construye la primera vez
function QuestieDBProvider:GetZoneAliases(zoneId)
    if not lib then return nil end
    if not zoneAliases then
        zoneAliases = {}
        local symbols = lib.Enum and lib.Enum.zoneIDs
        if type(symbols) == "table" then
            for symbol, areaId in pairs(symbols) do
                if type(symbol) == "string" and type(areaId) == "number" then
                    local names = zoneAliases[areaId] or {}
                    names[#names + 1] = (symbol:lower():gsub("_", " "))
                    zoneAliases[areaId] = names
                end
            end
        end
    end
    return zoneAliases[zoneId]
end

ns.QuestieDBProvider = QuestieDBProvider
ns.Provider.Register(QuestieDBProvider)
