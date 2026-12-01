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
        fn(id, q.name, q.level, { zoneId = q.zone, classes = q.classes, races = q.races })
    end
end

ns.StaticProvider = StaticProvider
ns.Provider.Register(StaticProvider)
