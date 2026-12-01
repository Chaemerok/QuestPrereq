local _, ns = ...

-- esES y esMX comparten traducción.
local locale = GetLocale and GetLocale()
if locale ~= "esES" and locale ~= "esMX" then return end

local L = ns.L

L["ADDON_LOADED"] = "cargado. Escribe /qp <nombre de misión>."
L["USAGE"] = "Uso: /qp (ventana) | /qp <nombre de misión> | /qp id <questID> | /qp plan <nombre o ID>"
    .. " | /qp wowhead <nombre o ID>"
    .. " | /qp all | /qp tooltip | /qp minimap | /qp debug"
L["NO_PROVIDER"] = "No hay base de datos de misiones. Instala el addon QuestieDB para tener datos completos."
L["QUESTIEDB_OUTDATED"] = "Tu versión de QuestieDB es demasiado antigua para QuestPrereq. Actualiza QuestieDB."
L["NOT_FOUND"] = "No se ha encontrado ninguna misión que coincida con \"%s\"."
L["MULTIPLE_FOUND"] = "%d misiones coinciden con \"%s\". Mostrando las %d primeras:"
L["IN_COMBAT"] = "No disponible en combate."
L["DEBUG_ON"] = "Depuración activada."
L["DEBUG_OFF"] = "Depuración desactivada."

L["HEADER"] = "Requisitos de %s"
L["CAN_ACCEPT"] = "Puedes aceptar esta misión."
L["CANNOT_ACCEPT"] = "Todavía no puedes aceptar esta misión."
L["UNKNOWN_RESULT"] = "Algunos requisitos no se han podido comprobar."
L["ALREADY_DONE"] = "Ya has completado esta misión."
L["IN_LOG"] = "Ya tienes esta misión en el registro."
L["IN_LOG_DATA_WARNING"] = "Los requisitos marcados con [X] probablemente están mal en la base de datos."

