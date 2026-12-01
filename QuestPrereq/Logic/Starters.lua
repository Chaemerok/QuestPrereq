local _, ns = ...

--[[
Quién da una misión y dónde. Lua PURO (testeable).

Starters.Describe(quest, provider, player) -> { starter, ... }
  quest    : quest normalizado (usa quest.starters = { npcs, objects, items })
  provider : GetNpc / GetObject / GetItemName (opcionales; ver Data/Provider.lua)
  player   : GetZoneName(areaId) (opcional; Game/PlayerState.lua)

starter = {
  kind = "npc"|"object"|"item", id, name, subName (npc),
  zoneId, zoneName,      -- AreaId de QuestieDB y su nombre en el idioma del cliente
  x, y,                  -- coordenadas 0–100 en esa zona (nil en instancias o sin datos)
  more,                  -- nº de apariciones además de la mostrada (nil si ninguna)
  missing = true|nil,    -- el proveedor no conoce la entidad
}

Zona elegida: la "habitual" de la entidad (zoneId) si tiene apariciones ahí; si no, la de menor ID
(resultado estable). Coordenadas negativas (QuestieDB usa -1,-1 en instancias) → sin coordenadas.
]]

local Starters = {}
ns.Starters = Starters

local function pickSpawn(entity)
    local spawns = entity.spawns
    if type(spawns) ~= "table" then return entity.zoneId end
    local zone = entity.zoneId
    if not (zone and type(spawns[zone]) == "table" and spawns[zone][1]) then
        zone = nil
        for z, list in pairs(spawns) do
            if type(list) == "table" and list[1] and (zone == nil or z < zone) then zone = z end
        end
    end
    if not zone then return entity.zoneId end

    local total = 0
    for _, list in pairs(spawns) do
        if type(list) == "table" then total = total + #list end
    end
    local first = spawns[zone][1]
    local x, y = first[1], first[2]
    if type(x) ~= "number" or type(y) ~= "number" or x < 0 or y < 0 then x, y = nil, nil end
    local more = total - 1
    if more < 1 then more = nil end
    return zone, x, y, more
end

local function describeEntity(kind, id, entity, player)
    local s = { kind = kind, id = id }
    if not entity then
        s.name = "#" .. tostring(id)
        s.missing = true
        return s
    end
    s.name = entity.name or ("#" .. tostring(id))
    s.subName = entity.subName
    s.zoneId, s.x, s.y, s.more = pickSpawn(entity)
    if s.zoneId and player and player.GetZoneName then s.zoneName = player.GetZoneName(s.zoneId) end
    return s
end

function Starters.Describe(quest, provider, player)
    local out = {}
    local st = quest and quest.starters
    if not st then return out end
    for _, id in ipairs(st.npcs or {}) do
        local npc = provider and provider.GetNpc and provider:GetNpc(id)
        out[#out + 1] = describeEntity("npc", id, npc, player)
    end
    for _, id in ipairs(st.objects or {}) do
        local obj = provider and provider.GetObject and provider:GetObject(id)
        out[#out + 1] = describeEntity("object", id, obj, player)
    end
    for _, id in ipairs(st.items or {}) do
        local name = provider and provider.GetItemName and provider:GetItemName(id)
        local s = { kind = "item", id = id, name = name or ("#" .. tostring(id)) }
        if not name then s.missing = true end
        out[#out + 1] = s
    end
    return out
end
