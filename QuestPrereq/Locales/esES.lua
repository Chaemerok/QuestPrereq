local _, ns = ...

-- esES y esMX comparten traducción.
local locale = GetLocale and GetLocale()
if locale ~= "esES" and locale ~= "esMX" then return end

local L = ns.L

L["ADDON_LOADED"] = "cargado. Escribe /qp <nombre de misión>."
L["USAGE"] = "Uso: /qp (ventana) | /qp <nombre de misión> | /qp id <questID> | /qp tooltip | /qp minimap | /qp debug"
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
