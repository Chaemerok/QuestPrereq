local H = require("tests.helpers")

-- Logic/Followers.lua: índice inverso (misión → las que la tienen como previa) y finales de la cadena.
describe("Followers", function()
    local ns
    setup(function()
        ns = H.load({ "Logic/Followers.lua" })
    end)

    -- 1 → 2 → 3 ; 2 → 4 (rama) ; 5 suelta ; 6 tiene a 1 como "UNA de"
    local pre = {
        [2] = { preAll = { 1 } },
        [3] = { preAll = { 2 } },
        [4] = { preAny = { 2, 99 } },
        [6] = { preAny = { 1 } },
    }
    local function getPrereqs(id) return pre[id] end

    local function build(budget)
        local idx = ns.Followers.NewIndex({ 1, 2, 3, 4, 5, 6 }, getPrereqs)
        local steps = 0
        repeat steps = steps + 1 until ns.Followers.Step(idx, budget) or steps > 50
        return idx, steps
    end

    it("construye el índice por tramos", function()
        local idx, steps = build(2)
        assert.are.equal(3, steps)
        assert.is_true(idx.done)
        local f = ns.Followers.Get(idx, 2)
        table.sort(f)
        assert.are.same({ 3, 4 }, f)
        assert.are.same({ 4 }, ns.Followers.Get(idx, 99))
        assert.is_nil(ns.Followers.Get(idx, 3))
    end)

    it("finales de la cadena hacia delante", function()
        local idx = build(100)
        local get = function(id) return ns.Followers.Get(idx, id) end
        local r = ns.Followers.Collect(2, get)
        assert.are.same({ 3, 4 }, r.ends)
        assert.is_false(r.truncated)
        r = ns.Followers.Collect(1, get)
        assert.are.same({ 3, 4, 6 }, r.ends)
        -- sin siguientes: ninguna
        r = ns.Followers.Collect(5, get)
        assert.are.same({}, r.ends)
    end)

    it("aguanta ciclos y corta si la cadena es demasiado grande", function()
        local f = { [1] = { 2 }, [2] = { 1, 3 } }
        local r = ns.Followers.Collect(1, function(id) return f[id] end)
        assert.are.same({ 3 }, r.ends)
        local long = {}
        for i = 1, 100 do long[i] = { i + 1 } end
        r = ns.Followers.Collect(1, function(id) return long[id] end, 10)
        assert.is_true(r.truncated)
    end)
end)
