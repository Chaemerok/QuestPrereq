local H = require("tests.helpers")

-- Logic/Plan.lua: "¿Qué me falta?" — orden sugerido de misiones para desbloquear la objetivo.
describe("Plan", function()
    local ns
    local quests = {
        [1] = { id = 1, name = "A", minLevel = 1 },
        [2] = { id = 2, name = "B", minLevel = 3, preAll = { 1 } },
        [3] = { id = 3, name = "C", minLevel = 5, preAll = { 2 } },
        [4] = { id = 4, name = "Target", minLevel = 8, preAll = { 3 } },
        -- "UNA de": 10 (larga: 11 → 12 → 10) o 13 (corta)
        [11] = { id = 11, name = "Larga1" },
        [12] = { id = 12, name = "Larga2", preAll = { 11 } },
        [10] = { id = 10, name = "Larga3", preAll = { 12 } },
        [13] = { id = 13, name = "Corta" },
        [14] = { id = 14, name = "Elige", preAny = { 10, 13 } },
        -- compartida: 20 la necesitan 21 y 22
        [20] = { id = 20, name = "Comun" },
        [21] = { id = 21, name = "Rama1", preAll = { 20 } },
        [22] = { id = 22, name = "Rama2", preAll = { 20 } },
        [23] = { id = 23, name = "Union", preAll = { 21, 22 } },
        -- datos incompletos
        [30] = { id = 30, name = "SinDatos", preAll = { 999 } },
        -- empate en "UNA de": se prefiere la que está en el registro
        [40] = { id = 40, name = "Alt1" },
        [41] = { id = 41, name = "Alt2" },
        [42] = { id = 42, name = "Empate", preAny = { 40, 41 } },
    }
    local provider = H.fakeProvider(quests)

    setup(function()
        ns = H.load({ "Logic/Requirements.lua", "Logic/Plan.lua" })
    end)

    local function plan(id, opts)
        local result = ns.Requirements.Evaluate(quests[id], H.fakePlayer(opts), provider)
        return ns.Plan.Build(result, provider)
    end

    local function ids(p)
        local out = {}
        for i, s in ipairs(p.steps) do out[i] = s.id end
        return table.concat(out, ",")
    end

    it("cadena lineal: requisitos antes, completadas fuera, objetivo al final", function()
        local p = plan(4, { completed = { 1 } })
        assert.are.equal("2,3,4", ids(p))
        assert.is_true(p.steps[#p.steps].target)
        assert.are.equal(3, p.steps[1].minLevel)
    end)

    it("sin nada completado incluye toda la cadena", function()
        assert.are.equal("1,2,3,4", ids(plan(4, {})))
    end)

    it("'UNA de': elige la alternativa con menos pasos y lo indica", function()
        local p = plan(14, {})
        assert.are.equal("13,14", ids(p))
        assert.are.equal(2, p.steps[1].alternatives)
    end)

    it("'UNA de' ya cumplida por una completada: no añade pasos", function()
        assert.are.equal("14", ids(plan(14, { completed = { 10 } })))   -- la larga ya hecha
        -- con la larga a medias (11 y 12 hechas) cuesta 1 paso, igual que la corta: empate → menor ID
        assert.are.equal("10,14", ids(plan(14, { completed = { 11, 12 } })))
    end)

    it("empate en 'UNA de': prefiere la que ya está en el registro y la marca", function()
        local p = plan(42, { inLog = { 41 } })
        assert.are.equal("41,42", ids(p))
        assert.is_true(p.steps[1].inLog)
    end)

    it("misión compartida aparece una sola vez", function()
        assert.are.equal("20,21,22,23", ids(plan(23, {})))
    end)

    it("misión sin datos: paso marcado como desconocido", function()
        local p = plan(30, {})
        assert.are.equal("999,30", ids(p))
        assert.is_true(p.steps[1].unknown)
        assert.is_true(p.unknown)
    end)

    it("objetivo ya completado: plan vacío", function()
        local p = plan(4, { completed = { 1, 2, 3, 4 } })
        assert.are.equal(0, #p.steps)
        assert.is_true(p.done)
    end)

    it("excluyente completada: plan bloqueado", function()
        local q = { [50] = { id = 50, name = "X" }, [51] = { id = 51, name = "Y", exclusiveTo = { 50 } } }
        local pr = H.fakeProvider(q)
        local result = ns.Requirements.Evaluate(q[51], H.fakePlayer({ completed = { 50 } }), pr)
        local p = ns.Plan.Build(result, pr)
        assert.is_true(p.blocked)
    end)
end)

describe("Output.PlanRows", function()
    local ns
    local quests = {
        [1] = { id = 1, name = "A", minLevel = 2 },
        [2] = { id = 2, name = "B", minLevel = 4 },
        [3] = { id = 3, name = "Target", minLevel = 6, preAll = { 1 }, preAny = { 2, 9 },
                skill = { id = 164, value = 50 } },
        [9] = { id = 9, name = "Larga", preAll = { 1, 2 } },
    }
    local provider = H.fakeProvider(quests)

    before_each(function()
        ns = H.load({ "Locales/enUS.lua", "Logic/Requirements.lua", "Logic/Plan.lua", "UI/Output.lua" })
    end)

    local function rows(id, opts)
        local result = ns.Requirements.Evaluate(quests[id], H.fakePlayer(opts), provider)
        return ns.Output.PlanRows(result, ns.Plan.Build(result, provider))
    end

    local function text(rs)
        local out = {}
        for _, r in ipairs(rs) do out[#out + 1] = ns.Output.RowText(r) end
        return table.concat(out, "\n")
    end

    it("lista los pasos numerados con nivel, estado y alternativas, y los requisitos que no son misiones", function()
        local all = text(rows(3, { level = 1, inLog = { 1 } }))
        assert(all:find("1. A [1]", 1, true), all)
        assert(all:find(ns.L["PLAN_IN_LOG"], 1, true), all)
        assert(all:find("2. B [2]", 1, true), all)
        assert(all:find(ns.L["PLAN_CHOICE"]:format(2), 1, true), all)
        assert(all:find("3. Target [3]", 1, true), all)
        assert(all:find(ns.L["PLAN_ALSO"], 1, true), all)
        assert(all:find("Skill", 1, true), all)
        assert(all:find("Level 6", 1, true), all)
    end)

    it("las filas de pasos llevan questId (clic en la ventana)", function()
        local rs = rows(3, {})
        local found = false
        for _, r in ipairs(rs) do
            if r.questId == 2 then found = true end
        end
        assert.is_true(found)
    end)

    it("ya completada / bloqueada / nada pendiente", function()
        assert(text(rows(1, { completed = { 1 } })):find(ns.L["ALREADY_DONE"], 1, true))
        local q = { [50] = { id = 50, name = "X" }, [51] = { id = 51, name = "Y", exclusiveTo = { 50 } } }
        local pr = H.fakeProvider(q)
        local r = ns.Requirements.Evaluate(q[51], H.fakePlayer({ completed = { 50 } }), pr)
        assert(text(ns.Output.PlanRows(r, ns.Plan.Build(r, pr))):find(ns.L["PLAN_BLOCKED"], 1, true))
        assert(text(rows(1, { level = 5 })):find(ns.L["CAN_ACCEPT"], 1, true))
    end)
end)
