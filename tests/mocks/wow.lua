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
    f.SetScale = function(self, v) self.scale = v end
    f.SetChecked = function(self, v) self.checked = v and true or false end
    f.GetChecked = function(self) return self.checked == true end
    f.SetBackdropColor = function(self, r, g, b, a) self.backdropColor = { r, g, b, a } end
    f.GetStringHeight = function() return 10 end
    f.GetStringWidth = function() return 50 end
    f.GetText = function(self) return self.text or "" end
    f.SetText = function(self, t) self.text = t end
    f.GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end
    -- tamaño y fuentes con números reales (la ventana calcula su disposición con ellos)
    f.width, f.height = 840, 540
    f.SetSize = function(self, w, h) self.width, self.height = w, h end
    f.SetWidth = function(self, w) self.width = w end
    f.SetHeight = function(self, h) self.height = h end
    f.GetWidth = function(self) return self.width end
    f.GetHeight = function(self) return self.height end
    f.GetLeft = function() return 100 end
    f.hScroll, f.vScroll = 0, 0
    f.GetHorizontalScroll = function(self) return self.hScroll end
    f.GetVerticalScroll = function(self) return self.vScroll end
    f.SetHorizontalScroll = function(self, v) self.hScroll = v end
    f.SetVerticalScroll = function(self, v) self.vScroll = v end
    f.GetHorizontalScrollRange = function() return 0 end
    f.GetVerticalScrollRange = function() return 0 end
    f.GetEffectiveScale = function() return 1 end
    f.GetFrameLevel = function() return 1 end
    f.GetFont = function(self) return "Fonts/FRIZQT__.TTF", rawget(self, "fontSize") or 12, "" end
    f.SetFont = function(self, _, size) self.fontSize = size end
    f.SetFontObject = function(self) self.fontSize = nil end
    f.TitleText = setmetatable({}, mt)
    f.TitleText.SetText = function() end
    return f
end

