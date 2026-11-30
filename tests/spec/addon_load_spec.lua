local WoW = require("tests.mocks.wow")

describe("Carga completa del addon (mock)", function()
    local ns

    before_each(function()
        WoW.install({ level = 10, completed = { 900001, 900002 } })
        ns = WoW.loadAddon()
    end)

    it("inicializa SavedVariables y registra el slash command", function()
        assert(ns.db, "ns.db no inicializado")
        assert.are.equal(ns.db, _G.QuestPrereqDB)
        assert(_G.SlashCmdList.QUESTPREREQ, "slash command no registrado")
    end)

    it("usa el proveedor estático cuando no hay QuestieDB", function()
        local p = ns.Provider.GetActive()
        assert(p, "sin proveedor")
        assert.are.equal("Static", p.providers[1].name)
    end)

    it("con QuestieDB cargado, QuestieDB va primero y Static queda de respaldo", function()
        local H = require("tests.helpers")
        WoW.install({ level = 10 })
        _G.LibQuestieDB = H.fakeQuestieDB({ [500] = { name = "Misión de QuestieDB", requiredLevel = 5 } })
        ns = WoW.loadAddon()
        local p = ns.Provider.GetActive()
        _G.LibQuestieDB = nil
        assert.are.equal("QuestieDB", p.providers[1].name)
        assert.are.equal("Static", p.providers[2].name)
        assert.are.equal("Misión de QuestieDB", p:GetQuest(500).name)
    end)

    it("/qp <nombre> imprime requisitos en el chat", function()
        WoW.chat = {}
        _G.SlashCmdList.QUESTPREREQ("camino del guerrero")
        local out = table.concat(WoW.chat, "\n")
        assert(out:find("Camino del guerrero", 1, true), "no aparece la misión:\n" .. out)
        assert(out:find("Puedes aceptar", 1, true), "veredicto esperado 'Puedes aceptar':\n" .. out)
    end)

    it("/qp id <n> y búsquedas sin resultado", function()
        WoW.chat = {}
        _G.SlashCmdList.QUESTPREREQ("id 900004")
        assert(table.concat(WoW.chat, "\n"):find("NO haber completado", 1, true))
        WoW.chat = {}
        _G.SlashCmdList.QUESTPREREQ("zzzz no existe")
        assert(table.concat(WoW.chat, "\n"):find("No se ha encontrado", 1, true))
    end)

    it("bloquea en combate", function()
        WoW.install({ inCombat = true })
        ns = WoW.loadAddon()
        WoW.chat = {}
        _G.SlashCmdList.QUESTPREREQ("ejemplo")
        assert(table.concat(WoW.chat, "\n"):find("combate", 1, true))
    end)
end)
