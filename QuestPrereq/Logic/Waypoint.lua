local _, ns = ...

--[[
Waypoints: AreaId de QuestieDB → UiMapID del mapa del mundo. Lua PURO (testeable).
Estudio y comprobaciones en el juego: docs/TomTom.md.

No hay API para convertir AreaId en UiMapID, pero en Forever el nombre de la zona (C_Map.GetAreaInfo) es
idéntico al de su mapa (C_Map.GetMapInfo). Se indexan todos los mapas por nombre y se busca.

  Waypoint.BuildIndex(maps) -> index        maps = { {mapID, name, mapType, parentMapID}, ... }
  Waypoint.Resolve(index, zoneName) -> uiMapID | nil
  Waypoint.Target(starter, resolve) -> { mapId, x, y (0–1), title } | nil, motivo
      starter : de Logic/Starters.lua (zoneId = AreaId, x/y 0–100)
      resolve : function(areaId) -> uiMapID | nil
      motivo  : "nozone" | "nocoords" (instancias, sin datos) | "nomap"
  Waypoint.Coverage(areaIds, zoneName, index) -> { resolved, total, missing = {{id, name}, ...} }

Desempate entre mapas con el mismo nombre ("Reinos del Este" sale como 1415 y como 1463 huérfano):
tipo de mapa (Zona > Micro > Mazmorra/Huérfano > Continente > Mundo/Cósmico), después el que tiene padre y
después el ID menor.
]]

local Waypoint = {}
ns.Waypoint = Waypoint

-- Enum.UIMapType: 0 Cosmic, 1 World, 2 Continent, 3 Zone, 4 Dungeon, 5 Micro, 6 Orphan. Menor = mejor.
local TYPE_RANK = { [3] = 1, [5] = 2, [4] = 3, [6] = 3, [2] = 5, [1] = 6, [0] = 7 }
local OTHER_RANK = 4

local function key(name)
    if type(name) ~= "string" then return nil end
    name = name:gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return nil end
    return name:lower()
end

--- ¿Es el mapa `a` mejor candidato que `b` para un mismo nombre?
local function better(a, b)
    local ra, rb = TYPE_RANK[a.mapType] or OTHER_RANK, TYPE_RANK[b.mapType] or OTHER_RANK
    if ra ~= rb then return ra < rb end
    local pa, pb = (a.parentMapID or 0) ~= 0, (b.parentMapID or 0) ~= 0
    if pa ~= pb then return pa end
    return a.mapID < b.mapID
end

function Waypoint.BuildIndex(maps)
    local index = {}
    for _, m in ipairs(maps or {}) do
        local k = key(m.name)
        if k and m.mapID then
            local cur = index[k]
            if not cur or better(m, cur) then index[k] = m end
        end
    end
    return index
end

function Waypoint.Resolve(index, zoneName)
    local k = key(zoneName)
    local m = k and index and index[k]
    return m and m.mapID or nil
end

function Waypoint.Target(starter, resolve)
    if not starter then return nil, "nozone" end
    if not starter.zoneId then return nil, "nozone" end
    if not (starter.x and starter.y) then return nil, "nocoords" end
    local mapId = resolve and resolve(starter.zoneId)
    if not mapId then return nil, "nomap" end
    local title = starter.name
    if title and starter.subName then title = title .. " <" .. starter.subName .. ">" end
    return { mapId = mapId, x = starter.x / 100, y = starter.y / 100, title = title }
end

--- Cobertura real de los waypoints: de quienes dan misiones (Starters.Describe), cuántos tienen
--- coordenadas y mapa. Los ítems no cuentan (no tienen sitio). missing = zonas sin mapa, más afectadas primero.
--- @return { total (con zona y coordenadas), ok, noCoords, missing = {{id, count}, ...} }
function Waypoint.StarterCoverage(starters, resolve)
    local cov = { total = 0, ok = 0, noCoords = 0, missing = {} }
    local counts = {}
    for _, s in ipairs(starters or {}) do
        if s.kind ~= "item" then
            local t, why = Waypoint.Target(s, resolve)
            if t then
                cov.total, cov.ok = cov.total + 1, cov.ok + 1
            elseif why == "nomap" then
                cov.total = cov.total + 1
                counts[s.zoneId] = (counts[s.zoneId] or 0) + 1
            else
                cov.noCoords = cov.noCoords + 1
            end
        end
    end
    for id, n in pairs(counts) do cov.missing[#cov.missing + 1] = { id = id, count = n } end
    table.sort(cov.missing, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.id < b.id
    end)
    return cov
end

function Waypoint.Coverage(areaIds, zoneName, index)
    local cov = { resolved = 0, total = 0, missing = {} }
    for _, id in ipairs(areaIds or {}) do
        cov.total = cov.total + 1
        local name = zoneName(id)
        if Waypoint.Resolve(index, name) then
            cov.resolved = cov.resolved + 1
        else
            cov.missing[#cov.missing + 1] = { id = id, name = name }
        end
    end
    return cov
end
