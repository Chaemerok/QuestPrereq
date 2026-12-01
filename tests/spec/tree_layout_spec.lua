local H = require("tests.helpers")

-- UI/TreeLayout.lua: disposición del diagrama de misiones previas (pura).
describe("TreeLayout", function()
    local ns
    local quests = {
        [1] = { id = 1, name = "A" },
        [2] = { id = 2, name = "B", preAll = { 1 } },
        [3] = { id = 3, name = "Target", preAll = { 2 } },
        -- "UNA de" 10 o 11
        [10] = { id = 10, name = "Op1" },
        [11] = { id = 11, name = "Op2" },
        [12] = { id = 12, name = "Elige", preAny = { 10, 11 } },
        -- compartida: 20 la necesitan 21 y 23 (23 también necesita 21) → camino más largo
        [20] = { id = 20, name = "Comun" },
        [21] = { id = 21, name = "Medio", preAll = { 20 } },
        [23] = { id = 23, name = "Union", preAll = { 21, 20 } },
        -- completada con historia: no se despliega
        [30] = { id = 30, name = "Vieja" },
        [31] = { id = 31, name = "Hecha", preAll = { 30 } },
        [32] = { id = 32, name = "Tras hecha", preAll = { 31 } },
        -- varias hojas al mismo nivel
        [40] = { id = 40, name = "H1" }, [41] = { id = 41, name = "H2" }, [42] = { id = 42, name = "H3" },
        [43] = { id = 43, name = "Ancha", preAll = { 40, 41, 42 } },
    }
    local provider = H.fakeProvider(quests)

    setup(function()
        ns = H.load({ "Logic/Requirements.lua", "UI/TreeLayout.lua" })
    end)

    local function layout(id, opts)
        local chain = ns.Requirements.BuildChain(id, provider, H.fakePlayer(opts))
        return ns.TreeLayout.Build(chain)
    end

    local function byId(l, id)
        for _, n in ipairs(l.nodes) do
            if n.id == id and n.kind ~= "any" then return n end
        end
    end

    local function hasEdge(l, fromNode, toNode)
        for _, e in ipairs(l.edges) do
            if l.nodes[e.from] == fromNode and l.nodes[e.to] == toNode then return true end
        end
        return false
    end

    it("cadena lineal: previas arriba, objetivo abajo, misma columna", function()
        local l = layout(3, {})
        local a, b, t = byId(l, 1), byId(l, 2), byId(l, 3)
        assert.are.equal(0, a.row)
        assert.are.equal(1, b.row)
        assert.are.equal(2, t.row)
        assert.are.equal("target", t.kind)
        assert.are.equal(a.col, t.col)
        assert.are.equal(3, l.rows)
        -- aristas: de la previa (arriba) a la que la necesita (abajo)
        assert.is_true(hasEdge(l, a, b))
        assert.is_true(hasEdge(l, b, t))
    end)

    it("'UNA de' con varias opciones añade un nodo de unión", function()
        local l = layout(12, {})
        local junction
        for _, n in ipairs(l.nodes) do
            if n.kind == "any" then junction = n end
        end
        assert(junction, "falta el nodo de unión")
        assert.is_true(hasEdge(l, byId(l, 10), junction))
        assert.is_true(hasEdge(l, byId(l, 11), junction))
        assert.is_true(hasEdge(l, junction, byId(l, 12)))
        assert.is_true(junction.row > byId(l, 10).row and junction.row < byId(l, 12).row)
    end)

    it("misión compartida: un solo nodo, colocado por el camino más largo", function()
        local l = layout(23, {})
        local count = 0
        for _, n in ipairs(l.nodes) do
            if n.id == 20 then count = count + 1 end
        end
        assert.are.equal(1, count)
        local comun, medio, union = byId(l, 20), byId(l, 21), byId(l, 23)
        assert.is_true(comun.row < medio.row and medio.row < union.row)
        assert.is_true(hasEdge(l, comun, medio))
        assert.is_true(hasEdge(l, comun, union))
    end)

    it("una completada no despliega su historia", function()
        local l = layout(32, { completed = { 30, 31 } })
        assert.is_nil(byId(l, 30))
        assert.is_true(byId(l, 31).completed)
        assert.are.equal(2, #l.nodes)
    end)

    it("varias previas en la misma fila no se solapan y el objetivo queda centrado", function()
        local l = layout(43, {})
        local cols = {}
        for _, id in ipairs({ 40, 41, 42 }) do
            local n = byId(l, id)
            assert.are.equal(0, n.row)
            assert.is_nil(cols[n.col], "columnas repetidas")
            cols[n.col] = true
        end
        assert.are.equal(3, l.cols)
        assert.are.equal(1, byId(l, 43).col) -- media de 0, 1 y 2
    end)

    it("las misiones en el registro se marcan", function()
        local l = layout(3, { inLog = { 2 } })
        assert.is_true(byId(l, 2).inLog)
    end)
end)
