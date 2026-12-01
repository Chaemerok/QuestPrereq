local _, ns = ...

-- Tabla de textos. enUS es la base: cualquier clave que falte en otro idioma cae aquí.
-- Si se pide una clave inexistente, se devuelve la propia clave (así se ve rápido qué falta).
local L = setmetatable({}, {
    __index = function(_, key) return key end,
})
ns.L = L
-- Idioma del cliente (lo usan Locales/* y Data/Overrides.lua). GetLocale verificada en warcraft.wiki.gg.
ns.locale = GetLocale and GetLocale() or "enUS"

L["ADDON_LOADED"] = "loaded. Type /qp <quest name>."
L["USAGE"] = "Usage: /qp (window) | /qp <quest name> | /qp id <questID> | /qp tooltip | /qp minimap | /qp debug"
L["NO_PROVIDER"] = "No quest database available. Install the QuestieDB addon for full data."
L["QUESTIEDB_OUTDATED"] = "Your QuestieDB version is too old for QuestPrereq. Update QuestieDB."
L["NOT_FOUND"] = "No quest found matching \"%s\"."
L["MULTIPLE_FOUND"] = "%d quests match \"%s\". Showing the first %d:"
L["IN_COMBAT"] = "Not available in combat."
L["DEBUG_ON"] = "Debug enabled."
L["DEBUG_OFF"] = "Debug disabled."

L["HEADER"] = "Requirements for %s"
L["CAN_ACCEPT"] = "You can accept this quest."
L["CANNOT_ACCEPT"] = "You cannot accept this quest yet."
L["UNKNOWN_RESULT"] = "Some requirements could not be checked."
L["ALREADY_DONE"] = "You have already completed this quest."
L["IN_LOG"] = "You already have this quest in your log."
L["IN_LOG_DATA_WARNING"] = "Requirements marked [X] are probably wrong in the quest database."

L["REQ_LEVEL"] = "Level %d (you: %d)"
L["REQ_RACE"] = "Race allowed"
L["REQ_CLASS"] = "Class allowed"
L["REQ_FACTION"] = "Faction: %s"
L["REQ_PRE_ALL"] = "Complete ALL of:"
L["REQ_PRE_ANY"] = "Complete ONE of:"
L["REQ_EXCLUSIVE"] = "Must NOT have completed:"
L["REQ_SKILL"] = "Skill %s %d (you: %s)"
L["REQ_REP_MIN"] = "Reputation with %s at least %d (you: %s)"
L["REQ_REP_MAX"] = "Reputation with %s at most %d (you: %s)"
L["REQ_BREADCRUMB"] = "Optional breadcrumb leading to: %s"
L["NONE"] = "none"
L["UNKNOWN"] = "?"
L["CHAIN_CYCLE"] = "(cycle)"
L["CHAIN_TRUNCATED"] = "(...)"
L["CHAIN_NO_DATA"] = "(no data)"
L["CHAIN_SEEN"] = "(see above)"
L["PICK_ONE"] = "Type /qp id <ID> to see one of them."
L["SEARCH"] = "Search"
L["WINDOW_HINT"] = "Type a quest name. Click a quest to see its requirements, [+]/[-] to fold its chain."
L["TOOLTIP_ON"] = "Quest tooltip summary enabled."
L["TOOLTIP_OFF"] = "Quest tooltip summary disabled."
L["MINIMAP_TOOLTIP"] = "Click: open/close the window.\nDrag: move this button."
L["MINIMAP_ON"] = "Minimap button shown."
L["MINIMAP_OFF"] = "Minimap button hidden. Type /qp minimap to show it again."
