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

describe("Plan: bloqueos, seguimiento y zonas", function()
    local ns
    local quests = {
        [1] = { id = 1, name = "A", minLevel = 1 },
        [2] = { id = 2, name = "B", minLevel = 20, preAll = { 1 }, skill = { id = 164, value = 75 } },
        [3] = { id = 3, name = "Target", minLevel = 22, preAll = { 2 }, repMin = { factionId = 72, value = 3000 } },
        -- "UNA de" con seguimiento
        [10] = { id = 10, name = "AltA" },
        [11] = { id = 11, name = "AltB" },
        [12] = { id = 12, name = "Elige", preAny = { 10, 11 } },
        -- zonas: 21 (zona 1) → 22 (zona 2) y 23 (zona 1) independientes; 24 necesita las tres
        [21] = { id = 21, name = "Z1a", starters = { npcs = { 501 } } },
        [22] = { id = 22, name = "Z2", starters = { npcs = { 502 } } },
        [23] = { id = 23, name = "Z1b", starters = { npcs = { 501 } } },
        [25] = { id = 25, name = "Z2b", preAll = { 22 }, starters = { npcs = { 502 } } },
        [24] = { id = 24, name = "Fin", preAll = { 21, 22, 23, 25 }, starters = { npcs = { 501 } } },
        [30] = { id = 30, name = "Clase", classes = 2 },  -- solo paladín
    }
    local provider = H.fakeProvider(quests)
    local npcs = { [501] = { name = "Uno", zoneId = 1 }, [502] = { name = "Dos", zoneId = 2 } }
    function provider:GetNpc(id) return npcs[id] end

    setup(function()
        ns = H.load({ "Logic/Requirements.lua", "Logic/Plan.lua", "Logic/Starters.lua" })
    end)

    local function plan(id, opts, buildOpts)
        local player = H.fakePlayer(opts)
        local result = ns.Requirements.Evaluate(quests[id], player, provider)
        return ns.Plan.Build(result, provider, player, buildOpts)
    end

    local function ids(steps)
        local out = {}
        for i, s in ipairs(steps) do out[i] = s.id end
        return table.concat(out, ",")
    end

    it("bloqueos de la objetivo con cuánto falta (nivel y reputación)", function()
        local p = plan(3, { level = 18, reps = { [72] = 1000 }, skills = { [164] = 80 } })
        local byKind = {}
        for _, b in ipairs(p.blockers) do byKind[b.kind] = b end
        assert.are.equal(4, byKind.level.missing)
        assert.are.equal(2000, byKind.repMin.missing)
        assert.is_nil(p.impossible)
    end)

    it("bloqueos de cada paso intermedio (nivel y profesión del paso 2)", function()
        local p = plan(3, { level = 18, skills = { [164] = 50 } })
        local step2 = p.steps[2]
        assert.are.equal(2, step2.id)
        local kinds = {}
        for _, b in ipairs(step2.blockers) do kinds[b.kind] = b.missing end
        assert.are.equal(2, kinds.level)
        assert.are.equal(25, kinds.skill)
        assert.is_nil(p.steps[1].blockers)
    end)

    it("raza/clase/facción que no permiten la misión: imposible", function()
        local p = plan(30, { class = 1 })
        assert.is_true(p.impossible)
        assert.is_true(p.blockers[1].permanent)
    end)

    it("siguiente paso: el primero con sus requisitos hechos", function()
        local p = plan(3, { level = 30, skills = { [164] = 80 } })
        assert.are.equal(1, p.next.id)
        p = plan(3, { level = 30, skills = { [164] = 80 }, completed = { 1 } })
        assert.are.equal(2, p.next.id)
    end)

    it("seguimiento: los pasos guardados se conservan marcados como hechos", function()
        local first = plan(3, { level = 30 })
        local keep = ns.Plan.StepIds(first)
        local p = plan(3, { level = 30, completed = { 1 } }, { keep = keep })
        assert.are.equal("1,2,3", ids(p.steps))
        assert.is_true(p.steps[1].done)
        assert.is_nil(p.steps[2].done)
        assert.are.equal(2, p.next.id)
        local done, total = ns.Plan.Progress(p)
        assert.are.equal(1, done)
        assert.are.equal(3, total)
        -- sin keep el paso hecho desaparece (comportamiento normal)
        assert.are.equal("2,3", ids(plan(3, { level = 30, completed = { 1 } }).steps))
    end)

    it("seguimiento en 'UNA de': se mantiene la alternativa elegida aunque esté hecha", function()
        local keep = ns.Plan.StepIds(plan(12, {}))   -- elige 10 (empate → menor ID)
        assert.is_true(keep[10])
        local p = plan(12, { completed = { 10 } }, { keep = keep })
        assert.are.equal("10,12", ids(p.steps))
        assert.is_true(p.steps[1].done)
        -- si la cumple con la OTRA alternativa, la guardada no se queda como pendiente
        assert.are.equal("12", ids(plan(12, { completed = { 11 } }, { keep = keep }).steps))
    end)

    it("withDone: incluye las previas ya hechas (posición en la cadena)", function()
        local p = plan(3, { level = 30, completed = { 1 } }, { withDone = true })
        assert.are.equal("1,2,3", ids(p.steps))
        assert.is_true(p.steps[1].done)
        assert.are.equal(2, p.next.id)
        local done, total = ns.Plan.Progress(p)
        assert.are.equal(1, done)
        assert.are.equal(3, total)
        -- "UNA de": la alternativa hecha, no la que elegiría el plan
        assert.are.equal("11,12", ids(plan(12, { completed = { 11 } }, { withDone = true }).steps))
        -- sin ninguna hecha, la que elige el plan (empate → menor ID)
        assert.are.equal("10,12", ids(plan(12, {}, { withDone = true }).steps))
    end)

    it("agrupar por zona sin romper el orden de requisitos", function()
        local p = plan(24, {})
        assert.are.equal("21,22,23,25,24", ids(p.steps))
        local byZone = ns.Plan.OrderByZone(p.steps)
        -- 21 (z1) → 23 (z1) → 22 (z2) → 25 (z2, necesita 22) → 24 (z1, necesita todo)
        assert.are.equal("21,23,22,25,24", ids(byZone))
        assert.are.equal("21,22,23,25,24", ids(p.steps)) -- no modifica el original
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
        local player = H.fakePlayer(opts)
        local result = ns.Requirements.Evaluate(quests[id], player, provider)
        return ns.Output.PlanRows(result, ns.Plan.Build(result, provider, player))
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
        assert(all:find(ns.L["PLAN_BLOCKERS"], 1, true), all)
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

    it("marca el siguiente paso y los bloqueos de cada paso con cuánto falta", function()
        local all = text(rows(3, { level = 1 }))
        local level = ns.Output.DIM:format("(" .. ns.L["PLAN_LEVEL"]:format(2) .. ")")
        assert(all:find("A [1] " .. level .. " |cff00ff00" .. ns.L["PLAN_NEXT"], 1, true), all)
        assert(all:find(ns.L["PLAN_MISSING"]:format(1), 1, true), all)   -- paso A: nivel 2, tienes 1
        assert(all:find(ns.L["PLAN_MISSING"]:format(5), 1, true), all)   -- objetivo: nivel 6
    end)

    it("pasos hechos (seguimiento) en gris y agrupación por zona", function()
        local player = H.fakePlayer({ level = 1, completed = { 1 } })
        local result = ns.Requirements.Evaluate(quests[3], player, provider)
        local p = ns.Plan.Build(result, provider, player, { keep = { [1] = true, [2] = true, [3] = true } })
        local rs = ns.Output.PlanRows(result, p, { tracking = true, byZone = true })
        local all = text(rs)
        assert(all:find(ns.L["PLAN_TRACKING"]:format(1, 3), 1, true), all)
        assert(all:find("|cff8080801. A [1]|r", 1, true), all)
        assert(all:find(ns.L["PLAN_ZONE_UNKNOWN"], 1, true), all)
    end)

    it("raza o clase que no lo permite: lo dice y no lista pasos", function()
        local q = { [60] = { id = 60, name = "Pala", classes = 2, preAll = { 1 } }, [1] = quests[1] }
        local pr = H.fakeProvider(q)
        local player = H.fakePlayer({ class = 1 })
        local r = ns.Requirements.Evaluate(q[60], player, pr)
        local all = text(ns.Output.PlanRows(r, ns.Plan.Build(r, pr, player)))
        assert(all:find(ns.L["PLAN_IMPOSSIBLE"], 1, true), all)
        assert.is_nil(all:find(ns.L["PLAN_STEPS"], 1, true))
    end)

    it("ya completada / bloqueada / nada pendiente", function()
        assert(text(rows(1, { completed = { 1 } })):find(ns.L["ALREADY_DONE"], 1, true))
        local q = { [50] = { id = 50, name = "X" }, [51] = { id = 51, name = "Y", exclusiveTo = { 50 } } }
        local pr = H.fakeProvider(q)
        local r = ns.Requirements.Evaluate(q[51], H.fakePlayer({ completed = { 50 } }), pr)
        assert(text(ns.Output.PlanRows(r, ns.Plan.Build(r, pr))):find(ns.L["PLAN_BLOCKED"], 1, true))
        assert(text(rows(1, { level = 5 })):find(ns.L["CAN_ACCEPT"], 1, true))
    end)

    it("ventana: cada paso lleva su número, texto sin número ni icono y estado (hecho / siguiente)", function()
        local player = H.fakePlayer({ level = 1, completed = { 1 } })
        local result = ns.Requirements.Evaluate(quests[3], player, provider)
        local p = ns.Plan.Build(result, provider, player, { keep = { [1] = true, [2] = true, [3] = true } })
        local steps = {}
        for _, r in ipairs(ns.Output.PlanRows(result, p)) do
            if r.kind == "step" then steps[#steps + 1] = r end
        end
        assert.are.equal(3, #steps)
        assert.are.same({ 1, 2, 3 }, { steps[1].num, steps[2].num, steps[3].num })
        assert.are.equal("done", steps[1].stepState)
        assert.are.equal("A [1]", steps[1].plain)
        assert.are.equal("next", steps[2].stepState)
        assert.is_nil(steps[2].plain:find("2.", 1, true))
        assert(steps[2].plain:find(ns.L["PLAN_NEXT"], 1, true), steps[2].plain)
        assert.are_not.equal("next", steps[3].stepState)
    end)
end)

