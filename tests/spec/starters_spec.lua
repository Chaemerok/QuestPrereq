local H = require("tests.helpers")

-- Logic/Starters.lua: quién da la misión y dónde (puro).
describe("Starters", function()
    local ns
    local quests = {
        [1] = { id = 1, name = "Q", starters = { npcs = { 10, 11, 12, 13 } } },
        [2] = { id = 2, name = "Obj", starters = { objects = { 20 }, items = { 30 } } },
        [3] = { id = 3, name = "Nada" },
        [4] = { id = 4, name = "NPC desconocido", starters = { npcs = { 99 } } },
    }
    local npcs = {
        -- zona habitual 2: se usa aunque haya otra zona con más puntos
        [10] = { id = 10, name = "Ana", subName = "Herrera", zoneId = 2,
                 spawns = { [1] = { { 1, 1 }, { 2, 2 }, { 3, 3 } }, [2] = { { 40.25, 60.5 } } } },
        -- sin zona habitual: zona de menor ID
        [11] = { id = 11, name = "Beto", spawns = { [9] = { { 5, 5 } }, [3] = { { 7, 8 } } } },
        -- instancia: coordenadas -1 → sin coordenadas
        [12] = { id = 12, name = "Caro", zoneId = 4, spawns = { [4] = { { -1, -1 } } } },
        [13] = { id = 13, name = "Dani" },
    }
    local objects = { [20] = { id = 20, name = "Cofre", zoneId = 5, spawns = { [5] = { { 10, 20 } } } } }
    local provider = H.fakeProvider(quests)
    function provider:GetNpc(id) return npcs[id] end
    function provider:GetObject(id) return objects[id] end
    function provider:GetItemName(id) return id == 30 and "Carta" or nil end
    local zones = { [2] = "Tanaris", [3] = "Durotar", [5] = "Feralas" }
    local player = { GetZoneName = function(id) return zones[id] end }

    setup(function()
        ns = H.load({ "Logic/Starters.lua" })
    end)

    it("NPC con su zona habitual, coordenadas y nº de apariciones extra", function()
        local s = ns.Starters.Describe(quests[1], provider, player)
        assert.are.equal(4, #s)
        assert.are.same({ kind = "npc", id = 10, name = "Ana", subName = "Herrera",
                          zoneId = 2, zoneName = "Tanaris", x = 40.25, y = 60.5, more = 3 }, s[1])
    end)

    it("sin zona habitual usa la de menor ID; zona sin nombre → nil", function()
        local s = ns.Starters.Describe(quests[1], provider, player)
        assert.are.equal(3, s[2].zoneId)
        assert.are.equal("Durotar", s[2].zoneName)
        assert.are.same({ 7, 8 }, { s[2].x, s[2].y })
    end)

    it("coordenadas negativas (instancia) o sin apariciones → sin coordenadas", function()
        local s = ns.Starters.Describe(quests[1], provider, player)
        assert.is_nil(s[3].x)
        assert.are.equal(4, s[3].zoneId)
        assert.is_nil(s[4].zoneId)
    end)

    it("objetos del mundo e ítems", function()
        local s = ns.Starters.Describe(quests[2], provider, player)
        assert.are.equal("object", s[1].kind)
        assert.are.equal("Feralas", s[1].zoneName)
        assert.are.same({ kind = "item", id = 30, name = "Carta" }, s[2])
    end)

    it("sin starters → lista vacía; NPC desconocido → marcado", function()
        assert.are.equal(0, #ns.Starters.Describe(quests[3], provider, player))
        local s = ns.Starters.Describe(quests[4], provider, player)
        assert.is_true(s[1].missing)
        assert.are.equal("#99", s[1].name)
    end)

    it("proveedor sin GetNpc y jugador sin GetZoneName no rompen", function()
        local s = ns.Starters.Describe(quests[1], H.fakeProvider(quests), {})
        assert.are.equal(4, #s)
        assert.is_true(s[1].missing)
    end)
end)

describe("Starters en la salida", function()
    local ns
    local quests = {
        [1] = { id = 1, name = "Previa", starters = { npcs = { 10 } } },
        [2] = { id = 2, name = "Objetivo", preAll = { 1 }, starters = { npcs = { 11 }, items = { 30 } } },
    }
    local npcs = {
        [10] = { id = 10, name = "Ana", zoneId = 2, spawns = { [2] = { { 40.26, 60.5 } } } },
        [11] = { id = 11, name = "Beto", subName = "Sabio", zoneId = 3,
                 spawns = { [3] = { { 7, 8 }, { 9, 9 } } } },
    }
    local provider = H.fakeProvider(quests)
    function provider:GetNpc(id) return npcs[id] end
    function provider:GetItemName(id) return id == 30 and "Carta" or nil end

    before_each(function()
        ns = H.load({ "Locales/enUS.lua", "Logic/Starters.lua", "Logic/Requirements.lua", "Logic/Plan.lua",
                      "UI/Output.lua" })
    end)

    local function text(rows)
        local out = {}
        for _, r in ipairs(rows) do out[#out + 1] = ns.Output.RowText(r) end
        return table.concat(out, "\n")
    end

    it("Evaluate adjunta result.starters y ToRows los muestra", function()
        local player = H.fakePlayer({ zones = { [3] = "Tanaris" } })
        local r = ns.Requirements.Evaluate(quests[2], player, provider)
        assert.are.equal(2, #r.starters)
        local all = text(ns.Output.ToRows(r))
        assert(all:find(ns.L["STARTED_BY"], 1, true), all)
        assert(all:find("Beto <Sabio> - Tanaris (7.0, 8.0) " .. ns.L["STARTER_MORE"]:format(1), 1, true), all)
        assert(all:find(ns.L["STARTER_ITEM"]:format("Carta"), 1, true), all)
    end)

    it("zona sin nombre → #id", function()
        local r = ns.Requirements.Evaluate(quests[1], H.fakePlayer({}), provider)
        assert(text(ns.Output.ToRows(r)):find("Ana - #2 (40.3, 60.5)", 1, true))
    end)

    it("el plan muestra quién da cada paso", function()
        local player = H.fakePlayer({ zones = { [2] = "Durotar", [3] = "Tanaris" } })
        local r = ns.Requirements.Evaluate(quests[2], player, provider)
        local plan = ns.Plan.Build(r, provider, player)
        assert.are.equal("Ana", plan.steps[1].starter.name)
        local all = text(ns.Output.PlanRows(r, plan))
        assert(all:find("Ana - Durotar (40.3, 60.5)", 1, true), all)
    end)
end)
