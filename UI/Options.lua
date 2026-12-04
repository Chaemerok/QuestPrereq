local ADDON_NAME, ns = ...
local L = ns.L

--[[
Página de opciones en el menú del juego (Opciones → AddOns → QuestPrereq).

API de Settings verificada en warcraft.wiki.gg (página "Settings API", rehecha en 10.0.0 y 11.0.2):
  Settings.RegisterVerticalLayoutCategory(name) → category (category:GetID())
  Settings.RegisterAddOnSetting(category, variable, variableKey, variableTbl, variableType, name, defaultValue)
    → setting; setting:SetValueChangedCallback(fn(setting, value))
  Settings.CreateCheckbox(category, setting, tooltip)
  Settings.RegisterAddOnCategory(category)
  Settings.OpenToCategory(categoryID)  (la wiki la marca a la vez como añadida y "Removed": se usa con pcall)
  Deslizadores (ejemplo de la misma página): Settings.CreateSliderOptions(minValue, maxValue, step),
    options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right), Settings.CreateSlider(category, setting,
    options, tooltip). Tipo de la variable: type(defaultValue) → "number".
El desplegable (CreateDropdown) no está documentado en la wiki: por eso las opciones de dos valores son casillas.
Aspecto: escala de la ventana (QuestPrereqDB.scale), y escala y opacidad del fondo del panel de seguimiento
(QuestPrereqDB.tracker.scale/alpha). Los deslizadores van en su propio pcall: si fallan, la casilla sigue.
La opción se guarda directamente en QuestPrereqDB (variableTbl), igual que la cambia /qp waymode.
Idioma (QuestPrereqDB.language = "auto"|"enUS"|"esES"): opción de varios valores (`choices`). En la página del juego,
sin desplegable documentado, es un deslizador de 1 a 3 sobre una tabla intermedia (el ajuste guarda un número y
QuestPrereqDB un texto); en el menú propio, pasos −/+. Cambiarla pide /reload (ns:SetLanguage avisa).
Todo va con pcall: si la API no existe o cambia, el addon sigue funcionando y /qp opciones lo dice.
]]

local Options = {}
ns.Options = Options

local category = nil

-- Límites de los valores numéricos (los deslizadores y Options.Clamp, por si el archivo guardado trae otra cosa)
local LIMITS = {
    scale = { min = 0.6, max = 1.5, step = 0.05, default = 1 },
    alpha = { min = 0, max = 1, step = 0.05, default = 0.9 },
    font = { min = -2, max = 4, step = 1, default = 0 },   -- puntos de letra sobre los de la ventana
}

--- Número válido para la opción `kind` ("scale"|"alpha"): fuera de rango se recorta; si no es número, el de fábrica.
function Options.Clamp(value, kind)
    local lim = LIMITS[kind]
    if type(value) ~= "number" or value ~= value then return lim.default end
    return math.max(lim.min, math.min(lim.max, value))
end

-- Las opciones: la página del juego y el menú propio de la ventana (el engranaje) leen y cambian estas.
local function db() return ns.db end
local function trackerDb() return ns.db.tracker end
local function applyWindow() if ns.MainFrame then ns.MainFrame:ApplyScale() end end
local function applyTracker() if ns.Tracker then ns.Tracker:ApplyLook() end end

-- Opción de varios valores: índice de `value` en `choices` (1 si no está).
local function indexOf(choices, value)
    for i, c in ipairs(choices) do if c == value then return i end end
    return 1
end

-- Valor válido de una opción de varios valores: acepta el valor o su índice (el deslizador da números).
local function toChoice(d, value)
    if type(value) == "number" then return d.choices[value] or d.choices[1] end
    for _, c in ipairs(d.choices) do if c == value then return c end end
    return d.choices[1]
end

