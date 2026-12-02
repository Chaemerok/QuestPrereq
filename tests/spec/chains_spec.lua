local H = require("tests.helpers")

-- Logic/Chains.lua: agrupa los resultados de búsqueda por línea de misiones.
describe("Chains.Group", function()
    local ns
    setup(function()
        ns = H.load({ "Logic/Chains.lua" })
    end)

    local function prereqsFrom(t)
        return function(id) return t[id] end
    end

    local function flat(list)
        local out = {}
        for _, e in ipairs(list) do out[#out + 1] = { e.id, e.depth } end
        return out
    end

    it("la final de la cadena queda arriba y sus previas debajo, tabuladas y en orden de la cadena", function()
        -- 1 → 2 → 3 (final); 9 suelta
        local pre = prereqsFrom({ [2] = { 1 }, [3] = { 2 } })
        local g = ns.Chains.Group({ 2, 9, 1, 3 }, pre)
        assert.are.same({ { 3, 0 }, { 1, 1 }, { 2, 1 }, { 9, 0 } }, flat(g))
    end)

    it("enlaza a través de misiones que no salen en la búsqueda", function()
        -- 1 → 50 → 3: 50 no coincide con la búsqueda
        local pre = prereqsFrom({ [50] = { 1 }, [3] = { 50 } })
        assert.are.same({ { 3, 0 }, { 1, 1 } }, flat(ns.Chains.Group({ 1, 3 }, pre)))
    end)

    it("los bloques siguen el orden de relevancia de su mejor resultado", function()
        local pre = prereqsFrom({ [2] = { 1 }, [6] = { 5 } })
        local g = ns.Chains.Group({ 5, 1, 2, 6 }, pre)
        assert.are.same({ { 6, 0 }, { 5, 1 }, { 2, 0 }, { 1, 1 } }, flat(g))
    end)

    it("ramas: una previa común va solo con la primera final", function()
        -- 1 → 2 → 3 y 1 → 2 → 4 (como 900003/900004)
        local pre = prereqsFrom({ [2] = { 1 }, [3] = { 2 }, [4] = { 2 } })
        local g = ns.Chains.Group({ 1, 2, 3, 4 }, pre)
        assert.are.same({ { 3, 0 }, { 1, 1 }, { 2, 1 }, { 4, 0 } }, flat(g))
    end)

    it("los breadcrumbs cuelgan de la misión a la que llevan", function()
        local pre = prereqsFrom({ [3] = { 2 } })
        local crumbs = { [7] = 2 }   -- 7 es breadcrumb de 2
        local g = ns.Chains.Group({ 7, 3 }, pre, function(id) return crumbs[id] end)
        assert.are.same({ { 3, 0 }, { 7, 1 } }, flat(g))
    end)

    it("aguanta ciclos y respeta el tope de nodos por misión", function()
        local pre = prereqsFrom({ [1] = { 2 }, [2] = { 1 } })
        local g = ns.Chains.Group({ 1, 2 }, pre)
        assert.are.equal(2, #g)
        -- cadena larga: con tope 3 no llega hasta 1
        local long = {}
        for i = 2, 10 do long[i] = { i - 1 } end
        g = ns.Chains.Group({ 1, 10 }, prereqsFrom(long), nil, 3)
        assert.are.same({ { 1, 0 }, { 10, 0 } }, flat(g))
    end)

    it("lista vacía o nil", function()
        assert.are.same({}, ns.Chains.Group({}, prereqsFrom({})))
        assert.are.same({}, ns.Chains.Group(nil, prereqsFrom({})))
    end)
end)
