local H = require("tests.helpers")

-- UI/Theme.lua: atlas y fuentes del juego con respaldo si el cliente no los tiene.
describe("Theme", function()
    local ns, saved

    before_each(function()
        saved = { C_Texture = _G.C_Texture, GameFontNormalLarge = _G.GameFontNormalLarge }
        ns = H.load({ "UI/Theme.lua" })
    end)
    after_each(function()
        _G.C_Texture, _G.GameFontNormalLarge = saved.C_Texture, saved.GameFontNormalLarge
    end)

    local function fakeTexture()
        local t = {}
        function t:SetAtlas(name) self.atlas = name end
        function t:SetColorTexture(r, g, b, a) self.color = { r, g, b, a } end
        return t
    end

    it("usa el atlas si existe y un color liso si no", function()
        _G.C_Texture = { GetAtlasInfo = function(name) return name == "atlas-que-existe" and {} or nil end }
        local T = ns.Theme
        local a, b = fakeTexture(), fakeTexture()
        T.AtlasOr(a, "atlas-que-existe", T.colors.band)
        T.AtlasOr(b, "atlas-que-no-existe", T.colors.band)
        assert.are.equal("atlas-que-existe", a.atlas)
        assert.is_nil(b.atlas)
        assert.are.same({ T.colors.band[1], T.colors.band[2], T.colors.band[3], T.colors.band[4] }, b.color)
    end)

    it("fuente del juego si existe; si no, la de respaldo; siempre con el aumento", function()
        local fs = { SetFont = function(self, p, s) self.path, self.size = p, s end }
        local T = ns.Theme
        _G.GameFontNormalLarge = nil
        T.SetFont(fs, "title", 2, "Fonts/FRIZQT__.TTF", 12)
        assert.are.equal("Fonts/FRIZQT__.TTF", fs.path)
        assert.are.equal(14, fs.size)
        _G.GameFontNormalLarge = { GetFont = function() return "Fonts/MORPHEUS.TTF", 18, "" end }
        T.SetFont(fs, "title", 0, "Fonts/FRIZQT__.TTF", 12)
        assert.are.equal("Fonts/MORPHEUS.TTF", fs.path)
        assert.are.equal(18, fs.size)
    end)

    it("Ficha en oscuro: sin pergamino ni fuentes del libro de misiones", function()
        local T = ns.Theme
        assert.is_nil(T.ATLAS)
        assert.is_nil(T.colors.parchment)
        assert.are.equal("GameFontNormalLarge", T.FONTS.title)
        assert.are.same(T.ui.surface, T.colors.detailBg)
    end)

    it("PaintLines colorea y muestra u oculta las líneas", function()
        local function line()
            local l = { shown = true }
            function l:SetColorTexture(r, g, b, a) self.color = { r, g, b, a } end
            function l:Show() self.shown = true end
            function l:Hide() self.shown = false end
            return l
        end
        local lines = { line(), line() }
        ns.Theme.PaintLines(lines, { 0.1, 0.2, 0.3 }, false)
        assert.is_false(lines[1].shown)
        assert.are.same({ 0.1, 0.2, 0.3, 1 }, lines[2].color)
        ns.Theme.PaintLines(lines, { 0.1, 0.2, 0.3, 0.5 }, true)
        assert.is_true(lines[2].shown)
        assert.are.equal(0.5, lines[1].color[4])
    end)
end)
