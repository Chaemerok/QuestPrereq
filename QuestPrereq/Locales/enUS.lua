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
L["USAGE"] = "Usage: /qp (window) | /qp <quest name> | /qp id <questID> | /qp plan <quest name or ID>"
    .. " | /qp wowhead <quest name or ID>"
    .. " | /qp all | /qp tooltip | /qp minimap | /qp debug"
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
L["PLAN_TITLE"] = "What you still need for %s"
L["PLAN_STEPS"] = "Suggested order:"
L["PLAN_LEVEL"] = "level %d"
L["PLAN_CHOICE"] = "one of %d options"
L["PLAN_IN_LOG"] = "in progress"
L["PLAN_ALSO"] = "Also needed:"
L["PLAN_BLOCKED"] = "Not possible any more: you completed a mutually exclusive quest."
L["PLAN_UNKNOWN"] = "Some steps have no data: the order may be incomplete."
L["PLAN_BUTTON"] = "Missing?"
L["COPY_HINT"] = "Press Ctrl+C to copy the link, then Escape."
L["STARTED_BY"] = "Starts at:"
L["STARTER_MORE"] = "(+%d more)"
L["STARTER_ITEM"] = "Item: %s"
L["STARTER_OBJECT"] = "%s (object)"
L["TAB_REQS"] = "Requirements"
L["TAB_TREE"] = "Tree"
L["TREE_ANY"] = "ONE OF"
L["TREE_HINT"] = "Drag to move (C: center). Ctrl+wheel: zoom. Click: open; right-click: details."
L["TREE_PENDING"] = "Not completed yet."
L["TREE_CLICK"] = "Click: see this quest"
L["RIGHT_HINT"] = "Pick a quest from the list on the left."
L["HIDDEN_COUNT"] = "%d more hidden (other race or class). /qp all shows them."
L["UNAVAILABLE_SHOWN"] = "Showing quests for other races and classes."
L["UNAVAILABLE_HIDDEN"] = "Hiding quests for other races and classes."
L["SHOW_UNAVAILABLE"] = "Show other race/class (%d)"
L["HIDE_UNAVAILABLE"] = "Hide other race/class"
L["TREE_ROUTE_ON"] = "Show whole tree"
L["TREE_ROUTE_OFF"] = "Suggested route only"
L["TREE_VARIANTS_SHOW"] = "Show other variants (%d)"
L["TREE_VARIANTS_HIDE"] = "Hide impossible variants"
L["TREE_VARIANTS_COUNT"] = "%d variants with this name (by class or race)."
L["TREE_NONE_ALLOWED"] = "None of them is for your race or class."
L["TAB_INFO"] = "Details"
L["DETAIL_OBJECTIVES"] = "Objectives"
L["DETAIL_REWARDS"] = "Rewards"
L["DETAIL_NO_OBJECTIVES"] = "No objective data."
L["DETAIL_XP"] = "Experience: %d"
L["DETAIL_MONEY"] = "Money: %s"
L["DETAIL_ITEMS"] = "You will receive:"
L["DETAIL_CHOICES"] = "Choose one:"
L["DETAIL_NO_REWARDS"] = "No rewards."
L["DETAIL_REWARDS_LOG_ONLY"] = "Outside your quest log the game does not always send the item rewards."
L["DETAIL_ITEM_LOADING"] = "Item %d (loading...)"
L["DETAIL_ITEMS_DB"] = "Items (from QuestieDB; you may have to choose one):"
L["DETAIL_ITEMS_DB_LOADING"] = "Looking up reward items in QuestieDB..."
L["DETAIL_WHERE"] = "Where"
L["DETAIL_ENDED_BY"] = "Turn in to:"
L["DETAIL_DROPPED_BY"] = "Dropped by: %s"
L["DETAIL_NO_DATA"] = "No data."
L["DETAIL_WOWHEAD"] = "Wowhead link"
L["DETAIL_CLOSE_HINT"] = "Right-click another box to see it; on the same box or X to close."
L["TREE_RIGHT_CLICK"] = "Right-click: details"
L["OBJ_NPC"] = "Creature"
L["OBJ_OBJECT"] = "Object"
L["OBJ_ITEM"] = "Item"
L["OBJ_REP"] = "Reputation"
L["OBJ_SPELL"] = "Use"
L["OBJ_EVENT"] = "Event"
L["MONEY_GOLD"] = "g"
L["MONEY_SILVER"] = "s"
L["MONEY_COPPER"] = "c"
L["FACTION_UNKNOWN"] = "faction %d"

-- Nombres de facción de respaldo: el juego (C_Reputation) no nombra las que el personaje aún no ha
-- descubierto. Escritos a mano (nombres del juego), no copiados de ninguna base de datos.
ns.FACTION_NAMES = {
    [21] = "Booty Bay", [47] = "Ironforge", [54] = "Gnomeregan Exiles", [59] = "Thorium Brotherhood",
    [67] = "Horde", [68] = "Undercity", [69] = "Darnassus", [70] = "Syndicate", [72] = "Stormwind",
    [76] = "Orgrimmar", [81] = "Thunder Bluff", [87] = "Bloodsail Buccaneers", [92] = "Gelkis Clan Centaur",
    [93] = "Magram Clan Centaur", [169] = "Steamwheedle Cartel", [270] = "Zandalar Tribe", [349] = "Ravenholdt",
    [369] = "Gadgetzan", [469] = "Alliance", [470] = "Ratchet", [509] = "The League of Arathor",
    [510] = "The Defilers", [529] = "Argent Dawn", [530] = "Darkspear Trolls", [576] = "Timbermaw Hold",
    [577] = "Everlook", [589] = "Wintersaber Trainers", [609] = "Cenarion Circle", [729] = "Frostwolf Clan",
    [730] = "Stormpike Guard", [749] = "Hydraxian Waterlords", [809] = "Shen'dralar",
    [889] = "Warsong Outriders", [890] = "Silverwing Sentinels", [909] = "Darkmoon Faire",
    [910] = "Brood of Nozdormu",
}
L["TREE_FIT"] = "Fit to panel"
L["TREE_CENTER"] = "Center the tree"
L["CARD_FROM"] = "from %d"
L["CARD_PENDING"] = "%d prerequisites left"
L["LIST_CARDS"] = "Cards"
L["LIST_COMPACT"] = "List"
