-- Utilidades para cargar los módulos del addon fuera del juego.
local M = {}

local ROOT = ""   -- el addon está en la raíz del repositorio

--- Carga ficheros del addon con el mismo vararg que les pasa WoW (ADDON_NAME, ns).
function M.load(files, ns)
    ns = ns or {}
    if not ns.L then
        ns.L = setmetatable({}, { __index = function(_, k) return k end })
    end
    ns.Debug = ns.Debug or function() end
    ns.printed = ns.printed or {}
    ns.Print = ns.Print or function(self, msg) self.printed[#self.printed + 1] = msg end
    for _, f in ipairs(files) do
        local chunk = assert(loadfile(ROOT .. f))
        chunk("QuestPrereq", ns)
    end
    return ns
end

--- Proveedor falso a partir de una tabla {id = quest}.
function M.fakeProvider(quests)
    local p = { name = "Fake" }
    function p:GetQuest(id) return quests[id] end
    function p:GetQuestName(id) return quests[id] and quests[id].name or ("#" .. id) end
    function p:ForEachQuest(fn)
        for id, q in pairs(quests) do fn(id, q.name, q.level) end
    end
    return p
end

--- Jugador falso. opts: level, race, class, faction, completed = {ids}, inLog = {ids},
--- skills = {[id]=v}, reps = {[id]=v}, zones = {[areaId]=nombre}
function M.fakePlayer(opts)
    opts = opts or {}
    local completed = {}
    for _, id in ipairs(opts.completed or {}) do completed[id] = true end
    return {
        GetLevel = function() return opts.level end,
        GetRaceId = function() return opts.race end,
        GetClassId = function() return opts.class end,
        GetFaction = function() return opts.faction end,
        IsQuestCompleted = function(id)
            if opts.unknownQuests then return nil end
            return completed[id] == true
        end,
        IsQuestInLog = function(id)
            if opts.unknownQuests then return nil end
            for _, logId in ipairs(opts.inLog or {}) do
                if logId == id then return true end
            end
            return false
        end,
        GetSkill = function(id) return (opts.skills or {})[id] or 0 end,
        GetSkillName = function(id) return "skill" .. id end,
        GetReputation = function(id) return (opts.reps or {})[id] end,
        GetFactionName = function(id) return "faction" .. id end,
        GetZoneName = function(id) return (opts.zones or {})[id] end,
    }
end

-- Campos numéricos del esquema de QuestieDB que usamos: si faltan, QuestieDB devuelve 0 (nunca nil).
local QDB_NUMERIC = {
    questLevel = true, requiredLevel = true, requiredRaces = true,
    requiredClasses = true, breadcrumbForQuestId = true, zoneOrSort = true,
}

--- LibQuestieDB falso que imita la API pública documentada (docs/api.md de QuestieDB):
--- números ausentes → 0, ID desconocido → nil, GetAll empaquetado con `.n`, RequireContract por rango.
--- quests: { [id] = { name = ..., requiredRaces = ..., ... } } con los nombres de campo de QuestieDB.
--- opts.contract: versión de contrato que "ofrece" (por defecto 5).
--- opts.npcs / opts.objects / opts.items: { [id] = { name = ..., zoneID = ..., spawns = ... } } (LibQuestieDB.Npc...).
function M.fakeQuestieDB(quests, opts)
    opts = opts or {}
    local contract = opts.contract or 5
    local function field(id, key)
        local q = quests[id]
        if not q then return nil end
        local v = q[key]
        if v == nil and QDB_NUMERIC[key] then return 0 end
        return v
    end
    local Quest = {}
    function Quest.Get(id, key) return field(id, key) end
    function Quest.name(id) return field(id, "name") end
    function Quest.questLevel(id) return field(id, "questLevel") end
    -- GetRaw: datos base (inglés) sin localización; en el falso, `rawName` o el propio nombre.
    function Quest.GetRaw(id, key)
        if key == "name" and quests[id] then return quests[id].rawName or quests[id].name end
        return field(id, key)
    end
    function Quest.GetAll(id, keys)
        if not quests[id] then return nil end
        local out = { n = #keys }
        for i, k in ipairs(keys) do out[i] = field(id, k) end
        return out
    end
    function Quest.GetAllIds()
        local ids = {}
        for id in pairs(quests) do ids[#ids + 1] = id end
        table.sort(ids)
        return ids
    end
    -- Entidades genéricas (Npc, Object, Item) con la misma forma de acceso: Get/GetAll/<campo>(id).
    local function entity(data)
        data = data or {}
        local E = {}
        function E.Get(id, key) return data[id] and data[id][key] end
        function E.GetAll(id, keys)
            if not data[id] then return nil end
            local out = { n = #keys }
            for i, k in ipairs(keys) do out[i] = data[id][k] end
            return out
        end
        function E.name(id) return E.Get(id, "name") end
        function E.questRewards(id) return E.Get(id, "questRewards") end
        function E.GetAllIds()
            local ids = {}
            for id in pairs(data) do ids[#ids + 1] = id end
            table.sort(ids)
            return ids
        end
        return E
    end
    return {
        Quest = Quest,
        Npc = entity(opts.npcs),
        Object = entity(opts.objects),
        Item = entity(opts.items),
        contractVersion = contract,
        minSupportedContract = 1,
        RequireContract = function(v)
            if v >= 1 and v <= contract then return true end
            return false, "QuestieDB contract " .. contract .. " < " .. v
        end,
        Enum = {
            -- Valores documentados en docs/api.md ("Race mask encoding").
            zoneIDs = opts.zoneIDs or { BLACKROCK_DEPTHS = 1584, BLACKROCK_DEPTHS_SHADOWFORGE_CITY = 1585,
                                        ELWYNN_FOREST = 12 },
            raceMaskById = {
                [1] = 1, [2] = 2, [3] = 4, [4] = 8, [5] = 16, [6] = 32, [7] = 64, [8] = 128,
                [95] = 4294967296, [96] = 8589934592,
            },
        },
    }
end

return M
