local H = require("tests.helpers")

-- Logic/Waypoint.lua: AreaId (nombre de zona) → UiMapID y destino del waypoint.
describe("Waypoint", function()
    local ns
    -- Mapas como los da C_Map.GetMapInfo en Forever (comprobado en el juego 2026-12-02)
    local maps = {
        { mapID = 947, name = "Azeroth", mapType = 1, parentMapID = 0 },
        { mapID = 1415, name = "Reinos del Este", mapType = 2, parentMapID = 947 },
        { mapID = 1463, name = "Reinos del Este", mapType = 2, parentMapID = 0 },   -- duplicado huérfano
        { mapID = 1429, name = "Bosque de Elwynn", mapType = 3, parentMapID = 1415 },
        { mapID = 1453, name = "Ciudad de Ventormenta", mapType = 3, parentMapID = 1415 },
        { mapID = 2665, name = "Isla de Zephras", mapType = 3, parentMapID = 0 },     -- zona sin padre
        { mapID = 3000, name = "Mazmorra", mapType = 4, parentMapID = 1415 },
        { mapID = 3001, name = "Mazmorra", mapType = 3, parentMapID = 1415 },
    }

    setup(function()
        ns = H.load({ "Logic/Waypoint.lua" })
    end)

    it("resuelve por nombre, también zonas sin padre", function()
        local index = ns.Waypoint.BuildIndex(maps)
        assert.are.equal(1429, ns.Waypoint.Resolve(index, "Bosque de Elwynn"))
        assert.are.equal(2665, ns.Waypoint.Resolve(index, "Isla de Zephras"))
        assert.is_nil(ns.Waypoint.Resolve(index, "Nada"))
        assert.is_nil(ns.Waypoint.Resolve(index, nil))
    end)

    it("ignora mayúsculas y espacios de los extremos", function()
        local index = ns.Waypoint.BuildIndex(maps)
        assert.are.equal(1453, ns.Waypoint.Resolve(index, " ciudad de VENTORMENTA "))
    end)

    it("desempate: zona antes que mazmorra; con padre antes que huérfano", function()
        local index = ns.Waypoint.BuildIndex(maps)
        assert.are.equal(3001, ns.Waypoint.Resolve(index, "Mazmorra"))
        assert.are.equal(1415, ns.Waypoint.Resolve(index, "Reinos del Este"))
        -- el orden de entrada no cambia el resultado
        local reversed = {}
        for i = #maps, 1, -1 do reversed[#reversed + 1] = maps[i] end
        assert.are.equal(1415, ns.Waypoint.Resolve(ns.Waypoint.BuildIndex(reversed), "Reinos del Este"))
    end)

    it("destino: coordenadas 0–100 → 0–1 y título con el nombre", function()
        local resolve = function(areaId) return areaId == 12 and 1429 or nil end
        local t = ns.Waypoint.Target({ kind = "npc", id = 1, name = "Marshal", subName = "Guardia",
                                       zoneId = 12, x = 42.5, y = 65 }, resolve)
        assert.are.equal(1429, t.mapId)
        assert.are.equal(0.425, t.x)
        assert.are.equal(0.65, t.y)
        assert.are.equal("Marshal <Guardia>", t.title)
    end)

    it("sin waypoint: sin zona, sin coordenadas (instancias) o sin mapa", function()
        local resolve = function(areaId) return areaId == 12 and 1429 or nil end
        local _, why = ns.Waypoint.Target({ name = "X" }, resolve)
        assert.are.equal("nozone", why)
        _, why = ns.Waypoint.Target({ name = "X", zoneId = 12 }, resolve)
        assert.are.equal("nocoords", why)
        _, why = ns.Waypoint.Target({ name = "X", zoneId = 99, x = 1, y = 2 }, resolve)
        assert.are.equal("nomap", why)
        assert.is_nil(ns.Waypoint.Target(nil, resolve))
    end)

    it("cobertura de quien da misiones: con mapa, sin mapa (por zona) y sin coordenadas", function()
        local resolve = function(areaId) return areaId == 12 and 1429 or nil end
        local starters = {
            { kind = "npc", zoneId = 12, x = 1, y = 2 },
            { kind = "npc", zoneId = 12, x = 3, y = 4 },
            { kind = "npc", zoneId = 9, x = 5, y = 6 },        -- subzona sin mapa
            { kind = "npc", zoneId = 9, x = 5, y = 6 },
            { kind = "npc", zoneId = 33, x = 5, y = 6 },
            { kind = "npc", zoneId = 1584 },                   -- instancia: sin coordenadas
            { kind = "item", id = 7 },                         -- ítem: no cuenta
        }
        local cov = ns.Waypoint.StarterCoverage(starters, resolve)
        assert.are.equal(5, cov.total)          -- con zona y coordenadas
        assert.are.equal(2, cov.ok)
        assert.are.equal(1, cov.noCoords)
        assert.are.same({ { id = 9, count = 2 }, { id = 33, count = 1 } }, cov.missing) -- más afectados primero
    end)

    it("cobertura: cuántas zonas se resuelven y cuáles no", function()
        local index = ns.Waypoint.BuildIndex(maps)
        local names = { [12] = "Bosque de Elwynn", [1519] = "Ciudad de Ventormenta", [5] = "Desconocida" }
        local cov = ns.Waypoint.Coverage({ 12, 1519, 5, 77 }, function(id) return names[id] end, index)
        assert.are.equal(2, cov.resolved)
        assert.are.equal(4, cov.total)
        assert.are.same({ { id = 5, name = "Desconocida" }, { id = 77 } }, cov.missing)
    end)
end)
