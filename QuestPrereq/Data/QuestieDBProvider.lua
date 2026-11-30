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
}

local lib          -- LibQuestieDB, se resuelve en Init()
local warnedContract = false

local function num(v)
    if type(v) == "number" and v ~= 0 then return v end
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
        source = "QuestieDB",
    }
end

function QuestieDBProvider:ForEachQuest(fn)
    if not lib then return end
    local Quest = lib.Quest
    -- GetAllIds devuelve una tabla compartida: solo lectura.
    local ok, ids = pcall(Quest.GetAllIds)
    if not ok or type(ids) ~= "table" then
        ns:Debug("QuestieDB GetAllIds no disponible")
        return
    end
    for i = 1, #ids do
        local id = ids[i]
        local okName, name = pcall(Quest.name, id)
        if okName and type(name) == "string" and name ~= "" then
            local okLevel, level = pcall(Quest.questLevel, id)
            fn(id, name, okLevel and num(level) or nil)
        end
    end
end

ns.QuestieDBProvider = QuestieDBProvider
ns.Provider.Register(QuestieDBProvider)
