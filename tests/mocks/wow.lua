-- Mock mínimo de la API de WoW para cargar el addon entero fuera del juego.
-- Ampliar cuando el addon use funciones nuevas.
local M = { chat = {}, frames = {} }

local function frameStub()
    local f = { scripts = {}, events = {}, shown = false }
    local mt = {}
    mt.__index = function(t, k)
        -- cualquier método no definido es un no-op que devuelve otro stub encadenable
        local fn = function() return frameStub() end
        rawset(t, k, fn)
        return fn
    end
    setmetatable(f, mt)
    f.RegisterEvent = function(self, e) self.events[e] = true end
    f.UnregisterEvent = function(self, e) self.events[e] = nil end
    f.SetScript = function(self, name, fn) self.scripts[name] = fn end
    f.GetScript = function(self, name) return self.scripts[name] end
    f.Show = function(self) self.shown = true end
    f.Hide = function(self) self.shown = false end
    f.IsShown = function(self) return self.shown end
    f.SetShown = function(self, v) self.shown = v and true or false end
    f.GetStringHeight = function() return 10 end
    f.GetText = function(self) return self.text or "" end
    f.SetText = function(self, t) self.text = t end
    f.GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end
    f.TitleText = setmetatable({}, mt)
    f.TitleText.SetText = function() end
    return f
end

function M.install(opts)
    opts = opts or {}
    M.chat = {}
    M.frames = {}
    _G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) M.chat[#M.chat + 1] = msg end }
    _G.CreateFrame = function() local f = frameStub(); M.frames[#M.frames + 1] = f; return f end
    _G.UIParent = frameStub()
    _G.UISpecialFrames = {}
    _G.tinsert = table.insert
    _G.SlashCmdList = {}
    _G.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
    _G.GetLocale = function() return opts.locale or "esES" end
    _G.InCombatLockdown = function() return opts.inCombat or false end
    _G.UnitLevel = function() return opts.level or 10 end
    _G.UnitRace = function() return "Humano", "Human", 1 end
    _G.UnitClass = function() return "Guerrero", "WARRIOR", 1 end
    _G.UnitFactionGroup = function() return "Alliance", "Alianza" end
    _G.GetProfessions = function() return nil end
    _G.C_AddOns = {
        GetAddOnMetadata = function() return "0.1.0-test" end,
        IsAddOnLoaded = function(name) return opts.addons and opts.addons[name] or false end,
    }
    local completed = {}
    for _, id in ipairs(opts.completed or {}) do completed[id] = true end
    _G.C_QuestLog = {
        IsQuestFlaggedCompleted = function(id) return completed[id] == true end,
        GetLogIndexForQuestID = function() return nil end,
    }
    _G.C_Reputation = { GetFactionDataByID = function() return nil end }
end

--- Carga el addon siguiendo el orden del .toc y dispara los eventos de arranque.
function M.loadAddon()
    local ns = {}
    local toc = assert(io.open("QuestPrereq/QuestPrereq.toc")):read("*a")
    for line in toc:gmatch("[^\r\n]+") do
        if not line:match("^%s*#") and line:match("%.lua%s*$") then
            local path = "QuestPrereq/" .. line:gsub("\\", "/"):gsub("%s+$", "")
            assert(loadfile(path))("QuestPrereq", ns)
        end
    end
    for _, f in ipairs(M.frames) do
        local onEvent = f.scripts.OnEvent
        if onEvent and f.events.ADDON_LOADED then
            onEvent(f, "ADDON_LOADED", "QuestPrereq")
            onEvent(f, "PLAYER_LOGIN")
        end
    end
    return ns
end

return M
