local WoW = require("tests.mocks.wow")

-- Botón "Cadena" en los detalles del registro de misiones del juego (UI/QuestLogButton.lua).
describe("Registro de misiones: botón Cadena", function()
    local ns

    -- Estructura mínima de QuestMapFrame.DetailsFrame.BackFrame.BackButton (Blizzard_UIPanels_Game).
    local function loadWithQuestLog(questId, completed)
        WoW.install({ level = 10, completed = completed or { 900001 } })
        local backFrame = CreateFrame("Frame")
        local back = CreateFrame("Button")
        back.GetParent = function() return backFrame end
        _G.QuestMapFrame = { DetailsFrame = { questID = questId, BackFrame = { BackButton = back } } }
        ns = WoW.loadAddon()
    end

    after_each(function() _G.QuestMapFrame = nil end)

    it("se pone junto a Volver al entrar en el juego", function()
        loadWithQuestLog(900003)
        local button = ns.QuestLogButton.GetButton()
        assert.is_truthy(button)
        assert.are.equal(ns.L["QUESTLOG_BUTTON"], button:GetText())
    end)

    it("sin el registro de misiones no hace nada ni falla", function()
        WoW.install({ level = 10 })
        _G.QuestMapFrame = nil
        ns = WoW.loadAddon()
        assert.is_false(ns.QuestLogButton.Install())
        assert.is_nil(ns.QuestLogButton.CurrentQuestId())
    end)

    it("al pulsarlo abre la ventana en el Árbol de la misión que se está viendo", function()
        loadWithQuestLog(900003)
        local open = spy.on(ns.MainFrame, "OpenQuest")
        ns.QuestLogButton.GetButton():GetScript("OnClick")(ns.QuestLogButton.GetButton())
        assert.spy(open).was_called_with(match._, 900003, false, "tree")
        assert.is_true(ns.MainFrame:IsShown())
        assert.are.equal("tree", ns.MainFrame:GetTab())
    end)

    it("el tooltip dice en qué paso de la cadena está", function()
        loadWithQuestLog(900003)
        -- 900001 hecha → 900002 → 900003: paso 2 de 3
        local lines = ns.QuestLogButton.TipLines(900003)
        assert.are.equal(ns.L["QUESTLOG_STEP"]:format(2, 3), lines[1])
        assert.has_no.errors(function() ns.QuestLogButton.GetButton():GetScript("OnEnter")(ns.QuestLogButton.GetButton()) end)
    end)

    it("en combate no abre nada", function()
        loadWithQuestLog(900003)
        _G.InCombatLockdown = function() return true end
        ns.QuestLogButton.GetButton():GetScript("OnClick")(ns.QuestLogButton.GetButton())
        assert.is_falsy(ns.MainFrame:IsShown())
    end)
end)

-- Mismo botón en la ventana de la misión que ofrece un PNJ (QuestFrameDetailPanel, entre Aceptar y Rechazar).
describe("Ventana del PNJ: botón Cadena", function()
    local ns

    local function loadWithQuestFrame(offered)
        WoW.install({ level = 10, completed = { 900001 }, offeredQuest = offered })
        _G.QuestFrame = CreateFrame("Frame")
        _G.QuestFrameDetailPanel = CreateFrame("Frame")
        _G.QuestFrameAcceptButton = CreateFrame("Button")
        ns = WoW.loadAddon()
    end

    after_each(function()
        _G.QuestFrame, _G.QuestFrameDetailPanel, _G.QuestFrameAcceptButton = nil, nil, nil
    end)

    it("se pone al entrar en el juego y abre el Árbol de la misión ofrecida", function()
        loadWithQuestFrame(900003)
        local b = ns.QuestLogButton.GetOfferButton()
        assert.is_truthy(b)
        assert.are.equal(ns.L["QUESTLOG_BUTTON"], b:GetText())
        local open = spy.on(ns.MainFrame, "OpenQuest")
        b:GetScript("OnClick")(b)
        assert.spy(open).was_called_with(match._, 900003, false, "tree")
        assert.has_no.errors(function() b:GetScript("OnEnter")(b) end)
    end)

    it("sin misión ofrecida (GetQuestID 0) no hace nada", function()
        loadWithQuestFrame(nil)
        local b = ns.QuestLogButton.GetOfferButton()
        local open = spy.on(ns.MainFrame, "OpenQuest")
        b:GetScript("OnClick")(b)
        assert.spy(open).was_not_called()
        assert.is_nil(ns.QuestLogButton.OfferedQuestId())
    end)

    it("sin la ventana del PNJ no se pone ni falla", function()
        WoW.install({ level = 10 })
        ns = WoW.loadAddon()
        assert.is_nil(ns.QuestLogButton.GetOfferButton())
        assert.is_false(ns.QuestLogButton.InstallQuestFrame())
    end)
end)

describe("Output.ChainTip", function()
    local ns

    before_each(function()
        WoW.install({ level = 10 })
        ns = WoW.loadAddon()
    end)

    it("primera de la cadena, sin saber las siguientes", function()
        assert.are.same({ ns.L["QUESTLOG_FIRST"] }, ns.Output.ChainTip(0, 1, nil))
    end)

    it("paso actual (las hechas + 1) y cuántas vienen después", function()
        assert.are.same({ ns.L["QUESTLOG_STEP"]:format(3, 5), ns.L["QUESTLOG_AFTER"]:format("4") },
            ns.Output.ChainTip(2, 5, 4, false))
    end)

    it("toda la cadena hecha: no pasa del total", function()
        assert.are.equal(ns.L["QUESTLOG_STEP"]:format(5, 5), ns.Output.ChainTip(5, 5, nil)[1])
    end)

    it("última de la cadena y cadena recortada", function()
        assert.are.equal(ns.L["QUESTLOG_LAST"], ns.Output.ChainTip(0, 1, 0)[2])
        assert.are.equal(ns.L["QUESTLOG_AFTER"]:format("60+"), ns.Output.ChainTip(0, 1, 60, true)[2])
    end)
end)
