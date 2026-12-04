local H = require("tests.helpers")

-- Rediseño (fase 3), partes puras: filtros rápidos de la búsqueda, misiones recientes, pantalla de inicio y
-- camino resaltado del árbol.
describe("Fase 3 (puro)", function()
    local ns

    before_each(function()
        ns = H.load({ "Locales/enUS.lua", "UI/Output.lua", "UI/TreeLayout.lua" })
    end)

    describe("Output.FilterMatches", function()
        local status = { [1] = "done", [2] = "available", [3] = "active", [4] = "blocked", [5] = "unknown" }
        local matches = { { id = 1 }, { id = 2 }, { id = 3 }, { id = 4 }, { id = 5 }, total = 9, hidden = 2 }
        local function statusOf(id) return status[id] end

        it("cuenta cada filtro; en curso va con disponibles y lo desconocido solo en todas", function()
            local all, counts = ns.Output.FilterMatches(matches, statusOf, "all")
            assert.are.equal(5, #all)
            assert.are.same({ all = 5, available = 2, blocked = 1, done = 1 }, counts)
            assert.are.equal(9, all.total)
            assert.are.equal(2, all.hidden)
        end)

        it("deja solo las del filtro, en el mismo orden", function()
            local avail = ns.Output.FilterMatches(matches, statusOf, "available")
            assert.are.same({ 2, 3 }, { avail[1].id, avail[2].id })
            assert.are.equal(1, #ns.Output.FilterMatches(matches, statusOf, "done"))
            assert.are.equal(5, #ns.Output.FilterMatches(matches, statusOf, nil))
        end)
    end)

    it("PushRecent: al principio, sin repetir y con tope", function()
        local list = { 1, 2, 3 }
        ns.Output.PushRecent(list, 2, 3)
        assert.are.same({ 2, 1, 3 }, list)
        ns.Output.PushRecent(list, 9, 3)
        assert.are.same({ 9, 2, 1 }, list)
    end)

    it("HomeRows: seguidas, recientes (sin repetir las seguidas) y consejos", function()
        local names = { [10] = "Seguida", [11] = "Reciente" }
        local rows = ns.Output.HomeRows({ 10 }, { 10, 11 }, function(id) return names[id], "available" end)
        local texts, quests = {}, {}
        for _, r in ipairs(rows) do
            texts[#texts + 1] = r.text
            if r.questId then quests[#quests + 1] = r.questId end
        end
        local all = table.concat(texts, "\n")
        assert.are.equal("header", rows[1].kind)
        assert(all:find(ns.L["HOME_TRACKED"], 1, true), all)
        assert(all:find(ns.L["HOME_RECENT"], 1, true), all)
        assert(all:find(ns.L["HOME_TIP_KEYS"], 1, true), all)
        assert.are.same({ 10, 11 }, quests)
        -- sin nada que mostrar: solo los consejos
        local empty = ns.Output.HomeRows({}, {}, function() end)
        for _, r in ipairs(empty) do assert.is_nil(r.questId) end
    end)

    it("TreeLayout.PathEdges: previas y siguientes de la caja, a cualquier distancia; no las ramas de al lado", function()
        -- 1 → 2 → 3 → 5 ; 4 → 5 ; 6 → 3 ; 5 → 7 (virtual)
        local layout = {
            nodes = { { id = 1 }, { id = 2 }, { id = 3 }, { id = 4 }, { id = 5 }, { id = 6 }, { kind = "virtual" } },
            edges = { { from = 1, to = 2 }, { from = 2, to = 3 }, { from = 3, to = 5 }, { from = 4, to = 5 },
                      { from = 6, to = 3 }, { from = 5, to = 7 } },
        }
        local path = ns.TreeLayout.PathEdges(layout, 2)
        assert.is_true(path["1>2"])
        assert.is_true(path["2>3"])
        assert.is_true(path["3>5"])
        assert.is_nil(path["4>5"])    -- otra previa de la siguiente: no es camino de 2
        assert.is_nil(path["6>3"])
        assert.is_nil(path["5>7"])    -- la raíz virtual no se dibuja
        assert.are.same({}, ns.TreeLayout.PathEdges(layout, nil))
    end)
end)
