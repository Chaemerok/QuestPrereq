local _, ns = ...

--[[
ÚNICO punto de contacto con la API del juego para datos del personaje.
Logic/Requirements.lua recibe este objeto; en los tests se sustituye por un mock
con las mismas funciones.

Convención de retorno: nil = "no se puede saber" (se muestra como ❔), nunca inventar un valor.
]]

local PlayerState = {}
ns.PlayerState = PlayerState

function PlayerState.GetLevel()
    return UnitLevel("player")
end

function PlayerState.GetRaceId()
    -- UnitRace devuelve: raceName, raceFile, raceID
    return select(3, UnitRace("player"))
end

function PlayerState.GetClassId()
    -- UnitClass devuelve: className, classFile, classID
    return select(3, UnitClass("player"))
end

function PlayerState.GetFaction()
    return (UnitFactionGroup("player")) -- "Alliance" | "Horde" | "Neutral"
end

--- Clave del personaje ("Nombre-Reino") para guardar datos por personaje dentro de QuestPrereqDB
--- (así no hace falta otro global de SavedVariablesPerCharacter). UnitName y GetRealmName verificadas
--- en warcraft.wiki.gg (mainline). nil si el nombre aún no está disponible.
function PlayerState.GetCharacterKey()
    local name = UnitName and UnitName("player")
    if not name or name == "" then return nil end
    local realm = GetRealmName and GetRealmName()
    return name .. "-" .. (realm or "?")
end

function PlayerState.IsQuestCompleted(questId)
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        return C_QuestLog.IsQuestFlaggedCompleted(questId) and true or false
    end
    return nil
end

function PlayerState.IsQuestInLog(questId)
    -- Verificado (warcraft.wiki.gg): devuelve number? → nil si la misión no está en el registro.
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
        return C_QuestLog.GetLogIndexForQuestID(questId) ~= nil
    end
    return nil
end

--- Nivel de habilidad de una profesión por su skillLine ID (p.ej. 164 = Herrería).
--- Devuelve 0 si no la tiene, nil si no se puede determinar.
function PlayerState.GetSkill(skillLineId)
    if not GetProfessions then return nil end
    -- Verificado: prof1, prof2, archaeology, fishing, cooking (índices o nil).
    -- En Forever (verificado en el juego, 1.60.1) el 3.er hueco es Primeros Auxilios (skillLine 129),
    -- así que se recorren los 5 y se identifica cada uno por su skillLine, nunca por la posición.
    local profs = { GetProfessions() }
    for i = 1, 5 do
        local index = profs[i]
        if index then
            -- Verificado: retorno 3 = skillLevel, retorno 7 = skillLine
            local _, _, skillLevel, _, _, _, skillLine = GetProfessionInfo(index)
            if skillLine == skillLineId then return skillLevel end
        end
    end
    return 0
end

function PlayerState.GetSkillName(skillLineId)
    if not GetProfessions then return tostring(skillLineId) end
    local profs = { GetProfessions() }
    for i = 1, 5 do
        local index = profs[i]
        if index then
            local name, _, _, _, _, _, skillLine = GetProfessionInfo(index)
            if skillLine == skillLineId then return name end
        end
    end
    return "#" .. tostring(skillLineId)
end

--- Reputación "en bruto" (mismo sistema que usa Questie: neutral = 0, amistoso = 3000...).
function PlayerState.GetReputation(factionId)
    -- C_Reputation.GetFactionDataByID existe en mainline (11.0.0+) y devuelve FactionData? con currentStanding.
    -- Verificado en el juego (Forever 1.60.1): currentStanding es el valor bruto acumulado, misma escala
    -- que requiredMinRep de QuestieDB (Venerado: reaction=7, umbral 21000, siguiente 42000).
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local data = C_Reputation.GetFactionDataByID(factionId)
        if data then return data.currentStanding end
    end
    return nil
end

