local H = require("tests.helpers")

-- Regresión: cadenas muy entrelazadas (tipo "Mea Culpa, Lord Valthalak") colgaban el juego porque
-- el árbol se construía recorriendo cada camino por separado (crecimiento exponencial).
describe("Rendimiento con cadenas entrelazadas", function()
    -- Nivel i: dos misiones A_i y B_i, cada una necesita A_(i-1) y B_(i-1) → 2^LEVELS caminos.
    local LEVELS = 20
    local q = {}
    local function A(i) return 1000 + i end
    local function B(i) return 2000 + i end
    q[A(1)] = { id = A(1), name = "A1" }
    q[B(1)] = { id = B(1), name = "B1" }
    for i = 2, LEVELS do
        q[A(i)] = { id = A(i), name = "A" .. i, preAll = { A(i - 1), B(i - 1) } }
        q[B(i)] = { id = B(i), name = "B" .. i, preAll = { A(i - 1), B(i - 1) } }
    end
    local TARGET = 9999
    q[TARGET] = { id = TARGET, name = "Objetivo", preAll = { A(LEVELS), B(LEVELS) } }
    local provider = H.fakeProvider(q)
    local calls = 0
    local getQuest = provider.GetQuest
    function provider:GetQuest(id)
        calls = calls + 1
        return getQuest(self, id)
    end

    local ns
    setup(function()
        ns = H.load({ "Locales/enUS.lua", "Logic/Requirements.lua", "Logic/Plan.lua", "UI/Output.lua",
                      "UI/TreeLayout.lua" })
    end)

    it("el árbol comparte nodos y se construye en tiempo lineal", function()
        calls = 0
        local chain = ns.Requirements.BuildChain(TARGET, provider, H.fakePlayer({}))
        local a20 = chain.groups[1].children[1]
        local b20 = chain.groups[1].children[2]
        -- A19 es el mismo nodo bajo A20 y bajo B20
        assert.are.equal(a20.groups[1].children[1], b20.groups[1].children[1])
        assert.is_true(calls < 50 * LEVELS, "demasiadas consultas: " .. calls)
    end)

    it("Evaluate, plan, filas y diagrama terminan y no repiten pasos", function()
        local player = H.fakePlayer({ level = 60 })
        local result = ns.Requirements.Evaluate(q[TARGET], player, provider)
        local plan = ns.Plan.Build(result, provider, player)
        assert.are.equal(2 * LEVELS + 1, #plan.steps)
        assert.is_true(#ns.Output.ToRows(result) < 10 * LEVELS)
        local layout = ns.TreeLayout.Build(result.chain)
        assert.are.equal(2 * LEVELS + 1, #layout.nodes)
    end)

    it("los ciclos se siguen detectando con nodos compartidos", function()
        local c = {
            [1] = { id = 1, name = "X", preAll = { 2 } },
            [2] = { id = 2, name = "Y", preAll = { 1 } },
        }
        local chain = ns.Requirements.BuildChain(1, H.fakeProvider(c), H.fakePlayer({}))
        assert.is_true(chain.groups[1].children[1].groups[1].children[1].cycle)
    end)
end)
