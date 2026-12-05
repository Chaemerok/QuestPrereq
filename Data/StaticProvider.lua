local _, ns = ...

local StaticProvider = {
    name = "Static",
    priority = 10, -- por debajo de QuestieDB; subir si se quiere que los datos propios corrijan a QuestieDB
}

function StaticProvider:IsAvailable()
    return ns.StaticQuests ~= nil and next(ns.StaticQuests) ~= nil
end

function StaticProvider:GetQuest(id)
    local q = ns.StaticQuests[id]
    if not q then return nil end
    q.source = "Static"
    return q
end

function StaticProvider:ForEachQuest(fn)
    for id, q in pairs(ns.StaticQuests) do
        fn(id, q.name, q.level, { zoneId = q.zone, classes = q.classes, races = q.races,
                                  starterNpcs = q.starters and q.starters.npcs or nil })
    end
end

function StaticProvider:GetAllQuestIds()
    local ids = {}
    for id in pairs(ns.StaticQuests) do ids[#ids + 1] = id end
    table.sort(ids)
    return ids
end

function StaticProvider:GetQuestPrereqs(id)
    local q = ns.StaticQuests[id]
    if not (q and (q.preAll or q.preAny)) then return nil end
    return { preAll = q.preAll, preAny = q.preAny }
end

ns.StaticProvider = StaticProvider
ns.Provider.Register(StaticProvider)
