local H = require("tests.helpers")

describe("Provider (compuesto)", function()
    local ns
    before_each(function()
        ns = H.load({ "Data/Provider.lua" })
    end)

    local function mk(name, prio, avail, quests)
        local p = H.fakeProvider(quests)
        p.name, p.priority = name, prio
        function p:IsAvailable() return avail end
        return p
    end

    it("consulta por prioridad y cae al siguiente", function()
        ns.Provider.Register(mk("bajo", 1, true, { [1] = { id = 1, name = "de bajo" }, [2] = { id = 2, name = "solo bajo" } }))
        ns.Provider.Register(mk("alto", 9, true, { [1] = { id = 1, name = "de alto" } }))
        local p = ns.Provider.Initialize()
        assert.are.equal("de alto", p:GetQuest(1).name)
        assert.are.equal("solo bajo", p:GetQuest(2).name)
    end)

    it("ignora proveedores no disponibles", function()
        ns.Provider.Register(mk("off", 9, false, { [1] = { id = 1, name = "off" } }))
        ns.Provider.Register(mk("on", 1, true, { [1] = { id = 1, name = "on" } }))
        assert.are.equal("on", ns.Provider.Initialize():GetQuest(1).name)
    end)

    it("sin proveedores → nil", function()
        assert.is_nil(ns.Provider.Initialize())
    end)

    it("GetQuest guarda en caché (también los IDs desconocidos) y se limpia al reiniciar", function()
        local p = mk("a", 1, true, { [1] = { id = 1, name = "x" } })
        local calls = 0
        local orig = p.GetQuest
        function p:GetQuest(id) calls = calls + 1; return orig(self, id) end
        ns.Provider.Register(p)
        local c = ns.Provider.Initialize()
        assert.are.equal(c:GetQuest(1), c:GetQuest(1))
        c:GetQuest(99); c:GetQuest(99)
        assert.are.equal(2, calls)
        c = ns.Provider.Initialize()
        c:GetQuest(1)
        assert.are.equal(3, calls)
    end)

    it("ForEachQuest no repite IDs", function()
        ns.Provider.Register(mk("a", 2, true, { [1] = { id = 1, name = "x" } }))
        ns.Provider.Register(mk("b", 1, true, { [1] = { id = 1, name = "x" }, [2] = { id = 2, name = "y" } }))
        local count = 0
        ns.Provider.Initialize():ForEachQuest(function() count = count + 1 end)
        assert.are.equal(2, count)
    end)
end)

describe("Output.ToLines", function()
    it("genera líneas para un resultado completo", function()
        local ns = H.load({ "Locales/enUS.lua", "Logic/Requirements.lua", "UI/Output.lua" })
        local quests = {
            [1] = { id = 1, name = "A", level = 1 },
            [2] = { id = 2, name = "B", level = 6, minLevel = 5, preAll = { 1 }, repMin = { factionId = 72, value = 3000 } },
        }
        local r = ns.Requirements.Evaluate(quests[2], H.fakePlayer({ level = 4, completed = { 1 } }), H.fakeProvider(quests))
        local lines = ns.Output.ToLines(r)
        local all = table.concat(lines, "\n")
        assert(#lines >= 4, "esperaba al menos 4 líneas")
        assert(all:find("Level 5", 1, true), "falta la línea de nivel")
        assert(all:find("A [1]", 1, true), "falta la misión previa en el árbol")
        assert(all:find("cannot accept", 1, true), "falta el veredicto")
    end)

    it("no despliega ramas completadas ni repite misiones ya mostradas", function()
        local ns = H.load({ "Locales/enUS.lua", "Logic/Requirements.lua", "UI/Output.lua" })
        local quests = {
            [1] = { id = 1, name = "Root1" },
            [2] = { id = 2, name = "Done", preAll = { 1 } },       -- completada: no se expande
            [3] = { id = 3, name = "Shared", preAll = { 1 } },     -- aparece en dos ramas
            [4] = { id = 4, name = "Left", preAll = { 3 } },
            [5] = { id = 5, name = "Target", preAll = { 2, 4, 3 } },
        }
        local r = ns.Requirements.Evaluate(quests[5], H.fakePlayer({ completed = { 1, 2 } }), H.fakeProvider(quests))
        local all = table.concat(ns.Output.ToLines(r), "\n")
        local _, root1 = all:gsub("Root1 %[1%]", "")
        local _, shared = all:gsub("Shared %[3%]", "")
        -- Root1 solo aparece bajo la primera "Shared", no bajo "Done" ni bajo la repetición
        assert.are.equal(1, root1)
        assert.are.equal(2, shared)
        assert(all:find("Shared [3] " .. ns.L["CHAIN_SEEN"], 1, true), "falta la marca de repetida")
    end)

    it("misión ya aceptada: lo dice y no afirma que no puedas aceptarla", function()
        local ns = H.load({ "Locales/enUS.lua", "Logic/Requirements.lua", "UI/Output.lua" })
        local quests = { [1] = { id = 1, name = "A", races = { [2] = true } } }
        local r = ns.Requirements.Evaluate(quests[1], H.fakePlayer({ race = 1, inLog = { 1 } }), H.fakeProvider(quests))
        local all = table.concat(ns.Output.ToLines(r), "\n")
        assert(all:find(ns.L["IN_LOG"], 1, true), "falta la línea de misión en el registro")
        assert(all:find(ns.L["IN_LOG_DATA_WARNING"], 1, true), "falta el aviso de datos dudosos")
        assert.is_nil(all:find("cannot accept", 1, true))
    end)
end)
