local H = require("tests.helpers")

describe("QuestieDBProvider", function()
    local ns, P

    -- Datos con los nombres de campo de QuestieDB (src/types/Quest.t.lua).
    local quests = {
        [10] = { name = "Primera", questLevel = 5, requiredLevel = 3, zoneOrSort = 1584, rawName = "First" },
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
            startedBy = { { 500 }, { 600 }, { 700 } },
            reputationReward = { { 529, 250 }, { 72, 0 } },
        },
        [20] = { name = "Skyborne", requiredRaces = 4294967296 + 8589934592, zoneOrSort = -82 }, -- 95 + 96
        [21] = { name = "" },
        -- ficha (src/types/General.t.lua): objectives posicional, triggerEnd {texto, spawns}
        [30] = {
            name = "Con objetivos",
            objectivesText = { "Mata 10 buitres y trae 3 piedras.", "" },
            objectives = {
                { { 1001, nil, 0 }, { 0, "id 0 se ignora", 0 } },  -- [1] criaturas
                { { 2001, "Abre el cofre", 0 } },                 -- [2] objetos
                { { 3001, nil, 0 } },                             -- [3] ítems
                { 529, 3000 },                                    -- [4] reputación
                { { { 1002, 1003 }, 1004, "Explora", 0 } },        -- [5] créditos
                { { 555, "Usa el bastón", 3002 } },               -- [6] hechizos
            },
            triggerEnd = { "Llega a la cima", { [12] = { { 45, 60 } } } },
            finishedBy = { { 500 }, {} },
        },
        [31] = { name = "Sin objetivos", objectives = {} },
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

        it("reputationReward → repRewards (sin las de valor 0)", function()
            assert.are.same({ { factionId = 529, value = 250 } }, P:GetQuest(11).repRewards)
            assert.is_nil(P:GetQuest(10).repRewards)
        end)

        it("zona (zoneOrSort positivo) en el quest normalizado", function()
            assert.are.equal(1584, P:GetQuest(10).zone)
            assert.is_nil(P:GetQuest(20).zone)
        end)

        it("GetZoneAliases: símbolos de Enum.zoneIDs en texto (inglés)", function()
            assert.are.same({ "blackrock depths" }, P:GetZoneAliases(1584))
            assert.are.same({ "blackrock depths shadowforge city" }, P:GetZoneAliases(1585))
            assert.is_nil(P:GetZoneAliases(999))
        end)

        it("startedBy posicional → starters {npcs, objects, items}", function()
            assert.are.same({ npcs = { 500 }, objects = { 600 }, items = { 700 } }, P:GetQuest(11).starters)
        end)

        it("startedBy vacío ({} o listas vacías) → sin starters", function()
            _G.LibQuestieDB.Quest.GetAll = (function(orig)
                return function(id, keys)
                    local r = orig(id, keys)
                    if r then r[13] = { {}, {} } end
                    return r
                end
            end)(_G.LibQuestieDB.Quest.GetAll)
            assert.is_nil(P:GetQuest(11).starters)
        end)

        it("los 0 de QuestieDB se convierten en nil (sin restricción)", function()
            local q = P:GetQuest(10)
            assert.is_nil(q.races)
            assert.is_nil(q.classes)
            assert.is_nil(q.breadcrumbOf)
            assert.is_nil(q.preAll)
            assert.is_nil(q.skill)
            assert.is_nil(q.starters)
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
        P:ForEachQuest(function(id, name, level, info) seen[id] = { name, level, info } end)
        assert.are.same({ "Primera", 5, { zoneId = 1584, altName = "First" } }, seen[10])
        -- nivel 0 → nil; zoneOrSort negativo (categoría) no es zona; alias igual al nombre no se pasa
        assert.are.same({ "Skyborne", nil, { races = { [95] = true, [96] = true } } }, seen[20])
        assert.are.same({ "Segunda", 8, { classes = 1, races = { [1] = true, [3] = true }, starterNpcs = { 500 } } },
            seen[11])
        assert.is_nil(seen[21])                   -- nombre vacío se omite
        -- quién la recoge (finishedBy[1]); sin PNJ que la recoja ({}), nada
        assert.are.same({ 500 }, seen[30][3].enderNpcs)
        assert.is_nil(seen[10][3].starterNpcs)
        -- objetos de la misión: objetivos [3] y objetos que se usan [6] (de la ficha, quest 30), sin repetir
        assert.are.same({ 3001, 3002 }, seen[30][3].itemIds)
        assert.is_nil(seen[10][3].itemIds)
    end)

    it("ForEachQuest: objeto que da la misión al empezar y objetos que hacen falta para empezarla", function()
        load(H.fakeQuestieDB({ [40] = { name = "Una peste", sourceItemId = 4001, requiredSourceItems = { 4002, 4001 },
                                        objectives = { nil, nil, { { 4003, nil, 0 } } } } }))
        ns.Provider.Initialize()
        local info
        P:ForEachQuest(function(id, _, _, i) if id == 40 then info = i end end)
        assert.are.same({ 4003, 4001, 4002 }, info.itemIds)
    end)

    it("GetNpcName: solo el nombre del PNJ (para buscar por PNJ)", function()
        load(H.fakeQuestieDB(quests, { npcs = { [500] = { name = "Mariscal McBride" }, [501] = { name = "" } } }))
        ns.Provider.Initialize()
        assert.are.equal("Mariscal McBride", P:GetNpcName(500))
        assert.is_nil(P:GetNpcName(501))
        assert.is_nil(P:GetNpcName(999))
    end)

    describe("GetQuestDetails", function()
        before_each(function()
            load(H.fakeQuestieDB(quests))
            ns.Provider.Initialize()
        end)

        it("normaliza textos y objetivos posicionales", function()
            local d = P:GetQuestDetails(30)
            assert.are.same({ "Mata 10 buitres y trae 3 piedras." }, d.objectivesText)
            assert.are.same({
                { kind = "npc", id = 1001 },
                { kind = "object", id = 2001, text = "Abre el cofre" },
                { kind = "item", id = 3001 },
                { kind = "rep", factionId = 529, value = 3000 },
                { kind = "npc", id = 1004, text = "Explora" },
                { kind = "spell", id = 555, text = "Usa el bastón", itemId = 3002 },
                { kind = "event", text = "Llega a la cima" },
            }, d.objectives)
        end)

        it("finishedBy → enders (quién recoge la misión)", function()
            assert.are.same({ npcs = { 500 } }, P:GetQuestDetails(30).enders)
            assert.is_nil(P:GetQuestDetails(31).enders)
        end)

        it("sin objetivos ({}) → nil; ID desconocido → nil", function()
            local d = P:GetQuestDetails(31)
            assert.is_nil(d.objectives)
            assert.is_nil(d.objectivesText)
            assert.is_nil(P:GetQuestDetails(999))
        end)

        it("el compuesto la reenvía", function()
            assert.are.equal(1001, ns.Provider.GetActive():GetQuestDetails(30).objectives[1].id)
        end)
    end)

    describe("índice de objetos de recompensa", function()
        before_each(function()
            load(H.fakeQuestieDB(quests, { items = {
                [701] = { name = "Espada", questRewards = { 30, 31 } },
                [702] = { name = "Escudo", questRewards = { 30 } },
                [703] = { name = "Nada" },
                [704] = { name = "Poción", questRewards = { 31 } },
            } }))
            P._ResetRewardIndex()
            ns.Provider.Initialize()
        end)

        it("se construye por tramos y luego responde misión → objetos", function()
            assert.is_false(P:GetQuestRewardItems(30).ready)
            assert.is_false(P:RewardIndexStep(2))   -- 701, 702
            assert.is_false(P:GetQuestRewardItems(30).ready)
            assert.is_true(P:RewardIndexStep(2))    -- 703, 704
            assert.are.same({ ready = true, items = { 701, 702 } }, P:GetQuestRewardItems(30))
            assert.are.same({ 701, 704 }, P:GetQuestRewardItems(31).items)
            assert.is_nil(P:GetQuestRewardItems(10).items)
            assert.is_true(P:RewardIndexStep(2))    -- ya completo
        end)

        it("el compuesto lo reenvía", function()
            local c = ns.Provider.GetActive()
            while not c:RewardIndexStep(1) do end
            assert.are.same({ 701, 702 }, c:GetQuestRewardItems(30).items)
        end)
    end)

    describe("índice de objetos para buscar (recompensas, objetos que pide y que la empiezan)", function()
        before_each(function()
            load(H.fakeQuestieDB(quests, { items = {
                [701] = { name = "Espada", questRewards = { 30 } },
                [702] = { name = "Molleja de buitre", relatedQuests = { 10, 11 } },
                [703] = { name = "Nada" },
                [704] = { name = "Carta arrugada", startQuest = 31 },
                [705] = { name = "", relatedQuests = { 10 } },
            } }))
            P._ResetRewardIndex()
            ns.Provider.Initialize()
        end)

        it("no está hasta terminar; solo los objetos que tienen que ver con misiones", function()
            assert.is_nil(P:GetItemSearchList())
            while not P:RewardIndexStep(2) do end
            local byId = {}
            for _, e in ipairs(P:GetItemSearchList()) do byId[e.id] = e end
            assert.are.same({ 30 }, byId[701].rewards)
            assert.are.same({ 10, 11 }, byId[702].related)
            assert.are.equal("Molleja de buitre", byId[702].name)
            assert.are.equal(31, byId[704].starts)
            assert.is_nil(byId[703])
            assert.is_nil(byId[705])   -- sin nombre
            -- el mismo recorrido llena el índice de recompensas
            assert.are.same({ 701 }, P:GetQuestRewardItems(30).items)
        end)

        it("el compuesto lo reenvía", function()
            local c = ns.Provider.GetActive()
            while not c:RewardIndexStep(3) do end
            assert.are.equal(3, #c:GetItemSearchList())
        end)
    end)

    describe("NPC, objetos e ítems", function()
        before_each(function()
            load(H.fakeQuestieDB(quests, {
                npcs = {
                    [500] = { name = "Yeh'kinya", subName = "Sabio", zoneID = 440,
                              spawns = { [440] = { { 66.5, 22.1 } } } },
                    [501] = { name = "Sin datos", zoneID = 0, spawns = {} },
                },
                objects = { [600] = { name = "Huevo", zoneID = 0, spawns = { [1] = { { 10, 20 } } } } },
                items = { [700] = { name = "Carta arrugada" },
                          [701] = { name = "Colmillo", npcDrops = { 500 }, objectDrops = { 600 } } },
            }))
            ns.Provider.Initialize()
        end)

        it("GetNpc normaliza nombre, subnombre, zona y apariciones", function()
            assert.are.same({ id = 500, name = "Yeh'kinya", subName = "Sabio", zoneId = 440,
                              spawns = { [440] = { { 66.5, 22.1 } } } }, P:GetNpc(500))
        end)

        it("zona 0 y apariciones vacías → nil; ID desconocido → nil", function()
            local n = P:GetNpc(501)
            assert.is_nil(n.zoneId)
            assert.is_nil(n.spawns)
            assert.is_nil(P:GetNpc(999))
        end)

        it("GetItemSources: quién suelta un objeto", function()
            assert.are.same({ npcs = { 500 }, objects = { 600 } }, P:GetItemSources(701))
            assert.is_nil(P:GetItemSources(700))
            assert.is_nil(P:GetItemSources(999))
        end)

        it("GetObject y GetItemName", function()
            assert.are.equal("Huevo", P:GetObject(600).name)
            assert.are.equal("Carta arrugada", P:GetItemName(700))
            assert.is_nil(P:GetItemName(999))
        end)
    end)
end)
