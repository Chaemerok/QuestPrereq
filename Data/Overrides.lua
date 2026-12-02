local _, ns = ...

--[[
Correcciones propias que se aplican ENCIMA de cualquier proveedor (QuestieDB o Static),
para datos que la fuente tiene mal o desactualizados respecto a WoW Forever.

Solo datos verificados en el juego y escritos por nosotros (nada copiado de QuestieDB).
Cada corrección debería tener su issue abierto en la fuente: cuando lo arreglen, se borra aquí.

Campos admitidos por misión:
  addRaces = { raceId, ... }       -- razas que Forever permite y la fuente no incluye.
                                   -- Si la misión no tiene requisito de raza, no se toca.
  names    = { [locale] = "..." }  -- nombre correcto en ese idioma (GetLocale()).

Lua puro: el idioma lo recibe como argumento.
]]

local Overrides = {}
ns.Overrides = Overrides

Overrides.fixes = {
    -- "Vudú" (misión de chamán): la fuente solo tiene razas de la Horda (+ Skyborne 96),
    -- pero en Forever los enanos pueden ser chamanes. Verificado 2026-12-01 con un enano
    -- chamán que tiene la misión aceptada. Pendiente: otras razas de la Alianza que sean chamán.
    [8413] = { addRaces = { 3 } },
    -- Errata en la traducción de la fuente: "ominar los elementos". Verificado 2026-12-01.
    [8411] = { names = { esES = "Dominar los elementos" } },
}

--- Zonas de QuestieDB (AreaId) que C_Map.GetAreaInfo no nombra y por eso no se resuelven por nombre
--- (Logic/Waypoint.lua). Son IDs propios de QuestieDB (Enum.zoneIDs), no áreas del juego.
--- Verificado 2026-12-02 en el juego (/qp mapcheck y Enum.zoneIDs); UiMapID de docs/TomTom.md.
Overrides.areaMaps = {
    [10074] = 1415, -- EASTERN_KINGDOMS → Reinos del Este (continente)
    [10089] = 947,  -- AZEROTH → Azeroth (mapa del mundo)
}

--- UiMapID fijado a mano para una zona de QuestieDB, o nil.
function Overrides.MapForArea(areaId)
    return areaId and Overrides.areaMaps[areaId] or nil
end

--- Nombre corregido de una misión, o el original si no hay corrección.
function Overrides.Name(id, name, locale)
    local fix = Overrides.fixes[id]
    local fixed = fix and fix.names and fix.names[locale]
    return fixed or name
end

--- Devuelve el quest corregido (copia superficial) o el mismo si no hay corrección.
--- Nunca modifica la tabla del proveedor.
function Overrides.Apply(quest, locale)
    if not quest then return nil end
    local fix = Overrides.fixes[quest.id]
    if not fix then return quest end

    local q = {}
    for k, v in pairs(quest) do q[k] = v end

    if fix.addRaces and q.races then
        local races = {}
        for raceId, allowed in pairs(q.races) do races[raceId] = allowed end
        for _, raceId in ipairs(fix.addRaces) do races[raceId] = true end
        q.races = races
    end
    q.name = Overrides.Name(quest.id, q.name, locale)
    return q
end
