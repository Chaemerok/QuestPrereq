local H = require("tests.helpers")

-- UI/Theme.lua: atlas y fuentes del juego con respaldo si el cliente no los tiene.
describe("Theme", function()
    local ns, saved

    before_each(function()
        saved = { C_Texture = _G.C_Texture, QuestTitleFont = _G.QuestTitleFont }
        ns = H.load({ "UI/Theme.lua" })
    end)
    after_each(function()
        _G.C_Texture, _G.QuestTitleFont = saved.C_Texture, saved.QuestTitleFont
    end)

    local function fakeTexture()
        local t = {}
        function t:SetAtlas(name) self.atlas = name end
        function t:SetColorTexture(r, g, b, a) self.color = { r, g, b, a } end
        return t
    end

    it("usa el atlas si existe y un color liso si no", function()
        _G.C_Texture = { GetAtlasInfo = function(name) return name == "QuestDetailsBackgrounds" and {} or nil end }
        local T = ns.Theme
        local a, b = fakeTexture(), fakeTexture()
        T.AtlasOr(a, T.ATLAS.parchment, T.colors.parchment)
        T.AtlasOr(b, T.ATLAS.band, T.colors.band)
        assert.are.equal("QuestDetailsBackgrounds", a.atlas)
        assert.is_nil(b.atlas)
        assert.are.same(T.colors.band, b.color)
    end)

    it("fuente del juego si existe; si no, la de respaldo; siempre con el aumento", function()
        local fs = { SetFont = function(self, p, s) self.path, self.size = p, s end }
        local T = ns.Theme
        _G.QuestTitleFont = nil
        T.SetFont(fs, "title", 2, "Fonts/FRIZQT__.TTF", 12)
        assert.are.equal("Fonts/FRIZQT__.TTF", fs.path)
        assert.are.equal(14, fs.size)
        _G.QuestTitleFont = { GetFont = function() return "Fonts/MORPHEUS.TTF", 18, "" end }
        T.SetFont(fs, "title", 0, "Fonts/FRIZQT__.TTF", 12)
        assert.are.equal("Fonts/MORPHEUS.TTF", fs.path)
        assert.are.equal(18, fs.size)
    end)
end)
