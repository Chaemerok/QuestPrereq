local H = require("tests.helpers")

describe("QuestieDBProvider", function()
    local ns, P

    -- Datos con los nombres de campo de QuestieDB (src/types/Quest.t.lua).
    local quests = {
        [10] = { name = "Primera", questLevel = 5, requiredLevel = 3 },
        [11] = {
            name = "Segunda", questLevel = 8, requiredLevel = 6,
            requiredRaces = 1 + 4,            -- Humano (1) + Enano (3)
            requiredClasses = 1,              -- Guerrero
            preQuestGroup = { 10 },
            preQuestSingle = { 12, 13 },
            exclusiveTo = { 14 },
            requiredSkill = { 164, 150 },
            requiredMinRep = { 72, 3000 },
            requiredMaxRep = { 76, 9000 },
            breadcrumbForQuestId = 15,
        },
        [20] = { name = "Skyborne", requiredRaces = 4294967296 + 8589934592 }, -- 95 + 96
        [21] = { name = "" },
    }

    local function load(lib)
        _G.LibQuestieDB = lib
        ns = H.load({ "Data/Provider.lua", "Data/QuestieDBProvider.lua" })
        P = ns.QuestieDBProvider
    end

    after_each(function()
        _G.LibQuestieDB = nil
    end)

    it("no está disponible sin LibQuestieDB", function()
        load(nil)
        assert.is_false(P:IsAvailable())
        assert.is_nil(ns.Provider.Initialize())
    end)

    it("no está disponible si el contrato es antiguo, y avisa una sola vez", function()
        load(H.fakeQuestieDB(quests, { contract = 2 }))
        assert.is_false(P:IsAvailable())
        assert.is_false(P:IsAvailable())
        assert.are.equal(1, #ns.printed)
    end)

    it("se registra y queda activo con QuestieDB", function()
        load(H.fakeQuestieDB(quests))
        local active = ns.Provider.Initialize()
        assert.are.equal("QuestieDB", active.providers[1].name)
    end)

    describe("GetQuest", function()
        before_each(function()
            load(H.fakeQuestieDB(quests))
            ns.Provider.Initialize()
        end)

        it("normaliza todos los campos", function()
            local q = P:GetQuest(11)
            assert.are.equal(11, q.id)
            assert.are.equal("Segunda", q.name)
            assert.are.equal(8, q.level)
            assert.are.equal(6, q.minLevel)
            assert.are.same({ [1] = true, [3] = true }, q.races)
            assert.are.equal(1, q.classes)
            assert.are.same({ 10 }, q.preAll)
            assert.are.same({ 12, 13 }, q.preAny)
            assert.are.same({ 14 }, q.exclusiveTo)
            assert.are.same({ id = 164, value = 150 }, q.skill)
            assert.are.same({ factionId = 72, value = 3000 }, q.repMin)
            assert.are.same({ factionId = 76, value = 9000 }, q.repMax)
            assert.are.equal(15, q.breadcrumbOf)
            assert.are.equal("QuestieDB", q.source)
        end)

        it("los 0 de QuestieDB se convierten en nil (sin restricción)", function()
            local q = P:GetQuest(10)
            assert.is_nil(q.races)
            assert.is_nil(q.classes)
            assert.is_nil(q.breadcrumbOf)
            assert.is_nil(q.preAll)
            assert.is_nil(q.skill)
        end)

        it("máscaras de raza de más de 32 bits (Skyborne 95/96)", function()
            assert.are.same({ [95] = true, [96] = true }, P:GetQuest(20).races)
        end)

        it("ID desconocido o sin nombre → nil", function()
            assert.is_nil(P:GetQuest(99999))
            assert.is_nil(P:GetQuest(21))
        end)

        it("un error dentro de QuestieDB no rompe el addon", function()
            _G.LibQuestieDB.Quest.GetAll = function() error("boom") end
            assert.is_nil(P:GetQuest(10))
        end)
    end)

    it("ForEachQuest recorre todos los IDs con nombre y nivel", function()
        load(H.fakeQuestieDB(quests))
        ns.Provider.Initialize()
        local seen = {}
        P:ForEachQuest(function(id, name, level) seen[id] = { name, level } end)
        assert.are.same({ "Primera", 5 }, seen[10])
        assert.are.same({ "Skyborne" }, seen[20]) -- nivel 0 → nil
        assert.is_nil(seen[21])                   -- nombre vacío se omite
    end)
end)
