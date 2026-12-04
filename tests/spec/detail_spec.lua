local H = require("tests.helpers")

-- UI/Output.lua: ficha de una misión (objetivos y recompensas), pura.
describe("Output.DetailRows", function()
    local ns
    setup(function()
        ns = H.load({ "Locales/enUS.lua", "Locales/esES.lua", "UI/Output.lua" })
    end)

    local ctx = {
        npcName = function(id) return ({ [1001] = "Buitre" })[id] end,
        objectName = function(id) return ({ [2001] = "Cofre" })[id] end,
        itemName = function(id) return ({ [3001] = "Piedra", [3002] = "Bastón", [4001] = "Espada" })[id] end,
        factionName = function(id) return ({ [529] = "Alba Argenta" })[id] end,
    }

    local function find(rows, pattern)
        for _, r in ipairs(rows) do
            if r.text and r.text:find(pattern, 1, true) then return r end
        end
    end

    local details = {
        objectivesText = { "Mata 10 buitres y trae 3 piedras." },
        objectives = {
            { kind = "npc", id = 1001 },
            { kind = "item", id = 3001 },
            { kind = "object", id = 2001, text = "Ábrelo" },
            { kind = "rep", factionId = 529, value = 3000 },
            { kind = "spell", id = 5, itemId = 3002 },
            { kind = "event", text = "Llega a la cima" },
            { kind = "npc", id = 9999 },
        },
    }

    it("cada objetivo tiene su enlace de Wowhead; los objetos, además, tooltip", function()
        local rows = ns.Output.DetailRows({ id = 1 }, details, nil, nil, ctx)
        assert.are.equal("header", rows[1].kind)
        assert(find(rows, "Mata 10 buitres"), "falta el texto de objetivos")
        assert.are.same({ kind = "npc", id = 1001 }, find(rows, "Buitre").link)
        local stone = find(rows, "Piedra")
        assert.are.same({ kind = "item", id = 3001 }, stone.link)
        assert.are.equal(3001, stone.itemId)
        assert.are.same({ kind = "object", id = 2001 }, find(rows, "Cofre - Ábrelo").link)
        assert.are.same({ kind = "faction", id = 529 }, find(rows, "Alba Argenta (3000)").link)
        assert.are.equal(3002, find(rows, "Bastón").itemId)
        assert.is_nil(find(rows, "Llega a la cima").link)
        assert(find(rows, "#9999"), "un NPC sin nombre se muestra por ID")
    end)

    it("con la misión en el registro: progreso, dinero, XP, objetos y opciones", function()
        local rewards = {
            inLog = true, xp = 1450, money = 12345,
            items = { { id = 4001, name = "Espada", texture = 123, count = 1 } },
            choices = { { id = 4002, name = "Escudo", count = 1 }, { id = 4003, name = "Poción", count = 5 } },
        }
        local progress = { { text = "Buitre muerto: 3/10", finished = false }, { text = "Piedra: 3/3", finished = true } }
        local rows = ns.Output.DetailRows({ id = 1, repRewards = { { factionId = 529, value = 250 } } },
            details, rewards, progress, ctx)
        assert(find(rows, "Buitre muerto: 3/10"))
        assert(find(rows, "1450"))
        assert(find(rows, "1" .. ns.L["MONEY_GOLD"]), "dinero en texto si el juego no da el de iconos")
        local sword = find(rows, "Espada")
        assert.are.equal(4001, sword.itemId)
        assert.are.equal(123, sword.texture)
        assert(find(rows, "Poción x5"))
        assert(find(rows, "+250 Alba Argenta"))
        assert.is_nil(find(rows, ns.L["DETAIL_REWARDS_LOG_ONLY"]))
        -- la cabecera de recompensas va marcada y es la última sección (la ventana pinta ahí la banda oscura)
        local rewardsAt
        for i, r in ipairs(rows) do
            if r.kind == "header" then
                if r.section == "rewards" then rewardsAt = i else assert.is_nil(rewardsAt, "sección tras recompensas") end
            end
        end
        assert(rewardsAt, "falta la cabecera de recompensas")
        assert.are.equal(ns.L["DETAIL_REWARDS"], rows[rewardsAt].text)
    end)

    it("fuera del registro avisa de que el dinero solo sale con la misión aceptada", function()
        local rows = ns.Output.DetailRows({ id = 1 }, nil, { inLog = false, xp = 100 }, nil, ctx)
        assert(find(rows, ns.L["DETAIL_NO_OBJECTIVES"]))
        assert(find(rows, ns.L["DETAIL_REWARDS_LOG_ONLY"]))
        assert(find(rows, "100"))
    end)

    it("sin datos del juego usa el nombre de QuestieDB para los objetos", function()
        local rows = ns.Output.DetailRows({ id = 1 }, nil, { inLog = true, items = { { id = 4001 } } }, nil, ctx)
        assert(find(rows, "Espada"))
    end)

    it("objetos que el juego aún no ha mandado: 'cargando' y sin aviso de registro", function()
        local rows = ns.Output.DetailRows({ id = 1 }, nil,
            { inLog = false, items = { { pending = true }, { id = 4001, name = "Espada" } } }, nil, ctx)
        assert(find(rows, ns.L["DETAIL_ITEM_LOADING"]:format(1)))
        assert(find(rows, "Espada"))
        assert.is_nil(find(rows, ns.L["DETAIL_REWARDS_LOG_ONLY"]))
    end)

    it("objetos de QuestieDB cuando el juego no da ninguno; aviso mientras se buscan", function()
        local rows = ns.Output.DetailRows({ id = 1 }, nil, { inLog = false, dbItems = { 3001, 3002 } }, nil, ctx)
        assert(find(rows, ns.L["DETAIL_ITEMS_DB"]))
        assert.are.equal(3001, find(rows, "Piedra").itemId)
        assert.are.same({ kind = "item", id = 3002 }, find(rows, "Bastón").link)
        assert.is_nil(find(rows, ns.L["DETAIL_REWARDS_LOG_ONLY"]))
        local loading = ns.Output.DetailRows({ id = 1 }, nil, { inLog = false, dbLoading = true }, nil, ctx)
        assert(find(loading, ns.L["DETAIL_ITEMS_DB_LOADING"]))
        assert.is_nil(find(loading, ns.L["DETAIL_REWARDS_LOG_ONLY"]))
    end)

    it("dónde se consigue (con quién suelta el objeto) y dónde se entrega, con W", function()
        local where = {
            starts = {
                { kind = "npc", id = 500, name = "Saria", zoneId = 16, zoneName = "Azshara", x = 41.5, y = 22.0 },
                { kind = "item", id = 3001, name = "Piedra",
                  drops = { { kind = "npc", id = 1001, name = "Buitre", zoneName = "Azshara", zoneId = 16, x = 1, y = 2 } } },
            },
            ends = { { kind = "object", id = 2001, name = "Cofre", zoneId = 16, zoneName = "Azshara" } },
        }
        local c = setmetatable({ where = where }, { __index = ctx })
        local rows = ns.Output.DetailRows({ id = 1 }, nil, nil, nil, c)
        assert.are.equal(ns.L["DETAIL_WHERE"], rows[1].text)
        local saria = find(rows, "Saria")
        assert.are.same({ kind = "npc", id = 500 }, saria.link)
        assert(saria.text:find("Azshara", 1, true), saria.text)
        assert.is_nil(saria.text:find("41.5", 1, true))   -- sin coordenadas: para eso está el waypoint
        assert.are.equal("label", find(rows, ns.L["STARTED_BY"]).kind)
        local stone = find(rows, ns.L["STARTER_ITEM"]:format("Piedra"))
        assert.are.equal(3001, stone.itemId)
        assert.are.same({ kind = "item", id = 3001 }, stone.link)
        assert.are.same({ kind = "npc", id = 1001 }, find(rows, ns.L["DETAIL_DROPPED_BY"]:format("Buitre")).link)
        assert(find(rows, ns.L["DETAIL_ENDED_BY"]))
        assert.are.same({ kind = "object", id = 2001 }, find(rows, "Cofre").link)
    end)

    it("sin datos de dónde: lo dice; y todo objeto lleva icono", function()
        local c = setmetatable({ itemIcon = function(id) return id * 10 end }, { __index = ctx })
        local rows = ns.Output.DetailRows({ id = 1 }, details, { inLog = true, dbItems = { 4001 } }, nil, c)
        assert(find(rows, ns.L["DETAIL_NO_DATA"]))
        assert.are.equal(30010, find(rows, "Piedra").texture)
        assert.are.equal(40010, find(rows, "Espada").texture)
    end)

    it("dinero con el formateador del juego si existe", function()
        local c = { money = function(m) return "MONEY" .. m end }
        local rows = ns.Output.DetailRows({ id = 1 }, nil, { inLog = true, money = 5 }, nil, c)
        assert(find(rows, "MONEY5"))
    end)
end)

describe("Output.MoneyText y WowheadURL", function()
    local ns
    setup(function()
        ns = H.load({ "Locales/enUS.lua", "UI/Output.lua" })
    end)

    it("separa oro, plata y cobre", function()
        local t = ns.Output.MoneyText(12345)
        assert(t:find("1g", 1, true) and t:find("23s", 1, true) and t:find("45c", 1, true), t)
        assert(ns.Output.MoneyText(0):find("0c", 1, true))
        assert.is_nil(ns.Output.MoneyText(10000):find("c|r", 1, true))
    end)

    it("enlaces de Wowhead por tipo", function()
        assert.are.equal("https://www.wowhead.com/forever/quest=5", ns.Output.WowheadURL(5))
        assert.are.equal("https://www.wowhead.com/forever/npc=1001", ns.Output.WowheadURL(1001, "npc"))
        assert.are.equal("https://www.wowhead.com/forever/item=3", ns.Output.WowheadURL(3, "item"))
    end)
end)
