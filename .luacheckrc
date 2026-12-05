std = "lua51"
max_line_length = 140
codes = true
exclude_files = { ".luarocks", "lua_modules", "Libs", ".release" }

ignore = {
    "212/self",   -- argumento self sin usar
}

-- Globales que el addon escribe
globals = {
    "QuestPrereqDB",
    "SLASH_QUESTPREREQ1", "SLASH_QUESTPREREQ2",
    "SlashCmdList",
}

-- API de WoW que se lee (ampliar según se use; verificar en warcraft.wiki.gg)
read_globals = {
    "bit", "strtrim", "wipe", "tinsert",
    "CreateFrame", "UIParent", "DEFAULT_CHAT_FRAME",
    "UnitLevel", "UnitRace", "UnitClass", "UnitFactionGroup", "UnitName", "GetRealmName",
    "GetLocale", "InCombatLockdown",
    "GetProfessions", "GetProfessionInfo", "GetClassInfo",
    "C_QuestLog", "C_Reputation", "C_AddOns", "C_Timer", "C_Map",
    "LibQuestieDB",
    "UISpecialFrames",
    "TooltipDataProcessor", "Enum", "ItemRefTooltip", "NUM_CHAT_WINDOWS", "IsModifiedClick",
    "Minimap", "GameTooltip", "GetCursorPosition", "C_Texture", "IsControlKeyDown", "GetQuestDifficultyColor", "C_ClassColor",
    "C_Item", "C_CurrencyInfo", "UiMapPoint", "C_SuperTrack", "TomTom", "GetQuestLogRewardXP", "GetQuestLogRewardMoney", "GetNumQuestLogRewards",
    "GetQuestLogRewardInfo", "GetNumQuestLogChoices", "GetQuestLogChoiceInfo", "Settings",
    "MinimalSliderWithSteppersMixin", "C_UI", "ReloadUI", "GetQuestID",
}

files["tests/**"] = {
    std = "+busted",
    globals = { "_G", "bit", "LibQuestieDB" },
}