function PlayerState.GetFactionName(factionId)
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local data = C_Reputation.GetFactionDataByID(factionId)
        if data and data.name and data.name ~= "" then return data.name end
    end
    -- facción aún no descubierta: el juego no la nombra → nombre de respaldo (Locales)
    local fallback = ns.FACTION_NAMES and ns.FACTION_NAMES[factionId]
    if fallback then return fallback end
    return ns.L["FACTION_UNKNOWN"]:format(factionId)
end

--- Nombre de una zona por su AreaId (el que usa QuestieDB en spawns/zoneID), en el idioma del cliente.
--- C_Map.GetAreaInfo(areaID) -> name verificada en warcraft.wiki.gg (12.x). La wiki no dice qué devuelve
--- con un ID desconocido: se trata cualquier cosa que no sea un texto no vacío como "no se sabe".
function PlayerState.GetZoneName(areaId)
    if not (areaId and C_Map and C_Map.GetAreaInfo) then return nil end
    local ok, name = pcall(C_Map.GetAreaInfo, areaId)
    if ok and type(name) == "string" and name ~= "" then return name end
    return nil
end

--- Nombres de una clase para buscar: { nombre local, token en inglés } (p.ej. { "Chamán", "SHAMAN" }).
--- GetClassInfo(classID) -> className, classFile, classID verificada en warcraft.wiki.gg (12.x);
--- la wiki avisa de que en clientes tipo Classic puede devolver nil para clases que no existen.
function PlayerState.GetClassNames(classId)
    if not GetClassInfo then return nil end
    local ok, name, file = pcall(GetClassInfo, classId)
    if not ok or type(name) ~= "string" or name == "" then return nil end
    local names = { name }
    if type(file) == "string" and file ~= "" then names[2] = file end
    return names
end

--- Color de dificultad de un nivel de misión respecto al jugador, como "ffrrggbb" (gris…rojo).
--- GetQuestDifficultyColor(level) -> {r, g, b} verificada en warcraft.wiki.gg (FrameXML).
function PlayerState.GetDifficultyColor(level)
    if not (level and GetQuestDifficultyColor) then return nil end
    local ok, c = pcall(GetQuestDifficultyColor, level)
    if not ok or type(c) ~= "table" or not c.r then return nil end
    return ("ff%02x%02x%02x"):format(c.r * 255, c.g * 255, c.b * 255)
end

--- Nombre local de una clase con el color de la clase (C_ClassColor.GetClassColor y
--- ColorMixin:WrapTextInColorCode verificadas en warcraft.wiki.gg).
function PlayerState.GetClassLabel(classId)
    local names = PlayerState.GetClassNames(classId)
    if not names then return nil end
    local color = names[2] and C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(names[2])
    if color and color.WrapTextInColorCode then return color:WrapTextInColorCode(names[1]) end
    return names[1]
end


---------------------------------------------------------------------------
-- Ficha de misión: progreso y recompensas (API del juego; la ficha la arma UI/Output.lua)
---------------------------------------------------------------------------
--- Pide al servidor los datos de una misión. Llega QUEST_DATA_LOAD_RESULT(questID, success).
--- C_QuestLog.RequestLoadQuestByID verificada en warcraft.wiki.gg (8.2.5+).
function PlayerState.RequestQuestData(questId)
    if C_QuestLog and C_QuestLog.RequestLoadQuestByID then pcall(C_QuestLog.RequestLoadQuestByID, questId) end
end

--- Pide los datos de un objeto (nombre/icono sin caché). Llega ITEM_DATA_LOAD_RESULT(itemID, success).
--- C_Item.RequestLoadItemDataByID verificada en warcraft.wiki.gg (8.0.1+).
function PlayerState.RequestItemData(itemId)
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemId) end
end

