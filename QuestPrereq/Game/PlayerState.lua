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

