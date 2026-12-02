local H = require("tests.helpers")

-- Geometría del botón del minimapa (funciones puras de UI/MinimapButton.lua).
describe("MinimapButton (geometría)", function()
    local M

    before_each(function()
        M = H.load({ "UI/MinimapButton.lua" }).MinimapButton
    end)

    local function near(a, b) return math.abs(a - b) < 1e-6 end

    it("ángulo → posición sobre el borde del círculo", function()
        local x, y = M.PositionFor(0, 80)
        assert(near(x, 80) and near(y, 0))
        x, y = M.PositionFor(90, 80)
        assert(near(x, 0) and near(y, 80))
        x, y = M.PositionFor(225, 100)
        assert(near(x, -70.71067811865476) and near(y, -70.71067811865476))
    end)

    it("posición del cursor → ángulo en [0, 360)", function()
        assert(near(M.AngleFor(100, 100, 150, 100), 0))
        assert(near(M.AngleFor(100, 100, 100, 150), 90))
        assert(near(M.AngleFor(100, 100, 50, 100), 180))
        assert(near(M.AngleFor(100, 100, 100, 50), 270))
    end)

    it("ida y vuelta", function()
        for _, a in ipairs({ 10, 135, 200, 359 }) do
            local x, y = M.PositionFor(a, 90)
            assert(near(M.AngleFor(0, 0, x, y), a), "ángulo " .. a)
        end
    end)
end)

describe("MinimapButton (addon cargado)", function()
    local WoW = require("tests.mocks.wow")
    local ns

    before_each(function()
        WoW.install({})
        ns = WoW.loadAddon()
    end)

    it("se crea al entrar, con el ángulo por defecto guardado en la configuración", function()
        local b = ns.MinimapButton._GetButton()
        assert(b, "no se creó el botón")
        assert.is_true(b:IsShown())
        assert.are.equal(225, ns.db.minimap.angle)
    end)

    it("icono propio: Media/icon-round.tga (minimapa) e icon.tga (lista de addons) dentro del addon", function()
        assert.are.equal("Interface/AddOns/QuestPrereq/Media/icon-round", ns.MinimapButton.ICON)
        for _, name in ipairs({ "icon-round.tga", "icon.tga" }) do
            local f = io.open("QuestPrereq/Media/" .. name, "rb")
            assert(f, "falta QuestPrereq/Media/" .. name)
            f:close()
        end
    end)

    it("clic abre y cierra la ventana", function()
        local b = ns.MinimapButton._GetButton()
        b:GetScript("OnClick")(b)
        assert.is_true(ns.MainFrame:IsShown())
        b:GetScript("OnClick")(b)
        assert.is_false(ns.MainFrame:IsShown())
    end)

    it("arrastrar guarda el ángulo del cursor respecto al centro del minimapa", function()
        local b = ns.MinimapButton._GetButton()
        b:GetScript("OnDragStart")(b, "LeftButton")
        WoW.cursor = { 500, 500 }            -- justo encima del centro → 90º
        b:GetScript("OnUpdate")(b, 0.016)
        b:GetScript("OnDragStop")(b)
        assert.is_true(math.abs(ns.db.minimap.angle - 90) < 1e-6)
        assert.is_nil(b:GetScript("OnUpdate"))
    end)

    it("/qp minimap lo oculta y lo vuelve a mostrar", function()
        local b = ns.MinimapButton._GetButton()
        _G.SlashCmdList.QUESTPREREQ("minimap")
        assert.is_false(b:IsShown())
        assert.is_true(ns.db.minimap.hide)
        _G.SlashCmdList.QUESTPREREQ("minimap")
        assert.is_true(b:IsShown())
    end)
end)
