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
El desplegable (CreateDropdown) no está documentado en la wiki: por eso las opciones de dos valores son casillas.
La opción se guarda directamente en QuestPrereqDB (variableTbl), igual que la cambia /qp waymode.
Todo va con pcall: si la API no existe o cambia, el addon sigue funcionando y /qp opciones lo dice.
]]

local Options = {}
ns.Options = Options

local category = nil

function Options.Register()
    if category ~= nil then return category ~= false end
    category = false
    if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterAddOnSetting
            and Settings.CreateCheckbox and Settings.RegisterAddOnCategory) then
        return false
    end
    local ok, err = pcall(function()
        local cat = Settings.RegisterVerticalLayoutCategory(ADDON_NAME)
        local setting = Settings.RegisterAddOnSetting(cat, "QuestPrereq_UseTomTom", "useTomTom", ns.db,
            "boolean", L["OPTIONS_USE_TOMTOM"], true)
        setting:SetValueChangedCallback(function(_, value) ns:SetUseTomTom(value) end)
        Settings.CreateCheckbox(cat, setting, L["OPTIONS_USE_TOMTOM_TIP"])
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
