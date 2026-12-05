local _, ns = ...

--[[
Idiomas del addon. Cada fichero de Locales/ rellena su propia tabla en ns.Translations[código] (y sus nombres de
facción de respaldo en ns.FactionNamesByLang[código]); ns.L es la tabla que usan todos los módulos y
ns:ApplyLanguage la rellena: primero enUS (la base: cualquier clave que falte en otro idioma cae aquí) y encima
el idioma elegido. Se aplica en ADDON_LOADED, en cuanto se conoce QuestPrereqDB.language
("auto" = el del juego; "enUS"; "esES"). Cambiarlo pide /reload: los textos de los marcos ya creados no se rehacen.
Si se pide una clave inexistente, se devuelve la propia clave (así se ve rápido qué falta).
Ojo: ns.locale es el idioma del CLIENTE (el de los datos del juego y de QuestieDB: nombres de misiones, zonas,
NPC); ns.language es el de los textos del addon. Pueden ser distintos.
]]
local L = setmetatable({}, {
    __index = function(_, key) return key end,
})
ns.L = L
-- Idioma del cliente (lo usan Data/Overrides.lua y ns:ApplyLanguage). GetLocale verificada en warcraft.wiki.gg
-- (puede devolver enUS, esES, esMX, frFR, deDE...; enGB da enUS).
ns.locale = GetLocale and GetLocale() or "enUS"
ns.Translations = {}
ns.FactionNamesByLang = {}
-- Opciones del ajuste de idioma, en el orden en que se muestran.
ns.LANGUAGES = { "auto", "enUS", "esES" }
-- Nombre de cada idioma escrito en ese idioma (no se traduce: así se reconoce siempre).
ns.LANGUAGE_NAMES = { enUS = "English", esES = "Español" }

--- Idioma de los textos para la opción `choice` con el cliente en `gameLocale`: el elegido si es uno de los
--- que hay; si no ("auto"), el del juego si lo hay (esES y esMX → esES) y si no, inglés.
function ns.ResolveLanguage(choice, gameLocale)
    if choice ~= "auto" and ns.LANGUAGE_NAMES[choice] then return choice end
    if gameLocale == "esES" or gameLocale == "esMX" then return "esES" end
    return "enUS"
end

--- Rellena ns.L (y ns.FACTION_NAMES) con el idioma de la opción `choice`. @return el idioma aplicado.
function ns:ApplyLanguage(choice)
    local lang = ns.ResolveLanguage(choice, ns.locale)
    local out = ns.L   -- la tabla compartida (los módulos guardan su referencia: se rellena, no se cambia)
    for key in pairs(out) do out[key] = nil end
    for key, text in pairs(ns.Translations.enUS) do out[key] = text end
    if lang ~= "enUS" then
        for key, text in pairs(ns.Translations[lang] or {}) do out[key] = text end
    end
    ns.FACTION_NAMES = ns.FactionNamesByLang[lang] or ns.FactionNamesByLang.enUS
    ns.language = lang
    return lang
end

-- Textos en inglés (la base)
L = {}
ns.Translations.enUS = L

