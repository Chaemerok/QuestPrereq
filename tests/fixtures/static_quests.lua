-- Misiones FICTICIAS (IDs 900001+) para los tests de carga del addon (tests/mocks/wow.lua las mete en
-- ns.StaticQuests al cargar Data/StaticQuests.lua). No van en el addon publicado.
return {
    [900001] = {
        id = 900001, name = "Ejemplo: El comienzo", level = 1, minLevel = 1,
    },
    [900002] = {
        id = 900002, name = "Ejemplo: Segunda parte", level = 5, minLevel = 4,
        preAll = { 900001 },
    },
    [900003] = {
        id = 900003, name = "Ejemplo: Camino del guerrero", level = 10, minLevel = 10,
        classes = 1, -- bit de Guerrero (classId 1)
        preAny = { 900002 },
    },
    [900004] = {
        id = 900004, name = "Ejemplo: El otro camino", level = 10, minLevel = 10,
        preAll = { 900002 },
        exclusiveTo = { 900003 },
    },
}
