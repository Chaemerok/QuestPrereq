-- Utilidades para cargar los módulos del addon fuera del juego.
local M = {}

local ROOT = "QuestPrereq/"

--- Carga ficheros del addon con el mismo vararg que les pasa WoW (ADDON_NAME, ns).
function M.load(files, ns)
    ns = ns or {}
    if not ns.L then
        ns.L = setmetatable({}, { __index = function(_, k) return k end })
    end
    ns.Debug = ns.Debug or function() end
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

--- Jugador falso. opts: level, race, class, faction, completed = {ids}, skills = {[id]=v}, reps = {[id]=v}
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
        GetSkill = function(id) return (opts.skills or {})[id] or 0 end,
        GetSkillName = function(id) return "skill" .. id end,
        GetReputation = function(id) return (opts.reps or {})[id] end,
        GetFactionName = function(id) return "faction" .. id end,
    }
end

return M