L["ADDON_LOADED"] = "loaded. Type /qp <quest name>."
L["USAGE"] = "Usage: /qp (window) | /qp <quest name> | /qp id <questID> | /qp plan <quest name or ID>"
    .. " | /qp track [name or ID] | /qp untrack [name or ID] | /qp tracker"
    .. " | /qp waymode [tomtom|game] | /qp language [auto|en|es] | /qp options | /qp way [name or ID] | /qp mapcheck"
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
L["PLAN_BLOCKERS"] = "Blocking you (not quests):"
L["PLAN_MISSING"] = "%d to go"
L["PLAN_IMPOSSIBLE"] = "This character can't do it (race, class or faction)."
L["PLAN_NEXT"] = "<< next"
L["PLAN_STEPS_ZONE"] = "By zone (keeping the prerequisite order):"
L["PLAN_ZONE_UNKNOWN"] = "Unknown zone"
L["PLAN_TRACKING"] = "Tracking this quest: %d/%d steps done"
L["FILTER_ALL"] = "All"
L["FILTER_AVAILABLE"] = "Available or in progress"
L["FILTER_BLOCKED"] = "Not available yet"
L["FILTER_DONE"] = "Completed"
L["FILTER_EMPTY"] = "No results with this filter."
L["HOME_TITLE"] = "Home"
L["HOME_TRACKED"] = "Tracking"
L["HOME_RECENT"] = "Recently viewed"
L["HOME_TIPS"] = "Tips"
L["HOME_TIP_SEARCH"] = "Type part of a quest, zone, class, quest NPC or item name on the left. The chips filter the results by status."
L["HOME_TIP_KEYS"] = "In the search box: up and down arrows move through the results, Enter opens the selected one."
L["HOME_TIP_TREE"] = "In the Tree: click a box to select it (its path lights up), right-click to see its details."
L["HOME_TIP_CHAT"] = "Click a quest link in chat to see what it needs, or type /qp <name>."
L["REQS_PROGRESS"] = "%d of %d requirements met"
L["PLAN_PROGRESS"] = "%d of %d steps done"
L["PLAN_TRACK"] = "Track"
L["PLAN_UNTRACK"] = "Stop tracking"
L["PLAN_BY_ZONE"] = "Group by zone"
L["PLAN_BY_ORDER"] = "Suggested order"
L["TRACK_STARTED"] = "Tracking %s. Progress is shown in the tracker panel (/qp tracker)."
L["TRACK_STOPPED"] = "Stopped tracking %s."
L["TRACK_NONE"] = "You aren't tracking any quest. Use /qp track <name or ID>."
L["TRACK_STATUS"] = "Tracking %s: %d/%d steps done."
L["TRACK_NEXT"] = "Next: %s"
L["TRACK_READY"] = "You can now accept %s!"
L["TRACK_TARGET_DONE"] = "Goal completed: %s! Tracking finished."
L["TRACK_BLOCKED"] = "%s is no longer possible (exclusive quest completed). Tracking finished."
L["WAY_SET"] = "Map pin set: %s."
L["WAY_SET_TOMTOM"] = "TomTom waypoint: %s."
L["WAY_ROUTE"] = "TomTom: %d waypoints on the route; the arrow points to %s."
L["WAY_NONE"] = "Can't set a waypoint: %s."
L["WAY_WHY_nozone"] = "the zone is unknown"
L["WAY_WHY_nocoords"] = "it's in an instance or has no coordinates"
L["WAY_WHY_nomap"] = "that zone has no map"
L["WAY_WHY_noapi"] = "the game doesn't allow map pins here"
L["WAY_WHY_combat"] = "you are in combat"
L["WAY_CLICK"] = "Click: set waypoint"
L["WAY_BUTTON"] = "Waypoint here (TomTom or the game pin; for items, where they drop)"
L["MAPCHECK"] = "Game maps: %d. "
    .. "Quest givers with coordinates: %d; with a map: %d (%d%%). In instances or without coordinates: %d. Zones without a map (affected):"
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
L["TREE_HINT"] = "Drag to move. Ctrl+wheel: zoom. Click: select (the tabs show it); right-click: details."
L["TREE_PENDING"] = "Not completed yet."
L["TREE_CLICK"] = "Click: select it (Requirements, What's missing and Details show it)"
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
ns.FactionNamesByLang.enUS = {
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
L["LEGEND_TITLE"] = "Colors"
L["LEGEND_DONE"] = "Completed"
L["LEGEND_IN_LOG"] = "In your quest log"
L["LEGEND_AVAIL"] = "Can be accepted"
L["LEGEND_PENDING"] = "Not available yet"
L["LEGEND_UNKNOWN"] = "Unknown"
L["LEGEND_ANY"] = "ONE OF (any one)"
L["LEGEND_SELECTED"] = "Selected"
L["TREE_FIT"] = "Fit to panel"
L["TREE_CENTER"] = "Center the tree"
L["CARD_FROM"] = "from %d"
L["CARD_PENDING"] = "%d prerequisites left"
L["LIST_CARDS"] = "Cards"
L["LIST_COMPACT"] = "List"

-- Ventana: barra de título, buscador y cabecera de la misión
L["CLOSE"] = "Close"
L["BACK"] = "Back"
L["SEARCH_PLACEHOLDER"] = "Search quest, zone, NPC or item"
L["SEARCH_CLEAR"] = "Clear search"
L["HEADER_LEVEL"] = "Level %d"
L["HEADER_DONE"] = "Completed"
L["HEADER_IN_LOG"] = "In your quest log"
L["HEADER_AVAILABLE"] = "You can accept it"
L["HEADER_MISSING_ONE"] = "1 requirement missing"
L["HEADER_MISSING"] = "%d requirements missing"
L["HEADER_UNKNOWN"] = "Can't check everything"
L["HEADER_WAYPOINT"] = "Waypoint"
L["HEADER_WAYPOINT_TIP"] = "Marks the quest giver on the map."
L["HEADER_WOWHEAD_TIP"] = "Shows the quest's Wowhead link to copy."

-- Seguimiento: varias misiones y panel en pantalla (UI/Tracker.lua)
L["TRACK_STOPPED_ALL"] = "Stopped tracking all quests."
L["TRACK_ALREADY"] = "Already tracking %s."
L["TRACK_NOT_TRACKED"] = "You aren't tracking %s."
L["TRACK_MAX"] = "You can track up to %d quests. Stop tracking one first."
L["TRACKER_TITLE"] = "Tracking (%d)"
L["TRACKER_NEXT"] = "Next: %s"
L["TRACKER_READY"] = "You can accept it now!"
L["TRACKER_TURN_IN"] = "Turn in to: %s"
L["TRACKER_TITLE_HINT"] = "Click: open in QuestPrereq. Right-click: stop tracking."
L["TRACKER_COLLAPSE"] = "Collapse / expand"
L["TRACKER_CLOSE"] = "Hide the panel (/qp tracker to show it again)"
L["TRACKER_HIDDEN"] = "Tracker panel hidden. /qp tracker to show it."

-- Opciones (UI/Options.lua) y tipo de waypoint
L["OPTIONS_USE_TOMTOM"] = "Use TomTom for waypoints"
L["OPTIONS_USE_TOMTOM_TIP"] = "On: TomTom arrow (and the whole route of a tracked quest). Off: the game's own map pin."
    .. " If TomTom isn't installed, the game's pin is always used."
L["OPTIONS_SCALE"] = "Window scale"
L["OPTIONS_SCALE_TIP"] = "Size of the main QuestPrereq window (1 = normal)."
L["OPTIONS_FONT_SIZE"] = "Text size"
L["OPTIONS_FONT_SIZE_TIP"] = "Points added to (or taken from) the text of the window and the tracker panel (0 = normal)."
L["OPTIONS_TRACKER_SCALE"] = "Tracker panel scale"
L["OPTIONS_TRACKER_SCALE_TIP"] = "Size of the on-screen tracker panel (1 = normal)."
L["OPTIONS_TRACKER_ALPHA"] = "Tracker background opacity"
L["OPTIONS_TRACKER_ALPHA_TIP"] = "0 = transparent background (text only), 1 = solid."
L["OPTIONS_BUTTON"] = "Options"
L["OPTIONS_BUTTON_TIP"] = "Language, waypoints, window and tracker scale, tracker opacity."
L["OPTIONS_GAME_PAGE"] = "Open in the game's options"
L["OPTIONS_TOMTOM_MISSING"] = "|cff999999(not installed)|r"
L["OPTIONS_UNAVAILABLE"] = "The options panel isn't available. Use /qp waymode [tomtom|game]."
L["WAYMODE_TOMTOM"] = "Waypoints: TomTom."
L["WAYMODE_TOMTOM_MISSING"] = "Waypoints: TomTom (not installed: using the game's map pin)."
L["WAYMODE_GAME"] = "Waypoints: the game's map pin."

-- Idioma (Locales/enUS.lua: ns:ApplyLanguage; Core.lua: ns:SetLanguage)
L["OPTIONS_LANGUAGE"] = "Language"
L["OPTIONS_LANGUAGE_TIP"] = "Language of QuestPrereq's texts. Game: the same as the game (English if it isn't"
    .. " English or Spanish). Quest, zone and NPC names always come in the game's language. Needs /reload."
L["OPTIONS_RELOAD"] = "Reload interface to apply"
L["LANGUAGE_AUTO"] = "Game (%s)"
L["LANGUAGE_CURRENT"] = "Language: %s. Change it with /qp language auto|en|es."
L["LANGUAGE_RELOAD"] = "Language: %s. Type /reload (or use the button in the options menu) to apply it."
L["LANGUAGE_UNKNOWN"] = "Unknown language. Use /qp language auto|en|es."

-- Registro de misiones del juego (UI/QuestLogButton.lua)
L["QUESTLOG_BUTTON"] = "Chain"
L["QUESTLOG_STEP"] = "Step %d of %d up to this quest"
L["QUESTLOG_FIRST"] = "No previous quests"
L["QUESTLOG_LAST"] = "Last quest of the chain"
L["QUESTLOG_AFTER"] = "%s more quests come after it"
L["QUESTLOG_HINT"] = "Click: open its chain in the Tree"

-- Búsqueda por PNJ que da o recoge la misión y por objeto (recompensa, lo pide, la empieza)
L["VIA_NPC_STARTER"] = "%s (quest giver)"
L["VIA_NPC_ENDER"] = "%s (turn-in)"
L["VIA_NPC_BOTH"] = "%s (giver and turn-in)"
L["VIA_ITEM_REWARD"] = "%s (reward)"
L["VIA_ITEM_NEEDED"] = "%s (required)"
L["VIA_ITEM_STARTS"] = "%s (starts it)"

-- Hasta ADDON_LOADED (ahí se aplica el idioma elegido), los textos van en el idioma del juego.
ns:ApplyLanguage("auto")
