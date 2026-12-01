local H = require("tests.helpers")

-- Output.CardModel: contenido de una tarjeta de la lista (puro).
describe("Output.CardModel", function()
    local ns
    before_each(function()
        ns = H.load({ "Locales/enUS.lua", "UI/Output.lua" })
    end)

    local quest = { id = 7, name = "El Lich, Ras Levescarcha", level = 60, minLevel = 57,
                    repRewards = { { factionId = 529, value = 250 }, { factionId = 72, value = 100 } } }

    it("título con icono de estado, nivel con color de dificultad y 'desde' en rojo si no llegas", function()
        local c = ns.Output.CardModel(quest, {
            status = "blocked", playerLevel = 55, levelColor = "ffff8040",
        })
        assert.are.equal(ns.Output.StatusIcon("blocked") .. " El Lich, Ras Levescarcha", c.title)
        assert(c.levelText:find("|cffff8040" .. ns.L["PLAN_LEVEL"]:format(60) .. "|r", 1, true), c.levelText)
        assert(c.levelText:find("|cffff3333" .. ns.L["CARD_FROM"]:format(57) .. "|r", 1, true), c.levelText)
    end)

    it("'desde' sin color si ya llegas; sin nivel mínimo no sale", function()
        local c = ns.Output.CardModel(quest, { status = "available", playerLevel = 60 })
        assert(c.levelText:find(ns.L["CARD_FROM"]:format(57), 1, true))
        assert.is_nil(c.levelText:find("|cffff3333", 1, true))
        local c2 = ns.Output.CardModel({ id = 1, name = "X", level = 5 }, { status = "available", playerLevel = 10 })
        assert.is_nil(c2.levelText:find(ns.L["CARD_FROM"]:format(1), 1, true))
    end)

    it("línea de detalles: zona, clase, previas pendientes y como mucho una reputación", function()
        local c = ns.Output.CardModel(quest, {
            status = "available", zoneName = "Cumbre de Roca Negra", className = "|cff0070ddChamán|r",
            pending = 2, factionName = function(id) return id == 529 and "Alba Argenta" or "Otra" end,
        })
        assert(c.metaText:find("Cumbre de Roca Negra", 1, true), c.metaText)
        assert(c.metaText:find("Chamán", 1, true), c.metaText)
        assert(c.metaText:find(ns.L["CARD_PENDING"]:format(2), 1, true), c.metaText)
        assert(c.metaText:find("+250 Alba Argenta", 1, true), c.metaText)
        assert.is_nil(c.metaText:find("Otra", 1, true))
    end)

    it("sin nombre de facción se omite la reputación", function()
        local c2 = ns.Output.CardModel(quest, { status = "available", factionName = function() return nil end })
        assert.are.equal("", c2.metaText)
    end)

    it("sin previas pendientes ni datos extra, la línea queda vacía", function()
        local c = ns.Output.CardModel({ id = 1, name = "X" }, { status = "done", pending = 0 })
        assert.are.equal("", c.metaText)
    end)
end)
