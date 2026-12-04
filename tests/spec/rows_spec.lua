local H = require("tests.helpers")

-- Output.ToRows: modelo de filas (puro) que comparten el chat, la ventana y el tooltip.
describe("Output.ToRows", function()
    local ns, quests, provider

    before_each(function()
        ns = H.load({ "Locales/enUS.lua", "Logic/Requirements.lua", "UI/Output.lua" })
        quests = {
            [1] = { id = 1, name = "Root1" },
            [2] = { id = 2, name = "Done", preAll = { 1 } },
            [3] = { id = 3, name = "Shared", preAll = { 1 } },
            [4] = { id = 4, name = "Left", preAll = { 3 } },
            [5] = { id = 5, name = "Target", minLevel = 10, preAll = { 2, 4, 3 } },
        }
        provider = H.fakeProvider(quests)
    end)

    local function evaluate(opts)
        return ns.Requirements.Evaluate(quests[5], H.fakePlayer(opts), provider)
    end

    local function questRows(rows, id)
        local out = {}
        for _, r in ipairs(rows) do
            if r.questId == id and r.kind == "quest" then out[#out + 1] = r end
        end
        return out
    end

    it("las filas de misión llevan questId, profundidad y clave única", function()
        local rows = ns.Output.ToRows(evaluate({ level = 10, completed = { 1, 2 } }))
        local left = questRows(rows, 4)[1]
        assert(left, "falta la fila de Left")
        assert.are.equal(1, left.depth)
        assert.are.equal("5/4", left.key)
        local keys = {}
        for _, r in ipairs(rows) do
            if r.key then
                assert.is_nil(keys[r.key], "clave repetida " .. r.key)
                keys[r.key] = true
            end
        end
    end)

    it("plegado por defecto: completadas y repetidas plegadas, pendientes desplegadas", function()
        local rows = ns.Output.ToRows(evaluate({ completed = { 1, 2 } }))
        local done = questRows(rows, 2)[1]
        assert.is_true(done.collapsible)
        assert.is_false(done.expanded)
        local shared = questRows(rows, 3)
        assert.are.equal(2, #shared)
        assert.is_true(shared[1].expanded)      -- primera aparición (bajo Left)
        assert.is_false(shared[2].expanded)     -- repetida
        assert.is_true(shared[2].seen)
        assert.is_false(questRows(rows, 1)[1] == nil)
    end)

    it("el mapa expanded cambia el plegado por defecto", function()
        local result = evaluate({ completed = { 1, 2 } })
        local rows = ns.Output.ToRows(result, { ["5/2"] = true, ["5/4"] = false })
        assert.is_true(questRows(rows, 2)[1].expanded)
        assert.is_false(questRows(rows, 4)[1].expanded)
        -- Root1 aparece bajo Done (desplegada a mano); Shared ya no sale bajo Left
        assert.are.equal(1, #questRows(rows, 3))
        assert.is_true(questRows(rows, 3)[1].expanded)
    end)

    it("una hoja no es plegable", function()
        local rows = ns.Output.ToRows(evaluate({}))
        local root1 = questRows(rows, 1)[1]
        assert.is_false(root1.collapsible)
    end)

    it("incluye cabecera y veredicto", function()
        local rows = ns.Output.ToRows(evaluate({ level = 5 }))
        assert.are.equal("header", rows[1].kind)
        assert.are.equal("verdict", rows[#rows].kind)
        assert.is_false(rows[#rows].state)
    end)
end)

describe("Output.ToTooltipLines", function()
    it("resume veredicto y solo los requisitos que fallan o son dudosos", function()
        local ns = H.load({ "Locales/enUS.lua", "Logic/Requirements.lua", "UI/Output.lua" })
        local quests = {
            [1] = { id = 1, name = "A" },
            [2] = { id = 2, name = "B", minLevel = 5, preAll = { 1 }, races = { [1] = true } },
        }
        local r = ns.Requirements.Evaluate(quests[2], H.fakePlayer({ level = 4, race = 1 }), H.fakeProvider(quests))
        local lines = ns.Output.ToTooltipLines(r)
        local all = {}
        for _, l in ipairs(lines) do all[#all + 1] = l.text end
        all = table.concat(all, "\n")
        assert(all:find("cannot accept", 1, true), all)
        assert(all:find("Level 5", 1, true), all)
        assert(all:find("A [1]", 1, true), all)
        assert.is_nil(all:find("Race allowed", 1, true)) -- cumplido: no se muestra
    end)

    it("misión completada: una sola línea", function()
        local ns = H.load({ "Locales/enUS.lua", "Logic/Requirements.lua", "UI/Output.lua" })
        local quests = { [1] = { id = 1, name = "A", minLevel = 60 } }
        local r = ns.Requirements.Evaluate(quests[1], H.fakePlayer({ level = 1, completed = { 1 } }), H.fakeProvider(quests))
        local lines = ns.Output.ToTooltipLines(r)
        assert.are.equal(1, #lines)
    end)
end)

describe("Output.WowheadURL", function()
    it("URL de Forever verificada (wowhead.com/forever/quest=ID)", function()
        local ns = H.load({ "Locales/enUS.lua", "UI/Output.lua" })
        assert.are.equal("https://www.wowhead.com/forever/quest=3528", ns.Output.WowheadURL(3528))
    end)
end)

describe("Output.UseAtlasIcons", function()
    it("usa el primer atlas que exista para cada estado y deja el texto si no hay ninguno", function()
        local ns = H.load({ "Locales/enUS.lua", "UI/Output.lua" })
        local exists = { ["common-icon-checkmark"] = true, ["UI-LFG-DeclineMark"] = true }
        local chosen = ns.Output.UseAtlasIcons(function(atlas) return exists[atlas] == true end)
        assert.are.equal("|A:common-icon-checkmark:14:14|a", ns.Output.Icon(true))
        assert.are.equal("|A:UI-LFG-DeclineMark:14:14|a", ns.Output.Icon(false))
        assert(ns.Output.Icon(nil):find("[?]", 1, true), "sin atlas: texto")
        assert.are.equal("common-icon-checkmark", chosen[true])
        assert.is_nil(chosen.unknown)
    end)
end)

describe("Output.StatusIcon (4 estados)", function()
    it("texto por defecto distinto para cada estado y atlas si existen", function()
        local ns = H.load({ "Locales/enUS.lua", "UI/Output.lua" })
        local seen = {}
        for _, st in ipairs({ "done", "available", "active", "blocked", "unknown" }) do
            local icon = ns.Output.StatusIcon(st)
            assert.is_nil(seen[icon], "icono repetido para " .. st)
            seen[icon] = true
        end
        assert(ns.Output.StatusIcon("available"):find("!", 1, true))
        assert(ns.Output.StatusIcon("active"):find("?", 1, true))
        ns.Output.UseAtlasIcons(function(atlas) return atlas == "QuestNormal" end)
        assert.are.equal("|A:QuestNormal:14:14|a", ns.Output.StatusIcon("available"))
        assert(ns.Output.StatusIcon("active"):find("?", 1, true), "sin atlas: texto")
    end)

end)

describe("Output.ReqProgress / WithProgress", function()
    it("ReqProgress cuenta los requisitos cumplidos y WithProgress mete la fila detrás de la cabecera", function()
        local ns = H.load({ "Locales/enUS.lua", "UI/Output.lua" })
        local result = { checks = { { kind = "level", ok = true }, { kind = "race", ok = false },
                                    { kind = "skill", ok = nil }, { kind = "preAll", ok = true } } }
        local met, total = ns.Output.ReqProgress(result)
        assert.are.equal(2, met)
        assert.are.equal(4, total)
        local rows = { { kind = "header", text = "X" }, { kind = "check", text = "Y" } }
        local withP = ns.Output.WithProgress(rows, met, total, ns.L["REQS_PROGRESS"])
        assert.are.equal(3, #withP)
        assert.are.equal("header", withP[1].kind)
        assert.are.equal("progress", withP[2].kind)
        assert.are.equal(ns.L["REQS_PROGRESS"]:format(2, 4), withP[2].text)
        assert.are.equal(rows[2], withP[3])
        assert.are.equal(rows, ns.Output.WithProgress(rows, 0, 0, ns.L["REQS_PROGRESS"]))
    end)
end)

