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

    describe("orden en cadenas grandes", function()
        local q = {
            -- "UNA de": 51 es de otra clase (classes = 2), 52 sí
            [51] = { id = 51, name = "Variante clase 2", classes = 2 },
            [52] = { id = 52, name = "Variante clase 1", classes = 1 },
            [53] = { id = 53, name = "Elige variante", preAny = { 51, 52 } },
            -- todas de otra clase: se dejan todas (si no, el grupo quedaría vacío)
            [54] = { id = 54, name = "Otra 1", classes = 2 },
            [55] = { id = 55, name = "Otra 2", classes = 2 },
            [56] = { id = 56, name = "Sin opción", preAny = { 54, 55 } },
            -- línea larga: 60 la necesitan 61 (fila contigua) y 63 (dos filas más abajo)
            [60] = { id = 60, name = "Base" },
            [61] = { id = 61, name = "Medio", preAll = { 60 } },
            [62] = { id = 62, name = "Medio 2", preAll = { 61 } },
            [63] = { id = 63, name = "Final", preAll = { 62, 60 } },
            -- variantes por clase con el mismo nombre, ninguna para la clase 1, cada una con su previa
            [70] = { id = 70, name = "Base var" },
            [71] = { id = 71, name = "Propuesta", classes = 2, preAll = { 70 } },
            [72] = { id = 72, name = "Propuesta", classes = 4, preAll = { 70 } },
            [73] = { id = 73, name = "Propuesta", classes = 8, preAll = { 70 } },
            [74] = { id = 74, name = "Otra cosa", classes = 2 },
            [75] = { id = 75, name = "Artefacto", preAny = { 71, 72, 73, 74 } },
            -- dos grupos "UNA de" con las mismas variantes: la caja agrupada se comparte
            [76] = { id = 76, name = "Usa A", preAny = { 71, 72, 73 } },
            [77] = { id = 77, name = "Usa B", preAny = { 71, 72, 73 } },
            [78] = { id = 78, name = "Final var", preAll = { 76, 77 } },
        }
        local pr = H.fakeProvider(q)

        local function build(id, opts, playerOpts)
            local chain = ns.Requirements.BuildChain(id, pr, H.fakePlayer(playerOpts or { class = 1 }))
            return ns.TreeLayout.Build(chain, opts)
        end

        local function count(l, kind)
            local n = 0
            for _, node in ipairs(l.nodes) do
                if node.kind == kind then n = n + 1 end
            end
            return n
        end

        it("oculta alternativas que la raza/clase no permite y quita la unión si queda una", function()
            local l = build(53)
            assert.is_nil(byId(l, 51))
            assert(byId(l, 52), "falta la variante permitida")
            assert.are.equal(0, count(l, "any"))
            assert.is_true(l.hiddenAlternatives >= 1)
        end)

        it("con hideNotAllowed = false se ven todas", function()
            local l = build(53, { hideNotAllowed = false })
            assert(byId(l, 51))
            assert.are.equal(1, count(l, "any"))
        end)

        it("si ninguna alternativa está permitida se dejan todas", function()
            local l = build(56)
            assert(byId(l, 54) and byId(l, 55))
        end)

        it("variantes con el mismo nombre: una sola caja ×N que avisa si ninguna es para ti", function()
            local l = build(75)
            local merged
            for _, n in ipairs(l.nodes) do
                if n.name == "Propuesta" then
                    assert.is_nil(merged, "Propuesta aparece más de una vez")
                    merged = n
                end
            end
            assert.are.equal(3, merged.variants)
            assert.is_true(merged.noneAllowed)
            assert(byId(l, 74), "la alternativa de otro nombre sigue aparte")
            assert.are.equal(1, count(l, "any"))
            -- sus previas (las de todas las variantes) cuelgan de la caja, una sola vez
            assert.is_true(hasEdge(l, byId(l, 70), merged))
            assert.is_true(l.hiddenAlternatives >= 2)
        end)

        it("la caja agrupada se comparte entre grupos con las mismas variantes", function()
            local l = build(78)
            local n = 0
            for _, node in ipairs(l.nodes) do
                if node.name == "Propuesta" then n = n + 1 end
            end
            assert.are.equal(1, n)
            assert.are.equal(0, count(l, "any"))
        end)

        it("con hideNotAllowed = false no se agrupan", function()
            local l = build(76, { hideNotAllowed = false })
            assert(byId(l, 71) and byId(l, 72) and byId(l, 73))
            assert.is_nil(byId(l, 71).variants)
        end)

        it("si una variante es para tu clase, solo se ve esa", function()
            local l = build(76, nil, { class = 2 })
            assert(byId(l, 71))
            assert.is_nil(byId(l, 71).variants)
            assert.is_nil(byId(l, 72))
        end)

        it("una línea que salta filas pasa por puntos intermedios (uno por fila saltada)", function()
            local l = build(63)
            local base, final = byId(l, 60), byId(l, 63)
            assert.are.equal(3, final.row - base.row)
            for _, e in ipairs(l.edges) do
                if l.nodes[e.from] == base and l.nodes[e.to] == final then
                    assert.are.equal(2, #e.via)
                    for k, pt in ipairs(e.via) do assert.are.equal(base.row + k, pt.row) end
                    return
                end
            end
            error("falta la arista Base → Final")
        end)

        it("en cada fila nada se solapa", function()
            local l = build(63)
            local rows = {}
            for _, n in ipairs(l.nodes) do
                rows[n.row] = rows[n.row] or {}
                table.insert(rows[n.row], n.col)
            end
            for _, cols in pairs(rows) do
                table.sort(cols)
                for i = 2, #cols do assert.is_true(cols[i] - cols[i - 1] >= 0.5) end
            end
        end)
    end)

    describe("Route (líneas en codo)", function()
        local NODE_H, ROW_H = 40, 70
        local geom = {
            center = function(col, row) return 10 + col * 100, 10 + row * ROW_H + NODE_H / 2 end,
            halfH = function(n) return n.kind == "dummy" and 0 or NODE_H / 2 end,
            rowTop = function(row) return 10 + row * ROW_H end,
            gap = ROW_H - NODE_H,
        }

        local function horizontalYs(points)
            local ys = {}
            for i = 2, #points do
                if math.abs(points[i][2] - points[i - 1][2]) < 0.01 then ys[#ys + 1] = points[i][2] end
            end
            return ys
        end

        it("cada línea sale de abajo de su caja y llega arriba de la otra, solo en vertical, horizontal o chaflán",
            function()
            local l = layout(43)
            local routes = ns.TreeLayout.Route(l, geom)
            assert.are.equal(#l.edges, #routes)
            for _, r in ipairs(routes) do
                local from, to = l.nodes[r.from], l.nodes[r.to]
                local fx, fy = geom.center(from.col, from.row)
                local tx, ty = geom.center(to.col, to.row)
                assert.are.same({ fx, fy + NODE_H / 2 }, r.points[1])
                assert.are.same({ tx, ty - NODE_H / 2 }, r.points[#r.points])
                for i = 2, #r.points do
                    local dx = math.abs(r.points[i][1] - r.points[i - 1][1])
                    local dy = r.points[i][2] - r.points[i - 1][2]
                    assert.is_true(dy >= -0.01, "nunca sube")
                    assert.is_true(dx < 0.01 or math.abs(dy) < 0.01 or math.abs(dx - dy) < 0.01)
                end
            end
        end)

        it("las que llegan a la misma caja comparten el tramo horizontal, dentro del hueco", function()
            local l = layout(43)   -- tres previas → Ancha
            local ys = {}
            for _, r in ipairs(ns.TreeLayout.Route(l, geom)) do
                for _, y in ipairs(horizontalYs(r.points)) do ys[y] = true end
            end
            local n, y0 = 0, nil
            for y in pairs(ys) do n = n + 1; y0 = y end
            assert.are.equal(1, n)
            local target = byId(l, 43)
            assert.is_true(y0 < geom.rowTop(target.row) and y0 > geom.rowTop(target.row) - geom.gap)
        end)

        it("las que van a cajas distintas y se solaparían van por carriles distintos", function()
            local l = {
                nodes = {
                    { kind = "quest", col = 0, row = 0 }, { kind = "quest", col = 3, row = 0 },
                    { kind = "quest", col = 1, row = 1 }, { kind = "quest", col = 2, row = 1 },
                },
                edges = { { from = 1, to = 4, via = {} }, { from = 2, to = 3, via = {} } },
            }
            local r = ns.TreeLayout.Route(l, geom)
            local y1, y2 = horizontalYs(r[1].points)[1], horizontalYs(r[2].points)[1]
            assert.is_not_nil(y1)
            assert.is_not_nil(y2)
            assert.are_not.equal(y1, y2)
        end)

        it("misma columna: línea recta; la raíz virtual no se dibuja", function()
            local r = ns.TreeLayout.Route(layout(3), geom)
            for _, route in ipairs(r) do assert.are.equal(2, #route.points) end
            local l = {
                nodes = { { kind = "quest", col = 0, row = 0 }, { kind = "virtual", col = 0, row = 1 } },
                edges = { { from = 1, to = 2, via = {} } },
            }
            assert.are.equal(0, #ns.TreeLayout.Route(l, geom))
        end)
    end)

    it("route: solo la alternativa que elegiría el plan", function()
        ns = H.load({ "Logic/Requirements.lua", "Logic/Plan.lua", "UI/TreeLayout.lua" })
        local chain = ns.Requirements.BuildChain(12, provider, H.fakePlayer({ inLog = { 11 } }))
        local l = ns.TreeLayout.Build(chain, { route = true })
        assert.is_nil(byId(l, 10))
        assert(byId(l, 11), "debe quedarse la que está en el registro (empate)")
    end)

    describe("cadena entera (raíz virtual con los finales)", function()
        -- 1 → 2 → 3 (Target) y 2 → 50 (otra rama): elegida la 2
        local function full(selected, ends, opts)
            local player = H.fakePlayer(opts)
            local root = { virtual = true, groups = { { mode = "all", children = {} } } }
            for _, e in ipairs(ends) do
                table.insert(root.groups[1].children, ns.Requirements.BuildChain(e, provider, player))
            end
            return ns.TreeLayout.Build(root, { targetId = selected })
        end
        quests[50] = { id = 50, name = "Rama", preAll = { 2 } }

        it("dibuja los finales y lo que llevan detrás; la raíz virtual no ocupa fila", function()
            local l = full(2, { 3, 50 })
            local a, b, t, r = byId(l, 1), byId(l, 2), byId(l, 3), byId(l, 50)
            assert(a and b and t and r, "faltan nodos")
            assert.are.equal("target", b.kind)        -- la elegida
            assert.are.equal("quest", t.kind)
            assert.are.equal(0, a.row)
            assert.are.equal(1, b.row)
            assert.are.equal(2, t.row)
            assert.are.equal(2, r.row)
            assert.are.equal(3, l.rows)               -- sin la fila de la raíz virtual
            local virtual = 0
            for _, n in ipairs(l.nodes) do if n.kind == "virtual" then virtual = virtual + 1 end end
            assert.are.equal(1, virtual)
            assert.is_true(hasEdge(l, b, t))
            assert.is_true(hasEdge(l, b, r))
        end)

        it("las completadas también se despliegan (si no, la elegida podría no salir)", function()
            local l = full(1, { 3 }, { completed = { 1, 2, 3 } })
            assert(byId(l, 1), "falta la elegida")
            assert.are.equal("target", byId(l, 1).kind)
        end)
    end)
end)

describe("TreeLayout con una cadena grande", function()
    -- 8 niveles; cada nivel necesita TODAS las del anterior que tengan el mismo par/impar y UNA de dos variantes
    local q, id = {}, 100
    local prev = {}
    for _ = 1, 8 do
        local cur = {}
        for k = 1, 3 do
            id = id + 1
            local pre = {}
            for _, p in ipairs(prev) do
                if (p + k) % 2 == 0 then pre[#pre + 1] = p end
            end
            q[id] = { id = id, name = "Q" .. id, preAll = (#pre > 0) and pre or nil }
            cur[#cur + 1] = id
        end
        prev = cur
    end
    id = id + 1
    q[id] = { id = id, name = "Objetivo", preAll = prev }
    local target = id
    local provider = H.fakeProvider(q)

    -- cruces entre líneas de filas contiguas (usando los puntos intermedios)
    local function crossings(l)
        local segs = {}
        for _, e in ipairs(l.edges) do
            local pts = { { col = l.nodes[e.from].col, row = l.nodes[e.from].row } }
            for _, v in ipairs(e.via) do pts[#pts + 1] = v end
            pts[#pts + 1] = { col = l.nodes[e.to].col, row = l.nodes[e.to].row }
            for i = 1, #pts - 1 do segs[#segs + 1] = { pts[i], pts[i + 1] } end
        end
        local n = 0
        for i = 1, #segs do
            for j = i + 1, #segs do
                local a, b = segs[i], segs[j]
                if a[1].row == b[1].row then
                    local d1 = a[1].col - b[1].col
                    local d2 = a[2].col - b[2].col
                    if d1 * d2 < 0 then n = n + 1 end
                end
            end
        end
        return n
    end

    it("se calcula, no se solapa y tiene pocos cruces", function()
        local ns = H.load({ "Logic/Requirements.lua", "UI/TreeLayout.lua" })
        local chain = ns.Requirements.BuildChain(target, provider, H.fakePlayer({}))
        local l = ns.TreeLayout.Build(chain)
        assert.is_true(#l.nodes > 20)
        local rows = {}
        for _, n in ipairs(l.nodes) do
            rows[n.row] = rows[n.row] or {}
            table.insert(rows[n.row], n.col)
        end
        for _, cols in pairs(rows) do
            table.sort(cols)
            for i = 2, #cols do assert.is_true(cols[i] - cols[i - 1] >= 0.5 - 1e-9) end
        end
        assert.is_true(crossings(l) <= 10, "demasiados cruces: " .. crossings(l))
    end)
end)