--- Progreso de una misión del registro: { {text, finished}, ... } o nil.
--- C_QuestLog.GetQuestObjectives verificada: SOLO misiones del registro; sin caché puede volver vacía.
function PlayerState.GetQuestProgress(questId)
    if not (PlayerState.IsQuestInLog(questId) and C_QuestLog.GetQuestObjectives) then return nil end
    local ok, list = pcall(C_QuestLog.GetQuestObjectives, questId)
    if not ok or type(list) ~= "table" or not list[1] then return nil end
    local out = {}
    for _, o in ipairs(list) do
        if type(o) == "table" and type(o.text) == "string" and o.text ~= "" then
            out[#out + 1] = { text = o.text, finished = o.finished == true }
        end
    end
    if out[1] then return out end
    return nil
end

local function itemList(countFn, infoFn, questId, countArg)
    if not (countFn and infoFn) then return nil end
    local ok, n = pcall(countFn, questId, countArg)
    if not ok or type(n) ~= "number" or n < 1 then return nil end
    local out = {}
    for i = 1, n do
        -- (nombre, icono, cantidad, calidad, utilizable, itemID): mismo orden en las dos funciones
        local okInfo, name, texture, count, quality, _, itemId = pcall(infoFn, i, questId)
        if okInfo and (itemId or name) then
            out[#out + 1] = { id = itemId, name = name, texture = texture, count = count, quality = quality }
        else
            -- el juego dice cuántos hay pero aún no ha mandado sus datos
            out[#out + 1] = { pending = true }
        end
    end
    return out
end

--- Recompensas que da el juego: { xp, money, items = {...}, choices = {...}, inLog, pending } (nil si no hay).
--- Un objeto sin datos todavía viene como { pending = true } y `pending` = true.
--- Verificadas en warcraft.wiki.gg: GetQuestLogRewardXP(questID), GetQuestLogRewardMoney([questID]),
--- GetNumQuestLogRewards / GetQuestLogRewardInfo(i[, questID]),
--- GetNumQuestLogChoices(questID[, incluirMonedas]) / GetQuestLogChoiceInfo(i[, questID]).
--- Comprobado en el juego (Forever, 2026-12-01) con misiones FUERA del registro, tras RequestQuestData:
--- XP y dinero sí (la wiki dice que el dinero da 0, pero 8995 dio 29850) y GetNumQuestLogRewards también
--- (89013 → 3). TODO(verificar-api): GetQuestLogRewardInfo/ChoiceInfo fuera del registro.
function PlayerState.GetQuestRewards(questId)
    local inLog = PlayerState.IsQuestInLog(questId)
    local r = { inLog = inLog }
    if GetQuestLogRewardXP then
        local ok, xp = pcall(GetQuestLogRewardXP, questId)
        if ok and type(xp) == "number" and xp > 0 then r.xp = xp end
    end
    if GetQuestLogRewardMoney then
        local ok, money = pcall(GetQuestLogRewardMoney, questId)
        if ok and type(money) == "number" and money > 0 then r.money = money end
    end
    r.items = itemList(GetNumQuestLogRewards, GetQuestLogRewardInfo, questId)
    r.choices = itemList(GetNumQuestLogChoices, GetQuestLogChoiceInfo, questId, false)
    for _, list in ipairs({ r.items or {}, r.choices or {} }) do
        for _, it in ipairs(list) do
            if it.pending then r.pending = true end
        end
    end
    return r
end

--- Icono (fileID) de un objeto. C_Item.GetItemInfoInstant verificada (warcraft.wiki.gg): no consulta al
--- servidor, siempre da datos de un objeto válido; el icono es el 5.º valor.
function PlayerState.GetItemIcon(itemId)
    if not (itemId and C_Item and C_Item.GetItemInfoInstant) then return nil end
    local ok, _, _, _, _, icon = pcall(C_Item.GetItemInfoInstant, itemId)
    if ok then return icon end
    return nil
end

--- Texto de dinero con iconos de monedas (C_CurrencyInfo.GetCoinTextureString, verificada; la global
--- GetCoinTextureString ya no existe en mainline). nil si no está: la UI usa Output.MoneyText.
function PlayerState.FormatMoney(copper)
    if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then
        local ok, s = pcall(C_CurrencyInfo.GetCoinTextureString, copper)
        if ok and type(s) == "string" then return s end
    end
    return nil
end

---------------------------------------------------------------------------
-- Mapas y waypoints (docs/TomTom.md)
---------------------------------------------------------------------------
-- En Forever hay mapas fuera de Azeroth (947), como la Isla de Zephras (2665), así que no basta con
-- C_Map.GetMapChildrenInfo: se prueban todos los IDs (lo mismo hace HereBeDragons, con 1..3000).
local MAP_SCAN_MAX = 5000
local mapList = nil

--- Todos los mapas del juego: { {mapID, name, mapType, parentMapID}, ... }. Se calcula una vez por sesión.
--- C_Map.GetMapInfo(uiMapID) verificada en warcraft.wiki.gg (8.0.1+, puede no devolver nada).
function PlayerState.GetAllMaps()
    if mapList then return mapList end
    mapList = {}
    if not (C_Map and C_Map.GetMapInfo) then return mapList end
    for id = 1, MAP_SCAN_MAX do
        local ok, info = pcall(C_Map.GetMapInfo, id)
        if ok and type(info) == "table" and info.name then
            mapList[#mapList + 1] = { mapID = id, name = info.name, mapType = info.mapType,
                                      parentMapID = info.parentMapID }
        end
    end
    return mapList
end

--- ¿Está cargado el TomTom real? (su README: los falsos solo tienen AddWaypoint).
function PlayerState.HasTomTom()
    return type(TomTom) == "table" and type(TomTom.AddWaypoint) == "function"
        and TomTom.IsCrazyArrowEmpty ~= nil
end

local tomtomUids = {}

--- Quita los waypoints de TomTom que puso este addon.
function PlayerState.ClearWaypoints()
    if PlayerState.HasTomTom() and TomTom.RemoveWaypoint then
        for _, uid in ipairs(tomtomUids) do pcall(TomTom.RemoveWaypoint, TomTom, uid) end
    end
    tomtomUids = {}
end

--- Pone waypoints. points = { {mapId, x, y (0–1), title}, ... }; la flecha va al primero.
--- Con TomTom (API de su README, v4.5.0): todos los puntos. Sin TomTom: chincheta del juego en el primero
--- (C_Map.SetUserWaypoint / UiMapPoint.CreateFromCoordinates / C_SuperTrack.SetSuperTrackedUserWaypoint,
--- verificadas; "AllowedWhenUntainted": nunca en combate).
--- useTomTom = false: siempre la chincheta del juego aunque TomTom esté instalado (opción del usuario).
--- @return "tomtom"|"native"|nil, nº de puntos puestos o motivo ("combat"|"nomap"|"noapi")
function PlayerState.SetWaypoints(points, useTomTom)
    if InCombatLockdown() then return nil, "combat" end
    if not (points and points[1]) then return nil, "nomap" end
    if useTomTom ~= false and PlayerState.HasTomTom() then
        PlayerState.ClearWaypoints()
        for i, p in ipairs(points) do
            -- una tabla de opciones nueva por waypoint: TomTom escribe en ella
            local ok, uid = pcall(TomTom.AddWaypoint, TomTom, p.mapId, p.x, p.y, {
                title = p.title, from = "QuestPrereq", persistent = false, silent = true, crazy = i == 1,
            })
            if ok and uid then tomtomUids[#tomtomUids + 1] = uid end
        end
        return "tomtom", #tomtomUids
    end
    if not (C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then
        return nil, "noapi"
    end
    PlayerState.ClearWaypoints()   -- los de TomTom que quedaran de antes de cambiar la opción
    local p = points[1]
    -- TODO(verificar-api): la wiki no dice el rango de x, y en UiMapPoint; se usa 0–1 (como GetMapInfoAtPosition
    -- y el enlace |Hworldmap|, que guarda x·10000). Comprobar en el juego que la chincheta cae en su sitio.
    if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(p.mapId) then return nil, "nomap" end
    local ok, set = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(p.mapId, p.x, p.y))
    if not (ok and set ~= false) then return nil, "nomap" end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
    end
    return "native", 1
end
