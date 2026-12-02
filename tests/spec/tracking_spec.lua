local H = require("tests.helpers")

-- Logic/Tracking.lua: seguimiento de varias misiones (estado, avisos y lo que pinta el panel).
describe("Tracking", function()
    local ns
    local quests = {
        [1] = { id = 1, name = "A", minLevel = 1, starters = { npcs = { 100 } } },
        [2] = { id = 2, name = "B", minLevel = 1, preAll = { 1 } },
        [3] = { id = 3, name = "Target", minLevel = 1, preAll = { 2 } },
        [4] = { id = 4, name = "Alta", minLevel = 30 },
        [5] = { id = 5, name = "Excluida", minLevel = 1, exclusiveTo = { 6 } },
        [6] = { id = 6, name = "Otra", minLevel = 1 },
    }
    local provider = H.fakeProvider(quests)
    function provider:GetNpc(id)
        if id == 100 then return { name = "Dador", zoneId = 12, spawns = { [12] = { { 40, 50 } } } } end
        if id == 200 then return { name = "Receptor", zoneId = 12, spawns = { [12] = { { 10, 20 } } } } end
    end
    function provider:GetQuestDetails(id)
        if id == 1 then return { enders = { npcs = { 200 } } } end
    end

    setup(function()
        ns = H.load({ "Logic/Requirements.lua", "Logic/Starters.lua", "Logic/Plan.lua", "Logic/Tracking.lua" })
    end)

    local function evaluate(id, opts, keep)
        local player = H.fakePlayer(opts)
        local result = ns.Requirements.Evaluate(quests[id], player, provider)
        return result, ns.Plan.Build(result, provider, player, keep and { keep = keep } or nil), player
    end

    describe("estado", function()
        it("migra el formato antiguo de una sola misión", function()
            local s = ns.Tracking.Normalize({ questId = 3, keep = { [1] = true }, ready = false })
            assert.are.equal(1, #s.list)
            assert.are.equal(3, s.list[1].questId)
            assert.is_true(s.list[1].keep[1])
            assert.are.same({ list = {} }, ns.Tracking.Normalize(nil))
        end)

        it("añade varias, sin repetir y con máximo; quita por ID", function()
            local s = ns.Tracking.Normalize(nil)
            assert(ns.Tracking.Add(s, 3))
            assert(ns.Tracking.Add(s, 4))
            local e, why = ns.Tracking.Add(s, 3)
            assert.is_nil(e)
            assert.are.equal("dup", why)
            for id = 10, 12 do ns.Tracking.Add(s, id) end
            why = select(2, ns.Tracking.Add(s, 20))
            assert.are.equal("max", why)
            assert.are.equal(ns.Tracking.MAX, #s.list)
            assert.are.equal(3, ns.Tracking.Remove(s, 3).questId)
            assert.is_nil(ns.Tracking.Find(s, 3))
            assert.are.equal(4, s.list[1].questId, "conserva el orden")
        end)
    end)

    describe("Update", function()
        it("avisa del paso entregado, de cuándo se puede aceptar y del final", function()
            local _, plan0 = evaluate(3, {})
            local entry = { questId = 3, keep = ns.Plan.StepIds(plan0), ready = false }

            local result, plan = evaluate(3, { completed = { 1 } }, entry.keep)
            local ev = ns.Tracking.Update(entry, result, plan, { [1] = true })
            assert.are.equal(1, #ev)
            assert.are.equal("step", ev[1].kind)
            assert.are.equal(1, ev[1].step.id)
            assert.are.equal(1, ev[1].done)
            assert.are.equal(3, ev[1].total)

            result, plan = evaluate(3, { completed = { 1, 2 } }, entry.keep)
            ev = ns.Tracking.Update(entry, result, plan, { [2] = true })
            assert.are.equal("ready", ev[#ev].kind)
            assert.is_true(entry.ready)
            -- ya avisado: no se repite
            ev = ns.Tracking.Update(entry, result, plan, {})
            assert.are.equal(0, #ev)

            result, plan = evaluate(3, { completed = { 1, 2, 3 } }, entry.keep)
            ev = ns.Tracking.Update(entry, result, plan, { [3] = true })
            assert.are.same({ { kind = "done" } }, ev)
        end)

        it("excluyente completada → blocked", function()
            local result, plan = evaluate(5, { completed = { 6 } })
            local ev = ns.Tracking.Update({ questId = 5, keep = {} }, result, plan, {})
            assert.are.same({ { kind = "blocked" } }, ev)
        end)
    end)

    describe("View", function()
        it("siguiente paso con quién lo da y progreso", function()
            local result, plan, player = evaluate(3, { zones = { [12] = "Elwynn" } })
            local v = ns.Tracking.View({ questId = 3 }, result, plan, provider, player)
            assert.are.equal("Target", v.name)
            assert.are.equal(0, v.done)
            assert.are.equal(3, v.total)
            assert.are.equal(1, v.next.id)
            assert.are.equal("Dador", v.next.starter.name)
            assert.is_nil(v.next.objectives)
            assert.is_nil(v.ready)
        end)

        it("paso en el registro: objetivos y, si están hechos, a quién se entrega", function()
            local player = H.fakePlayer({ inLog = { 1 } })
            local progress = { { text = "3/8 lobos", finished = false } }
            player.GetQuestProgress = function(id) if id == 1 then return progress end end
            local result = ns.Requirements.Evaluate(quests[3], player, provider)
            local plan = ns.Plan.Build(result, provider, player)
            local v = ns.Tracking.View({ questId = 3 }, result, plan, provider, player)
            assert.are.equal("3/8 lobos", v.next.objectives[1].text)
            assert.is_nil(v.next.complete)

            progress = { { text = "8/8 lobos", finished = true } }
            v = ns.Tracking.View({ questId = 3 }, result, plan, provider, player)
            assert.is_true(v.next.complete)
            assert.are.equal("Receptor", v.next.ender.name)
        end)

        it("bloqueos que fallan (nivel) y objetivo lista para aceptar", function()
            local result, plan = evaluate(4, { level = 26 })
            local v = ns.Tracking.View({ questId = 4 }, result, plan, provider, nil)
            assert.are.equal(1, #v.blockers)
            assert.are.equal(4, v.blockers[1].missing)

            result, plan = evaluate(4, { level = 30 })
            v = ns.Tracking.View({ questId = 4 }, result, plan, provider, nil)
            assert.is_true(v.ready)
            assert.is_nil(v.blockers)
            assert.is_true(v.next.target)
        end)
    end)
end)
