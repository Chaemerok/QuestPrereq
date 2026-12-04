local WoW = require("tests.mocks.wow")

-- Idioma de los textos: el del juego (español → esES; cualquier otro → inglés) o el elegido en las opciones.
describe("Idioma del addon", function()
    local ns

    local function chat() return table.concat(WoW.chat, "\n") end

    -- Carga el addon con el cliente en `locale` y, si se da, QuestPrereqDB.language = `saved`.
    local function load(locale, saved)
        WoW.install({ level = 10, locale = locale })
        if saved then _G.QuestPrereqDB = { language = saved } end
        ns = WoW.loadAddon()
        return ns
    end

    describe("ResolveLanguage", function()
        before_each(function() load("esES") end)

        it("auto: el del juego si es español o inglés; si no, inglés", function()
            assert.are.equal("esES", ns.ResolveLanguage("auto", "esES"))
            assert.are.equal("esES", ns.ResolveLanguage("auto", "esMX"))
            assert.are.equal("enUS", ns.ResolveLanguage("auto", "enUS"))
            assert.are.equal("enUS", ns.ResolveLanguage("auto", "frFR"))
            assert.are.equal("enUS", ns.ResolveLanguage("auto", "deDE"))
            assert.are.equal("enUS", ns.ResolveLanguage(nil, "ruRU"))
        end)

        it("el elegido manda sobre el del juego", function()
            assert.are.equal("enUS", ns.ResolveLanguage("enUS", "esES"))
            assert.are.equal("esES", ns.ResolveLanguage("esES", "frFR"))
            assert.are.equal("enUS", ns.ResolveLanguage("xx", "enUS"))
        end)
    end)

    it("las dos traducciones tienen las mismas claves", function()
        load("esES")
        for key in pairs(ns.Translations.enUS) do
            assert(ns.Translations.esES[key], "falta en esES: " .. key)
        end
        for key in pairs(ns.Translations.esES) do
            assert(ns.Translations.enUS[key], "falta en enUS: " .. key)
        end
    end)

    it("juego en español: textos en español", function()
        load("esES")
        assert.are.equal("esES", ns.language)
        assert.are.equal("Puedes aceptar esta misión.", ns.L["CAN_ACCEPT"])
        assert.are.equal("Tribu Zandalar", ns.PlayerState.GetFactionName(270))
    end)

    it("juego en inglés o en otro idioma: textos en inglés", function()
        for _, locale in ipairs({ "enUS", "frFR", "deDE" }) do
            load(locale)
            assert.are.equal("enUS", ns.language, locale)
            assert.are.equal("You can accept this quest.", ns.L["CAN_ACCEPT"], locale)
            assert.are.equal("Zandalar Tribe", ns.PlayerState.GetFactionName(270), locale)
        end
        load("esMX")
        assert.are.equal("esES", ns.language)
    end)

    it("el idioma guardado manda sobre el del juego", function()
        load("esES", "enUS")
        assert.are.equal("enUS", ns.language)
        assert.are.equal("You can accept this quest.", ns.L["CAN_ACCEPT"])
        assert(chat():find("loaded", 1, true), chat())
        load("frFR", "esES")
        assert.are.equal("Puedes aceptar esta misión.", ns.L["CAN_ACCEPT"])
    end)

    it("un valor guardado raro vuelve a auto", function()
        load("enUS", "klingon")
        assert.are.equal("auto", ns.db.language)
        assert.are.equal("enUS", ns.language)
    end)

    it("/qp idioma: guarda la opción, avisa en el idioma nuevo y pide /reload", function()
        load("esES")
        _G.SlashCmdList.QUESTPREREQ("idioma")
        assert(chat():find("Juego (Español)", 1, true), chat())

        _G.SlashCmdList.QUESTPREREQ("idioma en")
        assert.are.equal("enUS", ns.db.language)
        assert(chat():find("Language: English", 1, true), chat())
        assert(chat():find("/reload", 1, true), chat())
        -- los textos no cambian hasta recargar
        assert.are.equal("esES", ns.language)
        assert.are.equal("Puedes aceptar esta misión.", ns.L["CAN_ACCEPT"])
        assert.is_true(ns:LanguagePending())

        _G.SlashCmdList.QUESTPREREQ("language auto")
        assert.are.equal("auto", ns.db.language)
        assert.is_false(ns:LanguagePending())

        WoW.chat = {}
        _G.SlashCmdList.QUESTPREREQ("idioma klingon")
        assert.are.equal("auto", ns.db.language)
        assert(chat():find(ns.L["LANGUAGE_UNKNOWN"], 1, true), chat())
    end)

    it("ApplyLanguage cambia los textos en la misma tabla ns.L", function()
        load("esES")
        local L = ns.L
        ns:ApplyLanguage("enUS")
        assert.are.equal(L, ns.L)
        assert.are.equal("You can accept this quest.", L["CAN_ACCEPT"])
        ns:ApplyLanguage("auto")
        assert.are.equal("Puedes aceptar esta misión.", L["CAN_ACCEPT"])
        assert.are.equal("CLAVE_QUE_NO_EXISTE", L["CLAVE_QUE_NO_EXISTE"])
    end)

    it("página del juego: deslizador de 1 a 3 con el nombre del idioma", function()
        load("esES")
        local slider
        for _, sl in ipairs(WoW.settings.sliders) do
            if sl.variable == "QuestPrereq_Language" then slider = sl end
        end
        assert(slider, "sin deslizador de idioma")
        assert.are.equal(1, slider.options.min)
        assert.are.equal(3, slider.options.max)
        assert.are.equal(1, slider.tbl[slider.key], "auto = 1")
        assert.are.equal("English", slider.options.formatter(2))
        assert.are.equal("Juego (Español)", slider.options.formatter(1))

        slider:SetValue(2)
        assert.are.equal("enUS", ns.db.language)
        assert.are.equal(2, slider.tbl[slider.key])
        slider:SetValue(3)
        assert.are.equal("esES", ns.db.language)
    end)

    it("menú del engranaje: pasos −/+ y botón para recargar", function()
        load("esES")
        ns.MainFrame:Toggle()
        local gear = ns.MainFrame.optionsButton
        gear:GetScript("OnClick")(gear)
        local menu = ns.Options.GetMenu()
        local row = menu.rows.language
        assert.are.equal("Juego (Español)", row.value:GetText())
        assert.is_false(menu.reloadButton:IsShown())

        row.plus:GetScript("OnClick")(row.plus)
        assert.are.equal("enUS", ns.db.language)
        assert.are.equal("English", row.value:GetText())
        assert.is_true(menu.reloadButton:IsShown())

        row.plus:GetScript("OnClick")(row.plus)
        row.plus:GetScript("OnClick")(row.plus)   -- ya en el último: se queda
        assert.are.equal("esES", ns.db.language)
        assert.is_false(menu.reloadButton:IsShown(), "es el que se ve: no hace falta recargar")

        row.minus:GetScript("OnClick")(row.minus)
        menu.reloadButton:GetScript("OnClick")(menu.reloadButton)
        assert.are.equal(1, WoW.reloads)
    end)
end)