local DEFS = {
    { id = "language", tbl = db, key = "language", choices = ns.LANGUAGES,
      label = "OPTIONS_LANGUAGE", tip = "OPTIONS_LANGUAGE_TIP", variable = "QuestPrereq_Language",
      apply = function(v) ns:SetLanguage(v) end },
    { id = "useTomTom", tbl = db, key = "useTomTom", type = "boolean", default = true,
      label = "OPTIONS_USE_TOMTOM", tip = "OPTIONS_USE_TOMTOM_TIP", variable = "QuestPrereq_UseTomTom",
      apply = function(v) ns:SetUseTomTom(v) end },
    { id = "scale", tbl = db, key = "scale", kind = "scale",
      label = "OPTIONS_SCALE", tip = "OPTIONS_SCALE_TIP", variable = "QuestPrereq_Scale", apply = applyWindow },
    { id = "fontSize", tbl = db, key = "fontSize", kind = "font",
      label = "OPTIONS_FONT_SIZE", tip = "OPTIONS_FONT_SIZE_TIP", variable = "QuestPrereq_FontSize",
      apply = function()
          if ns.MainFrame then ns.MainFrame:ApplyFontSize() end
          if ns.Tracker then ns.Tracker:Refresh() end
      end },
    { id = "trackerScale", tbl = trackerDb, key = "scale", kind = "scale",
      label = "OPTIONS_TRACKER_SCALE", tip = "OPTIONS_TRACKER_SCALE_TIP", variable = "QuestPrereq_TrackerScale",
      apply = applyTracker },
    { id = "trackerAlpha", tbl = trackerDb, key = "alpha", kind = "alpha",
      label = "OPTIONS_TRACKER_ALPHA", tip = "OPTIONS_TRACKER_ALPHA_TIP", variable = "QuestPrereq_TrackerAlpha",
      apply = applyTracker },
}
local DEF_BY_ID = {}
for _, d in ipairs(DEFS) do DEF_BY_ID[d.id] = d end

local settingById = {}   -- id → setting de la página del juego (si se pudo registrar)

--- Valor actual de una opción (los números ya recortados).
function Options.Get(id)
    local d = DEF_BY_ID[id]
    local v = d.tbl()[d.key]
    if d.kind then return Options.Clamp(v, d.kind) end
    if d.choices then return toChoice(d, v) end
    if v == nil then return d.default end
    return v
end

local function round(v, step)
    -- a dos decimales: 19 * 0.05 da 0.9500000000000001 y luego no es igual a 0.95
    return tonumber(("%.2f"):format(math.floor(v / step + 0.5) * step))
end

--- Cambia una opción y la aplica. Si la página del juego está registrada, pasa por su setting (así se ve igual allí).
function Options.Set(id, value)
    local d = DEF_BY_ID[id]
    if d.choices then
        -- apply guarda el valor (y avisa si cambia): el ajuste del juego llega a él por su callback
        value = toChoice(d, value)
        local setting = settingById[id]
        if setting then pcall(setting.SetValue, setting, indexOf(d.choices, value)) end
        if d.tbl()[d.key] ~= value then d.apply(value) end
        return value
    end
    if d.kind then value = Options.Clamp(round(value, LIMITS[d.kind].step), d.kind) end
    local setting = settingById[id]
    if setting and pcall(setting.SetValue, setting, value) then
        if d.tbl()[d.key] == value then return value end
    end
    d.tbl()[d.key] = value
    d.apply(value)
    return value
end

