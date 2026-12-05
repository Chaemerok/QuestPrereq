local _, ns = ...

--[[
Interfaz que debe implementar cada proveedor de datos:

    provider.name       string
    provider.priority   number   (mayor = se consulta antes)
    provider:IsAvailable()       -> boolean
    provider:Init()              -> nil       (opcional, se llama en PLAYER_LOGIN)
    provider:GetQuest(id)        -> quest normalizado | nil   (formato en CLAUDE.md)
    provider:ForEachQuest(fn)    -> nil   llama fn(id, name, level, info) por cada misión conocida;
                                          info = { zoneId, classes, races, altName, starterNpcs, enderNpcs,
                                          itemIds } (opcional, para la búsqueda; *Npcs = IDs de PNJ que la dan /
                                          recogen; itemIds = objetos de sus objetivos, el que da y los que pide)
  Opcionales (quién da la misión, ver Logic/Starters.lua):
    provider:GetNpc(id)          -> { id, name, subName, zoneId (AreaId), spawns = {[AreaId]={{x,y},...}} } | nil
    provider:GetNpcName(id)      -> string | nil   (solo el nombre; si falta, la búsqueda usa GetNpc)
    provider:GetObject(id)       -> { id, name, zoneId, spawns } | nil
    provider:GetItemName(id)     -> string | nil
    provider:GetZoneAliases(id)  -> { "nombre en inglés", ... } | nil   (AreaId → nombres para buscar)
    provider:GetQuestDetails(id) -> { objectivesText = {líneas}, objectives = {{kind, id, text}, ...} } | nil
                                    kind: "npc" | "object" | "item" | "rep" (factionId, value) | "spell"
                                    (itemId) | "event" (solo texto). Para la ficha; no va en GetQuest.
    provider:RewardIndexStep(n)  -> boolean  (construye por tramos el índice misión → objetos; true = listo)
    provider:GetQuestRewardItems(id) -> { ready = bool, items = {itemIds} | nil }
    provider:GetItemSearchList() -> { {id, name, altName, rewards, related, starts}, ... } | nil   (objetos
                                    para buscar misiones por objeto; nil hasta que RewardIndexStep termine)
    provider:GetItemSources(id)  -> { npcs = {ids}, objects = {ids} } | nil   (quién suelta un objeto)
    provider:GetAllQuestIds()    -> { ids } | nil   (para índices por tramos; el compuesto une los de todos)
    provider:GetQuestPrereqs(id) -> { preAll, preAny } | nil   (solo las previas, sin cachear la misión;
                                    para el índice de misiones siguientes, Logic/Followers.lua)

La lógica (Logic/) solo usa el proveedor COMPUESTO que devuelve Provider.GetActive(),
que consulta los proveedores disponibles por orden de prioridad.
]]

local Provider = {}
ns.Provider = Provider

local registered = {}
local active = nil

function Provider.Register(p)
    assert(p.name and p.GetQuest and p.ForEachQuest and p.IsAvailable, "Provider incompleto: " .. tostring(p.name))
    p.priority = p.priority or 0
    registered[#registered + 1] = p
    table.sort(registered, function(a, b) return a.priority > b.priority end)
    active = nil
end

-- Correcciones propias (Data/Overrides.lua) sobre lo que devuelva cualquier proveedor.
local function fixQuest(q)
    if ns.Overrides then return ns.Overrides.Apply(q, ns.locale) end
    return q
end

local function fixName(id, name)
    if ns.Overrides then return ns.Overrides.Name(id, name, ns.locale) end
    return name
end

local function buildComposite(list)
    local composite = { name = "Composite", providers = list }
    -- Los datos de misión no cambian durante la sesión: caché por ID (false = desconocida).
    -- Las cadenas grandes piden la misma misión cientos de veces (estado, nombre, previas...).
    local cache = {}

    function composite:GetQuest(id)
        local cached = cache[id]
        if cached ~= nil then return cached or nil end
        local found = false
        for _, p in ipairs(self.providers) do
            local q = p:GetQuest(id)
            if q then found = fixQuest(q); break end
        end
        cache[id] = found
        return found or nil
    end

    function composite:ForEachQuest(fn)
        local seen = {}
        for _, p in ipairs(self.providers) do
            p:ForEachQuest(function(id, name, level, info)
                if not seen[id] then
                    seen[id] = true
                    fn(id, fixName(id, name), level, info)
                end
            end)
        end
    end

    -- Métodos opcionales: el primer proveedor que los tenga y devuelva algo.
    for _, method in ipairs({ "GetNpc", "GetNpcName", "GetObject", "GetItemName", "GetZoneAliases", "GetQuestDetails",
                            "GetQuestRewardItems", "RewardIndexStep", "GetItemSearchList", "GetItemSources", "GetQuestPrereqs" }) do
        composite[method] = function(self, id)
            for _, p in ipairs(self.providers) do
                if p[method] then
                    local v = p[method](p, id)
                    if v ~= nil then return v end
                end
            end
        end
    end

    --- IDs de todos los proveedores, sin repetir (para índices por tramos).
    function composite:GetAllQuestIds()
        local ids, seen = {}, {}
        for _, p in ipairs(self.providers) do
            for _, id in ipairs(p.GetAllQuestIds and p:GetAllQuestIds() or {}) do
                if not seen[id] then
                    seen[id] = true
                    ids[#ids + 1] = id
                end
            end
        end
        return ids
    end

    function composite:GetQuestName(id)
        local q = self:GetQuest(id)
        return q and q.name or ("#" .. tostring(id))
    end

    return composite
end

--- Inicializa los proveedores disponibles. Se puede volver a llamar (p.ej. cuando Questie termina de cargar).
function Provider.Initialize()
    local available = {}
    for _, p in ipairs(registered) do
        local ok, isAvail = pcall(p.IsAvailable, p)
        if ok and isAvail then
            if p.Init then
                local okInit, err = pcall(p.Init, p)
                if not okInit and ns.Debug then ns:Debug("Init %s falló: %s", p.name, tostring(err)) end
            end
            available[#available + 1] = p
            if ns.Debug then ns:Debug("Proveedor activo: %s", p.name) end
        end
    end
    active = (#available > 0) and buildComposite(available) or nil
    if ns.Search and ns.Search.InvalidateIndex then ns.Search.InvalidateIndex() end
    return active
end

function Provider.GetActive()
    return active or Provider.Initialize()
end

-- Para tests
function Provider._Reset()
    registered, active = {}, nil
end
