local H = require("tests.helpers")

describe("Overrides", function()
    local ns, O

    before_each(function()
        ns = H.load({ "Data/Overrides.lua" })
        O = ns.Overrides
        O.fixes = {
            [1] = { addRaces = { 3 } },
            [2] = { names = { esES = "Nombre bueno" } },
        }
    end)

    it("addRaces añade la raza sin tocar el original", function()
        local original = { id = 1, name = "X", races = { [2] = true } }
        local fixed = O.Apply(original, "esES")
        assert.is_true(fixed.races[3])
        assert.is_true(fixed.races[2])
        assert.is_nil(original.races[3])
        assert.are_not.equal(original, fixed)
    end)

    it("addRaces no restringe una misión sin requisito de raza", function()
        local fixed = O.Apply({ id = 1, name = "X" }, "esES")
        assert.is_nil(fixed.races)
    end)

    it("names solo cambia el nombre en ese idioma", function()
        assert.are.equal("Nombre bueno", O.Apply({ id = 2, name = "ombre malo" }, "esES").name)
        assert.are.equal("Bad", O.Apply({ id = 2, name = "Bad" }, "enUS").name)
        assert.are.equal("Nombre bueno", O.Name(2, "ombre malo", "esES"))
    end)

    it("sin corrección devuelve la misma tabla", function()
        local q = { id = 99, name = "X" }
        assert.are.equal(q, O.Apply(q, "esES"))
        assert.is_nil(O.Apply(nil, "esES"))
    end)

    it("datos reales: 8413 (Vudú) admite enanos y 8411 tiene la D en esES", function()
        local real = H.load({ "Data/Overrides.lua" }).Overrides
        local vudu = real.Apply({ id = 8413, name = "Vudú", races = { [2] = true, [8] = true } }, "esES")
        assert.is_true(vudu.races[3])
        assert.are.equal("Dominar los elementos", real.Name(8411, "ominar los elementos", "esES"))
    end)

    it("zonas de QuestieDB sin nombre de área: continente y mundo con su UiMapID", function()
        local real = H.load({ "Data/Overrides.lua" }).Overrides
        assert.are.equal(1415, real.MapForArea(10074))   -- EASTERN_KINGDOMS → Reinos del Este
        assert.are.equal(947, real.MapForArea(10089))    -- AZEROTH → Azeroth
        assert.is_nil(real.MapForArea(12))
        assert.is_nil(real.MapForArea(nil))
    end)
end)

describe("Provider compuesto con Overrides", function()
    it("GetQuest, GetQuestName y ForEachQuest devuelven los datos corregidos", function()
        local ns = H.load({ "Data/Overrides.lua", "Data/Provider.lua" })
        ns.locale = "esES"
        ns.Overrides.fixes = { [5] = { addRaces = { 3 }, names = { esES = "Bien" } } }
        local p = H.fakeProvider({ [5] = { id = 5, name = "Mal", races = { [2] = true } } })
        p.name, p.priority = "fake", 1
        function p:IsAvailable() return true end
        ns.Provider.Register(p)
        local c = ns.Provider.Initialize()

        assert.is_true(c:GetQuest(5).races[3])
        assert.are.equal("Bien", c:GetQuestName(5))
        local seen
        c:ForEachQuest(function(_, name) seen = name end)
        assert.are.equal("Bien", seen)
    end)
end)