--- Sube o baja una opción numérica un paso.
function Options.Step(id, dir)
    local d = DEF_BY_ID[id]
    if d.choices then
        local i = math.max(1, math.min(#d.choices, indexOf(d.choices, Options.Get(id)) + dir))
        return Options.Set(id, d.choices[i])
    end
    return Options.Set(id, Options.Get(id) + dir * LIMITS[d.kind].step)
end

--- Texto del valor: escala "1.05", opacidad "90%".
function Options.Format(id)
    local d = DEF_BY_ID[id]
    local v = Options.Get(id)
    if d.choices then return ns:LanguageLabel(v) end
    if d.kind == "alpha" then return ("%d%%"):format(math.floor(v * 100 + 0.5)) end
    if d.kind == "font" then return v == 0 and "0" or ("%+d"):format(v) end
    return ("%.2f"):format(v)
end

-- Tabla intermedia del ajuste de una opción de varios valores: lee el índice del valor guardado; al escribir no
-- hace nada (el callback del ajuste llama a apply, que guarda el texto y avisa).
local function choiceProxy(d)
    return setmetatable({}, {
        __index = function() return indexOf(d.choices, Options.Get(d.id)) end,
        __newindex = function() end,
    })
end

local function register(cat, d)
    local default = d.default
    if d.kind then default = LIMITS[d.kind].default end
    local tbl = d.tbl()
    if d.choices then default, tbl = 1, choiceProxy(d) end
    local setting = Settings.RegisterAddOnSetting(cat, d.variable, d.key, tbl, d.type or "number",
        L[d.label], default)
    setting:SetValueChangedCallback(function(_, value)
        if d.choices then return d.apply(toChoice(d, value)) end
        d.apply(value)
    end)
    settingById[d.id] = setting
    return setting
end

-- Idioma: deslizador de 1 a #choices. El formateador con función (texto del idioma en vez del número) no está
-- documentado en la wiki (solo SetLabelFormatter(Label.Right)): va con pcall y, si falla, se ve el número.
-- TODO(verificar-api): SetLabelFormatter(label, fn)
local function addLanguage(cat)
    if not (Settings.CreateSlider and Settings.CreateSliderOptions) then return end
    local d = DEF_BY_ID.language
    local setting = register(cat, d)
    local opts = Settings.CreateSliderOptions(1, #d.choices, 1)
    if opts.SetLabelFormatter and MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
        local right = MinimalSliderWithSteppersMixin.Label.Right
        local okFmt = pcall(opts.SetLabelFormatter, opts, right, function(value)
            return ns:LanguageLabel(toChoice(d, math.floor(value + 0.5)))
        end)
        if not okFmt then opts:SetLabelFormatter(right) end
    end
    Settings.CreateSlider(cat, setting, opts, L[d.tip])
end

local function addAppearance(cat)
    if not (Settings.CreateSlider and Settings.CreateSliderOptions) then return end
    for _, d in ipairs(DEFS) do
        if d.kind then
            local setting = register(cat, d)
            local lim = LIMITS[d.kind]
            local opts = Settings.CreateSliderOptions(lim.min, lim.max, lim.step)
            if opts.SetLabelFormatter and MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
                opts:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
            end
            Settings.CreateSlider(cat, setting, opts, L[d.tip])
        end
    end
end

function Options.Register()
    if category ~= nil then return category ~= false end
    category = false
    if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterAddOnSetting
            and Settings.CreateCheckbox and Settings.RegisterAddOnCategory) then
        return false
    end
    local ok, err = pcall(function()
        local cat = Settings.RegisterVerticalLayoutCategory(ADDON_NAME)
        Settings.CreateCheckbox(cat, register(cat, DEF_BY_ID.useTomTom), L["OPTIONS_USE_TOMTOM_TIP"])
        local okLang, errLang = pcall(addLanguage, cat)
        if not okLang then ns:Debug("Opciones (idioma): %s", tostring(errLang)) end
        local okLook, errLook = pcall(addAppearance, cat)
        if not okLook then ns:Debug("Opciones (aspecto): %s", tostring(errLook)) end
        Settings.RegisterAddOnCategory(cat)
        category = cat
    end)
    if not ok then ns:Debug("Opciones: %s", tostring(err)) end
    return category ~= false
end

--- Abre la página de opciones. @return true si se pudo.
function Options.Open()
    if InCombatLockdown() then return false end
    if not (Options.Register() and Settings.OpenToCategory) then return false end
    local ok = pcall(Settings.OpenToCategory, category:GetID())
    return ok
end

---------------------------------------------------------------------------
-- Menú propio dentro de la ventana (engranaje de la barra de título)
---------------------------------------------------------------------------
--[[
Las mismas opciones sin salir de la ventana: casilla de TomTom y pasos −/+ para escalas y opacidad (sin
plantillas de deslizador: solo widgets básicos, Button/CheckButton con texturas del juego). Abajo, un botón a la
página del juego (esa sí cierra la ventana, que va por encima). Nada en combate.
CheckButton:SetChecked/SetCheckedTexture verificadas en warcraft.wiki.gg.
]]
local MENU_W, ROW_H, MENU_PAD = 270, 26, 10
local PLUS = "Interface\\Buttons\\UI-PlusButton-Up"
local MINUS = "Interface\\Buttons\\UI-MinusButton-Up"
local MENU_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local menu

local function showTip(owner, d)
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:AddLine(L[d.label])
    GameTooltip:AddLine(L[d.tip], 1, 1, 1, true)
    GameTooltip:Show()
end

local function hideTip() GameTooltip:Hide() end

local function blocked()
    if InCombatLockdown() then ns:Print(L["IN_COMBAT"]); return true end
end

--- Pone en el menú los valores actuales.
function Options.RefreshMenu()
    if not (menu and menu.reloadButton) then return end
    for id, row in pairs(menu.rows) do
        if row.check then
            row.check:SetChecked(Options.Get(id) and true or false)
            local note = ""
            if not ns.PlayerState.HasTomTom() then note = " " .. L["OPTIONS_TOMTOM_MISSING"] end
            row.label:SetText(L[DEF_BY_ID[id].label] .. note)
        else
            row.value:SetText(Options.Format(id))
        end
    end
    -- Idioma cambiado: botón para recargar (encima del de la página del juego)
    local pending = ns:LanguagePending()
    menu.reloadButton:SetShown(pending)
    menu.gameButton:ClearAllPoints()
    if pending then
        menu.gameButton:SetPoint("TOPLEFT", menu.reloadButton, "BOTTOMLEFT", 0, -4)
    else
        menu.gameButton:SetPoint("TOPLEFT", MENU_PAD, menu.rowsBottom - 6)
    end
    menu:SetHeight(-menu.rowsBottom + 6 + 22 + MENU_PAD + (pending and 26 or 0))
end

-- Recargar la interfaz (aplica el idioma). C_UI.Reload (alias ReloadUI) verificada en warcraft.wiki.gg:
-- restringida, pide un evento de hardware → solo desde el clic del botón.
local function reloadUI()
    if blocked() then return end
    if C_UI and C_UI.Reload then return C_UI.Reload() end
    if ReloadUI then ReloadUI() end
end

local function stepButton(parent, texture, id, dir)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(16, 16)
    b:SetNormalTexture(texture)
    b:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")
    b:SetScript("OnClick", function()
        if blocked() then return end
        Options.Step(id, dir)
        Options.RefreshMenu()
    end)
    b:SetScript("OnEnter", function(self) showTip(self, DEF_BY_ID[id]) end)
    b:SetScript("OnLeave", hideTip)
    return b
end

local function newLabel(parent, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    fs:SetJustifyH("LEFT")
    return fs
end

--- Crea (una vez) el menú, anclado bajo `anchor`, dentro de `parent` (la ventana).
function Options.CreateMenu(parent, anchor)
    if menu then return menu end
    menu = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    menu:SetBackdrop(MENU_BACKDROP)
    local T = ns.Theme.colors
    menu:SetBackdropColor(T.panelBg[1], T.panelBg[2], T.panelBg[3], 0.97)
    menu:SetBackdropBorderColor(T.panelBorder[1], T.panelBorder[2], T.panelBorder[3], 1)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 4, -2)
    menu:EnableMouse(true)   -- que los clics no pasen a la ventana de debajo
    menu.rows = {}

    local title = newLabel(menu, "GameFontNormal")
    title:SetPoint("TOPLEFT", MENU_PAD, -MENU_PAD)
    title:SetText(L["OPTIONS_BUTTON"])

    local y = -MENU_PAD - 20
    for _, d in ipairs(DEFS) do
        local row = {}
        if d.type == "boolean" then
            local cb = CreateFrame("CheckButton", nil, menu)
            cb:SetSize(22, 22)
            cb:SetPoint("TOPLEFT", MENU_PAD - 4, y + 2)
            cb:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
            cb:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
            cb:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
            cb:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
            cb:SetScript("OnClick", function()
                if not blocked() then Options.Set(d.id, not Options.Get(d.id)) end
                Options.RefreshMenu()
            end)
            cb:SetScript("OnEnter", function(self) showTip(self, d) end)
            cb:SetScript("OnLeave", hideTip)
            row.check = cb
            row.label = newLabel(menu)
            row.label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
            row.label:SetPoint("RIGHT", menu, "RIGHT", -MENU_PAD, 0)
        else
            row.label = newLabel(menu)
            row.label:SetPoint("TOPLEFT", MENU_PAD, y - 4)
            row.label:SetText(L[d.label])
            row.plus = stepButton(menu, PLUS, d.id, 1)
            row.plus:SetPoint("TOPRIGHT", -MENU_PAD, y - 2)
            row.value = newLabel(menu)
            row.value:SetJustifyH("CENTER")
            row.value:SetWidth(d.choices and 110 or 40)
            row.value:SetPoint("RIGHT", row.plus, "LEFT", -2, 0)
            row.minus = stepButton(menu, MINUS, d.id, -1)
            row.minus:SetPoint("RIGHT", row.value, "LEFT", -2, 0)
            row.label:SetPoint("RIGHT", row.minus, "LEFT", -4, 0)
        end
        menu.rows[d.id] = row
        y = y - ROW_H
    end

    menu.rowsBottom = y
    local reload = CreateFrame("Button", nil, menu, "UIPanelButtonTemplate")
    reload:SetSize(MENU_W - 2 * MENU_PAD, 22)
    reload:SetPoint("TOPLEFT", MENU_PAD, y - 6)
    reload:SetText(L["OPTIONS_RELOAD"])
    reload:SetScript("OnClick", reloadUI)
    reload:Hide()
    menu.reloadButton = reload

    local game = CreateFrame("Button", nil, menu, "UIPanelButtonTemplate")
    game:SetSize(MENU_W - 2 * MENU_PAD, 22)
    game:SetPoint("TOPLEFT", MENU_PAD, y - 6)
    game:SetText(L["OPTIONS_GAME_PAGE"])
    game:SetScript("OnClick", function()
        if ns:OpenOptions() then parent:Hide() end
    end)
    menu.gameButton = game

    menu:SetSize(MENU_W, -y + 6 + 22 + MENU_PAD)
    menu:SetScript("OnShow", Options.RefreshMenu)
    menu:Hide()
    return menu
end

function Options.GetMenu()
    return menu
end

--- Engranaje: muestra u oculta el menú.
function Options.ToggleMenu()
    if not menu then return end
    if menu:IsShown() then return menu:Hide() end
    if blocked() then return end
    menu:Show()
    Options.RefreshMenu()
end
