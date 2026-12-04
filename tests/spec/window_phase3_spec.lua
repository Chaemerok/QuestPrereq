local WoW = require("tests.mocks.wow")

-- Rediseño (fase 3) en la ventana: filtros rápidos, teclado, pantalla de inicio y camino del árbol.
describe("Ventana: filtros, teclado e inicio", function()
    local ns

    local function search()
        WoW.install({ level = 10, completed = { 900001 } })
        ns = WoW.loadAddon()
        ns.MainFrame:Toggle()
        ns.MainFrame:Search("Ejemplo", false)
    end

    local function matchIds()
        local ids = {}
        for _, r in ipairs(ns.MainFrame:GetMatchRows()) do
            if r.kind == "match" then ids[#ids + 1] = r.questId end
        end
        return ids
    end

    it("filtro rápido: solo las completadas; volver a todas", function()
        search()
        local total = #matchIds()
        assert.is_true(total > 1)
        ns.MainFrame:SetFilter("done")
        assert.are.same({ 900001 }, matchIds())
        local _, counts = ns.MainFrame:GetFilteredMatches()
        assert.are.equal(1, counts.done)
        assert.are.equal(total, counts.all)
        ns.MainFrame:SetFilter("all")
        assert.are.equal(total, #matchIds())
    end)

    it("filtro sin resultados: lo dice", function()
        search()
        ns.MainFrame:SetFilter("available")
        local _, counts = ns.MainFrame:GetFilteredMatches()
        if counts.available == 0 then
            assert.are.equal(ns.L["FILTER_EMPTY"], ns.MainFrame:GetMatchRows()[2].text)
        end
    end)

    it("flechas: eligen resultado (con tope) y Enter lo abre", function()
        search()
        ns.MainFrame:MoveCursor(1)
        local first = ns.MainFrame:GetGroupedMatches()[1].match.id
        assert.are.equal(first, ns.MainFrame:GetCursorQuest())
        ns.MainFrame:MoveCursor(-1)   -- no pasa de la primera
        assert.are.equal(first, ns.MainFrame:GetCursorQuest())
        ns.MainFrame:MoveCursor(1)
        local second = ns.MainFrame:GetGroupedMatches()[2].match.id
        assert.are.equal(second, ns.MainFrame:GetCursorQuest())
        local box = ns.MainFrame.editBox
        box:GetScript("OnEnterPressed")(box)
        assert.are.equal(second, ns.MainFrame:GetHeader().subtitle:GetText():match("ID (%d+)") + 0)
    end)

    it("inicio: sin misión abierta muestra la pantalla de inicio; '<' sin anterior vuelve a ella", function()
        search()
        assert.are.equal(ns.L["HOME_TITLE"], ns.MainFrame:GetHeader().title:GetText())
        ns.MainFrame:OpenQuest(900004)
        ns.MainFrame:Back()
        local rows = ns.MainFrame:GetRows()
        local found
        for _, r in ipairs(rows) do if r.kind == "home" then found = r end end
        assert.are.equal(900004, found.questId)
        assert.are.same({ 900004 }, ns.db.recent)
    end)

    it("árbol: el camino de la misión elegida", function()
        search()
        ns.MainFrame:OpenQuest(900004, false, "tree")
        local layout = ns.MainFrame:GetTreeLayout()
        local idx
        for i, n in ipairs(layout.nodes) do if n.id == 900004 then idx = i end end
        assert(next(ns.TreeLayout.PathEdges(layout, idx)), "la elegida tiene previas: su camino no está vacío")
    end)
end)