function M.install(opts)
    opts = opts or {}
    M.chat = {}
    M.frames = {}
    _G.QuestPrereqDB = nil -- SavedVariables limpias en cada test
    _G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) M.chat[#M.chat + 1] = msg end }
    _G.CreateFrame = function() local f = frameStub(); M.frames[#M.frames + 1] = f; return f end
    _G.UIParent = frameStub()
    _G.UISpecialFrames = {}
    -- misión que ofrece el PNJ en su ventana (0 = ninguna, como el juego fuera de QUEST_DETAIL)
    _G.GetQuestID = function() return opts.offeredQuest or 0 end
    _G.tinsert = table.insert
    _G.SlashCmdList = {}
    _G.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
    _G.GetLocale = function() return opts.locale or "esES" end
    _G.InCombatLockdown = function() return opts.inCombat or false end
    M.reloads = 0
    _G.C_UI = { Reload = function() M.reloads = M.reloads + 1 end }
    _G.GetQuestDifficultyColor = function(level)
        local diff = level - (opts.level or 10)
        if diff >= 5 then return { r = 1, g = 0.1, b = 0.1 } end
        if diff >= 3 then return { r = 1, g = 0.5, b = 0.25 } end
        return { r = 1, g = 1, b = 0 }
    end
    _G.C_ClassColor = {
        GetClassColor = function(file)
            return { WrapTextInColorCode = function(_, text) return "|cffc0c0c0" .. text .. "|r" end, file = file }
        end,
    }
    M.ctrl = false
    _G.IsControlKeyDown = function() return M.ctrl end
    _G.UnitLevel = function() return opts.level or 10 end
    _G.UnitRace = function() return "Humano", "Human", 1 end
    _G.UnitClass = function() return "Guerrero", "WARRIOR", opts.classId or 1 end
    _G.UnitFactionGroup = function() return "Alliance", "Alianza" end
    _G.UnitName = function() return opts.charName or "Tester" end
    _G.GetRealmName = function() return "Reino" end
    local classInfo = { [1] = { "Guerrero", "WARRIOR" }, [7] = { "Chamán", "SHAMAN" } }
    _G.GetClassInfo = function(id)
        local c = classInfo[id]
        if c then return c[1], c[2], id end
    end
    _G.GetProfessions = function() return nil end
    _G.C_AddOns = {
        GetAddOnMetadata = function() return "0.1.0-test" end,
        IsAddOnLoaded = function(name) return opts.addons and opts.addons[name] or false end,
    }
    local completed = {}
    for _, id in ipairs(opts.completed or {}) do completed[id] = true end
    -- M.complete(id): marca una misión como completada (simula entregarla)
    function M.complete(id) completed[id] = true end
    _G.C_QuestLog = {
        IsQuestFlaggedCompleted = function(id) return completed[id] == true end,
        GetLogIndexForQuestID = function() return nil end,
        RequestLoadQuestByID = function() end,
        GetQuestObjectives = function() return {} end,
    }
    -- Recompensas (opts.rewards = { [questId] = { xp, money } }); sin objetos por defecto.
    local rewards = opts.rewards or {}
    _G.GetQuestLogRewardXP = function(id) return rewards[id] and rewards[id].xp or 0 end
    _G.GetQuestLogRewardMoney = function(id) return rewards[id] and rewards[id].money or 0 end
    _G.GetNumQuestLogRewards = function() return 0 end
    _G.GetQuestLogRewardInfo = function() return nil end
    _G.GetNumQuestLogChoices = function() return 0 end
    _G.GetQuestLogChoiceInfo = function() return nil end
    _G.C_Item = {
        RequestLoadItemDataByID = function() end,
        -- itemID, tipo, subtipo, hueco, icono (fileID), clase, subclase
        GetItemInfoInstant = function(id) return id, "Armor", "Plate", "", 100000 + id, 4, 4 end,
    }
    _G.C_CurrencyInfo = { GetCoinTextureString = function(copper) return tostring(copper) .. "c" end }
    _G.C_Reputation = { GetFactionDataByID = function() return nil end }
    -- Mapas (opts.maps = { [uiMapID] = {name, mapType, parentMapID} }) y chincheta del juego
    M.userWaypoint, M.superTracked = nil, false
    _G.C_Map = {
        GetAreaInfo = function(id) return (opts.zones or {})[id] end,
        GetMapInfo = function(id)
            local m = (opts.maps or {})[id]
            if m then return { mapID = id, name = m.name, mapType = m.mapType, parentMapID = m.parentMapID or 0 } end
        end,
        CanSetUserWaypointOnMap = function(id) return (opts.maps or {})[id] ~= nil end,
        SetUserWaypoint = function(point) M.userWaypoint = point; return true end,
    }
    _G.UiMapPoint = {
        CreateFromCoordinates = function(mapID, x, y) return { uiMapID = mapID, x = x, y = y } end,
    }
    _G.C_SuperTrack = { SetSuperTrackedUserWaypoint = function(v) M.superTracked = v end }
    _G.TomTom = nil
    -- Settings (página de opciones): guarda lo registrado en M.settings
    M.settings = { categories = {}, checkboxes = {}, sliders = {}, opened = nil }
    _G.MinimalSliderWithSteppersMixin = { Label = { Right = 1 } }
    _G.Settings = {
        RegisterVerticalLayoutCategory = function(name)
            return { name = name, GetID = function() return 42 end }
        end,
        RegisterAddOnSetting = function(_, variable, key, tbl, vtype, name, default)
            local setting = { variable = variable, key = key, tbl = tbl, vtype = vtype, name = name, default = default }
            function setting:SetValueChangedCallback(fn) self.callback = fn end
            -- como el juego: escribe en la tabla y avisa
            function setting:SetValue(v) self.tbl[self.key] = v; if self.callback then self.callback(self, v) end end
            return setting
        end,
        CreateCheckbox = function(_, setting) table.insert(M.settings.checkboxes, setting) end,
        CreateSliderOptions = function(min, max, step)
            local o = { min = min, max = max, step = step }
            function o:SetLabelFormatter(where, fn) self.label = where; self.formatter = fn end
            return o
        end,
        CreateSlider = function(_, setting, options) setting.options = options; table.insert(M.settings.sliders, setting) end,
        RegisterAddOnCategory = function(cat) table.insert(M.settings.categories, cat) end,
        OpenToCategory = function(id) M.settings.opened = id end,
    }
    -- Temporizador síncrono: el callback se ejecuta al momento (salvo que opts.deferTimers).
    M.timers = {}
    _G.C_Timer = {
        After = function(_, fn) fn() end,
        NewTimer = function(_, fn)
            local t = { cancelled = false }
            function t:Cancel() self.cancelled = true end
            M.timers[#M.timers + 1] = { handle = t, fn = fn }
            if not opts.deferTimers then fn() end
            return t
        end,
    }
    _G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    -- Minimapa (centro en 500,400; 140 px de ancho) y cursor
    M.cursor = { 0, 0 }
    _G.GetCursorPosition = function() return M.cursor[1], M.cursor[2] end
    _G.Minimap = frameStub()
    _G.Minimap.GetWidth = function() return 140 end
    _G.Minimap.GetCenter = function() return 500, 400 end
    _G.Minimap.GetEffectiveScale = function() return 1 end
    _G.GameTooltip = frameStub()
    _G.Enum = { TooltipDataType = { Item = 0, Spell = 1, Quest = 23 } }
    M.tooltipPostCalls = {}
    -- Ventanas de chat: HookScript guarda el post-hook; M.clickLink(link) simula un clic en ChatFrame1.
    M.modified = false
    _G.IsModifiedClick = function() return M.modified end
    _G.NUM_CHAT_WINDOWS = 2
    for i = 1, 2 do
        local chat = { hooks = {} }
        function chat:HookScript(name, fn) self.hooks[name] = fn end
        _G["ChatFrame" .. i] = chat
    end
    function M.clickLink(link)
        local hook = _G.ChatFrame1.hooks.OnHyperlinkClick
        if hook then hook(_G.ChatFrame1, link, "[x]", "LeftButton") end
    end
    M.itemRef = { lines = {}, shown = 0, visible = true }
    function M.itemRef:AddLine(text) self.lines[#self.lines + 1] = text end
    function M.itemRef:Show() self.shown = self.shown + 1 end
    function M.itemRef:IsShown() return self.visible end
    function M.itemRef:GetName() return "ItemRefTooltip" end
    M.itemRef.hooks = {}
    function M.itemRef:HookScript(name, fn) self.hooks[name] = fn end
    _G.ItemRefTooltip = M.itemRef
    _G.TooltipDataProcessor = {
        AddTooltipPostCall = function(kind, fn)
            M.tooltipPostCalls[kind] = M.tooltipPostCalls[kind] or {}
            table.insert(M.tooltipPostCalls[kind], fn)
        end,
    }
end

--- Dispara un evento en todos los frames que lo tengan registrado.
function M.fire(event, ...)
    for _, f in ipairs(M.frames) do
        local onEvent = f.scripts.OnEvent
        if onEvent and f.events[event] then onEvent(f, event, ...) end
    end
end

--- Carga el addon siguiendo el orden del .toc y dispara los eventos de arranque.
function M.loadAddon()
    local ns = {}
    local toc = assert(io.open("QuestPrereq.toc")):read("*a")
    for line in toc:gmatch("[^\r\n]+") do
        if not line:match("^%s*#") and line:match("%.lua%s*$") then
            local path = line:gsub("\\", "/"):gsub("%s+$", "")
            assert(loadfile(path))("QuestPrereq", ns)
            if path:match("Data/StaticQuests%.lua$") then
                -- el addon publicado no trae misiones propias: los tests usan las de ejemplo
                for id, q in pairs(dofile("tests/fixtures/static_quests.lua")) do ns.StaticQuests[id] = q end
            end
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
