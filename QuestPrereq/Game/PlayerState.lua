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
    -- TODO(verificar-api): C_QuestLog.GetLogIndexForQuestID en Forever
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
        return C_QuestLog.GetLogIndexForQuestID(questId) ~= nil
    end
    return nil
end

--- Nivel de habilidad de una profesión por su skillLine ID (p.ej. 164 = Herrería).
--- Devuelve 0 si no la tiene, nil si no se puede determinar.
function PlayerState.GetSkill(skillLineId)
    -- TODO(verificar-api): en Forever, ¿GetProfessions incluye Primeros Auxilios y otras secundarias?
    if not GetProfessions then return nil end
    local profs = { GetProfessions() } -- prof1, prof2, archaeology, fishing, cooking (pueden ser nil)
    for i = 1, 5 do
        local index = profs[i]
        if index then
            local _, _, rank, _, _, _, skillLine = GetProfessionInfo(index)
            if skillLine == skillLineId then return rank end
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
    -- TODO(verificar-api): confirmar que currentStanding usa la misma escala que requiredMinRep de Questie
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local data = C_Reputation.GetFactionDataByID(factionId)
        if data then return data.currentStanding end
    end
    return nil
end

function PlayerState.GetFactionName(factionId)
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local data = C_Reputation.GetFactionDataByID(factionId)
        if data and data.name then return data.name end
    end
    return "#" .. tostring(factionId)
end