L["REQ_LEVEL"] = "Nivel %d (tú: %d)"
L["REQ_RACE"] = "Raza permitida"
L["REQ_CLASS"] = "Clase permitida"
L["REQ_FACTION"] = "Facción: %s"
L["REQ_PRE_ALL"] = "Completar TODAS:"
L["REQ_PRE_ANY"] = "Completar UNA de:"
L["REQ_EXCLUSIVE"] = "NO haber completado:"
L["REQ_SKILL"] = "Habilidad %s %d (tú: %s)"
L["REQ_REP_MIN"] = "Reputación con %s al menos %d (tú: %s)"
L["REQ_REP_MAX"] = "Reputación con %s como máximo %d (tú: %s)"
L["REQ_BREADCRUMB"] = "Misión opcional que lleva a: %s"
L["NONE"] = "ninguna"
L["UNKNOWN"] = "?"
L["CHAIN_CYCLE"] = "(ciclo)"
L["CHAIN_TRUNCATED"] = "(...)"
L["CHAIN_NO_DATA"] = "(sin datos)"
L["CHAIN_SEEN"] = "(ver arriba)"
L["PICK_ONE"] = "Escribe /qp id <ID> para ver una de ellas."
L["SEARCH"] = "Buscar"
L["WINDOW_HINT"] = "Escribe el nombre de una misión. Clic en una misión para ver sus requisitos, [+]/[-] para plegar su cadena."
L["TOOLTIP_ON"] = "Resumen en el tooltip de misiones activado."
L["TOOLTIP_OFF"] = "Resumen en el tooltip de misiones desactivado."
L["MINIMAP_TOOLTIP"] = "Clic: abrir/cerrar la ventana.\nArrastrar: mover este botón."
L["MINIMAP_ON"] = "Botón del minimapa visible."
L["MINIMAP_OFF"] = "Botón del minimapa oculto. Escribe /qp minimap para volver a mostrarlo."
L["PLAN_TITLE"] = "Qué te falta para %s"
L["PLAN_STEPS"] = "Orden sugerido:"
L["PLAN_LEVEL"] = "nivel %d"
L["PLAN_CHOICE"] = "una de %d opciones"
L["PLAN_IN_LOG"] = "en curso"
L["PLAN_ALSO"] = "Además necesitas:"
L["PLAN_BLOCKED"] = "Ya no es posible: completaste una misión excluyente."
L["PLAN_UNKNOWN"] = "Algunos pasos no tienen datos: el orden puede estar incompleto."
L["PLAN_BUTTON"] = "¿Qué falta?"
L["COPY_HINT"] = "Pulsa Ctrl+C para copiar el enlace y luego Escape."
L["STARTED_BY"] = "Se consigue de:"
L["STARTER_MORE"] = "(+%d más)"
L["STARTER_ITEM"] = "Objeto: %s"
L["STARTER_OBJECT"] = "%s (objeto)"
L["TAB_REQS"] = "Requisitos"
L["TAB_TREE"] = "Árbol"
L["TREE_ANY"] = "UNA DE"
L["TREE_HINT"] = "Arrastra para moverte. Ctrl+rueda: zoom. Clic en una misión para abrirla."
L["TREE_PENDING"] = "Todavía sin completar."
L["TREE_CLICK"] = "Clic: ver esta misión"
L["RIGHT_HINT"] = "Elige una misión de la lista de la izquierda."
L["HIDDEN_COUNT"] = "%d más ocultas (otra raza o clase). /qp all las muestra."
L["UNAVAILABLE_SHOWN"] = "Mostrando misiones de otras razas y clases."
L["UNAVAILABLE_HIDDEN"] = "Ocultando misiones de otras razas y clases."
L["SHOW_UNAVAILABLE"] = "Mostrar de otra raza/clase (%d)"
L["HIDE_UNAVAILABLE"] = "Ocultar de otra raza/clase"
L["TREE_ROUTE_ON"] = "Ver el árbol completo"
L["TREE_ROUTE_OFF"] = "Solo ruta sugerida"
L["TREE_VARIANTS_SHOW"] = "Ver otras variantes (%d)"
L["TREE_VARIANTS_HIDE"] = "Ocultar variantes imposibles"
L["TREE_VARIANTS_COUNT"] = "%d variantes con este nombre (por clase o raza)."
L["TREE_NONE_ALLOWED"] = "Ninguna es para tu raza o clase."
L["FACTION_UNKNOWN"] = "facción %d"

ns.FACTION_NAMES = {
    [21] = "Bahía del Botín", [47] = "Forjaz", [54] = "Exiliados de Gnomeregan", [59] = "Hermandad del Torio",
    [67] = "Horda", [68] = "Entrañas", [69] = "Darnassus", [70] = "Sindicato", [72] = "Ventormenta",
    [76] = "Orgrimmar", [81] = "Cima del Trueno", [87] = "Bucaneros Velasangre",
    [92] = "Centauros del clan Gelkis", [93] = "Centauros del clan Magram", [169] = "Cártel Bonvapor",
    [270] = "Tribu Zandalar", [349] = "Ravenholdt", [369] = "Gadgetzan", [469] = "Alianza", [470] = "Trinquete",
    [509] = "Liga de Arathor", [510] = "Los Rapiñadores", [529] = "Alba Argenta", [530] = "Trols Lanza Negra",
    [576] = "Bastión Fauces de Madera", [577] = "Vista Eterna", [589] = "Instructores de Sableinvernales",
    [609] = "Círculo Cenarion", [729] = "Clan Lobo Gélido", [730] = "Guardia Pico Tormenta",
    [749] = "Srs. del Agua de Hydraxis", [809] = "Shen'dralar", [889] = "Escoltas Grito de Guerra",
    [890] = "Centinelas Ala de Plata", [909] = "Feria de la Luna Negra", [910] = "Linaje de Nozdormu",
}
L["TREE_FIT"] = "Ajustar al panel"
L["CARD_FROM"] = "desde %d"
L["CARD_PENDING"] = "%d previas"
L["LIST_CARDS"] = "Tarjetas"
L["LIST_COMPACT"] = "Lista"
