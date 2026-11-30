local _, ns = ...

--[[
Adaptador sobre la base de datos de Questie (dependencia opcional).

AVISO: los nombres de funciones/campos de Questie están puestos según su código conocido,
pero DEBEN verificarse contra el repo real (comando /verificar-questie en Claude Code).
Todo acceso está protegido con pcall para que un cambio en Questie no rompa el addon.
]]

local QuestieProvider = {
    name = "Questie",
    priority = 100,
}

local QuestieDB -- módulo interno de Questie, se resuelve en Init()

-- Campos que pedimos a Questie, en este orden.
-- TODO(verificar-api): confirmar nombres exactos en Questie/Database/questDB.lua (questKeys)
local FIELDS = {
    "name",               -- 1
    "questLevel",         -- 2
    "requiredLevel",      -- 3
    "requiredRaces",      -- 4  bitmask, 0/nil = todas
    "requiredClasses",    -- 5  bitmask, 0/nil = todas
    "preQuestGroup",      -- 6  {ids} TODAS
    "preQuestSingle",     -- 7  {ids} UNA
    "exclusiveTo",        -- 8  {ids}
    "requiredSkill",      -- 9  {skillId, value}
    "requiredMinRep",     -- 10 {factionId, value}
    "requiredMaxRep",     -- 11 {factionId, value}
    "breadcrumbForQuestId", -- 12 id
}

local function isLoaded(name)
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        return C_AddOns.IsAddOnLoaded(name)
    end
    return false
end

local function nonEmpty(t)
    if type(t) == "table" and next(t) ~= nil then return t end
    return nil
end

local function mask(v)
    if type(v) == "number" and v > 0 then return v end
    return nil
end

local function pair(v, a, b)
    if type(v) == "table" and v[1] and v[2] then
        return { [a] = v[1], [b] = v[2] }
    end
    return nil
end

function QuestieProvider:IsAvailable()
    return isLoaded("Questie") and QuestieLoader ~= nil
end

function QuestieProvider:Init()
    -- TODO(verificar-api): confirmar que el módulo se llama "QuestieDB"
    QuestieDB = QuestieLoader:ImportModule("QuestieDB")

    -- Questie inicializa su DB de forma asíncrona tras el login.
    local api = Questie and Questie.API
    if api and not api.isReady and api.RegisterOnReady then
        api.RegisterOnReady(function()
            ns:Debug("Questie listo, reconstruyendo índice")
            if ns.Search then ns.Search.InvalidateIndex() end
        end)
    end
end

function QuestieProvider:IsReady()
    local api = Questie and Questie.API
    return QuestieDB ~= nil and (not api or api.isReady ~= false)
end

function QuestieProvider:GetQuest(id)
    if not self:IsReady() then return nil end

    -- TODO(verificar-api): firma de QueryQuest (¿devuelve array en el orden de FIELDS?)
    local ok, r = pcall(QuestieDB.QueryQuest, id, FIELDS)
    if not ok or type(r) ~= "table" or not r[1] then
        if not ok then ns:Debug("QueryQuest(%s) error: %s", tostring(id), tostring(r)) end
        return nil
    end

    return {
        id = id,
        name = r[1],
        level = r[2],
        minLevel = r[3],
        races = mask(r[4]),
        classes = mask(r[5]),
        preAll = nonEmpty(r[6]),
        preAny = nonEmpty(r[7]),
        exclusiveTo = nonEmpty(r[8]),
        skill = pair(r[9], "id", "value"),
        repMin = pair(r[10], "factionId", "value"),
        repMax = pair(r[11], "factionId", "value"),
        breadcrumbOf = r[12],
        source = "Questie",
    }
end

function QuestieProvider:ForEachQuest(fn)
    if not self:IsReady() then return end
    -- TODO(verificar-api): forma de iterar todos los IDs. QuestPointers es interno de Questie.
    local pointers = QuestieDB.QuestPointers
    if type(pointers) ~= "table" then
        ns:Debug("QuestieDB.QuestPointers no disponible")
        return
    end
    for id in pairs(pointers) do
        local ok, name = pcall(QuestieDB.QueryQuestSingle, id, "name")
        if ok and name then
            local okLevel, level = pcall(QuestieDB.QueryQuestSingle, id, "questLevel")
            fn(id, name, okLevel and level or nil)
        end
    end
end

ns.QuestieProvider = QuestieProvider
ns.Provider.Register(QuestieProvider)
