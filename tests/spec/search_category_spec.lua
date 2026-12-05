local H = require("tests.helpers")

-- Búsqueda por zona / mazmorra / banda / clase y por nombre en inglés (Search.Find con resolver).
describe("Search por categoría e idioma", function()
    local S
    -- provider:ForEachQuest llama fn(id, nombre, nivel, info) con info = { zoneId, classes, altName }
    local entries = {
        { 1, "Ribbly Llavenrosca", 53, { zoneId = 1584, altName = "Ribbly Screwspigot" } },
        { 2, "El Corazón de la Montaña", 55, { zoneId = 1584, altName = "The Heart of the Mountain" } },
        { 3, "El azote de la tormenta", 20, { classes = 64, altName = "The Stormcaller's Scourge" } }, -- chamán (classId 7)
        { 4, "Profundidades del bosque", 10, { zoneId = 12 } },
        { 5, "Llamada del agua", 20, { classes = 64 + 1, zoneId = 12 } },   -- chamán + guerrero
        { 6, "Misión de todos", 5, { classes = 2 ^ 11 - 1 } },              -- todas las clases: no es "de clase"
    }
    local provider = { name = "Fake" }
    function provider:ForEachQuest(fn)
        for _, e in ipairs(entries) do fn(e[1], e[2], e[3], e[4]) end
    end

    local zones = {
        [1584] = { "Profundidades de Roca Negra", "blackrock depths" },
        [12] = { "Bosque de Elwynn", "elwynn forest" },
    }
    local classes = { [1] = { "Guerrero", "WARRIOR" }, [7] = { "Chamán", "SHAMAN" } }
    local resolver = {
        ZoneNames = function(id) return zones[id] end,
        ClassNames = function(classId) return classes[classId] end,
        NumClasses = 11,
    }

    before_each(function()
        local ns = H.load({ "Logic/Search.lua" })
        S = ns.Search
        S.InvalidateIndex()
    end)

    local function ids(r)
        local out = {}
        for i, m in ipairs(r) do out[i] = m.id end
        table.sort(out)
        return table.concat(out, ",")
    end

    it("por mazmorra en español (sin tildes ni 'de')", function()
        local r = S.Find(provider, "profundidades roca negra", 20, resolver)
        assert.are.equal("1,2", ids(r))
        assert.are.equal("Profundidades de Roca Negra", r[1].via)
    end)

    it("por mazmorra en inglés", function()
        assert.are.equal("1,2", ids(S.Find(provider, "blackrock depths", 20, resolver)))
    end)

    it("por clase en español e inglés; 'todas las clases' no cuenta", function()
        assert.are.equal("3,5", ids(S.Find(provider, "chaman", 20, resolver)))
        assert.are.equal("3,5", ids(S.Find(provider, "Shaman", 20, resolver)))
        assert.are.equal("5", ids(S.Find(provider, "guerrero", 20, resolver)))
    end)

    it("por nombre de misión en inglés", function()
        local r = S.Find(provider, "heart of the mountain", 20, resolver)
        assert.are.equal(2, r[1].id)
    end)

    it("el nombre de la misión puntúa por encima de la zona", function()
        -- "profundidades" está en el nombre de 4 y en la zona de 1 y 2
        local r = S.Find(provider, "profundidades", 20, resolver)
        assert.are.equal(4, r[1].id)
        assert.are.equal("1,2,4", ids(r))
    end)

    it("sin resolver sigue funcionando solo por nombre (y alias en inglés)", function()
        assert.are.equal("", ids(S.Find(provider, "chaman", 20)))
        assert.are.equal("3", ids(S.Find(provider, "stormcaller", 20)))
    end)
end)

describe("Search: ocultar misiones de otra raza o clase", function()
    local S
    local entries = {
        { 1, "Solo humanos", 10, { races = { [1] = true } } },
        { 2, "Solo orcos", 10, { races = { [2] = true } } },
        { 3, "Solo guerrero", 10, { classes = 1 } },          -- classId 1
        { 4, "Solo chaman", 10, { classes = 64 } },           -- classId 7
        { 5, "Para todos", 10, {} },
        { 6, "Solo", 5, { races = { [2] = true } } },         -- exacta pero no disponible
    }
    local provider = { name = "Fake" }
    function provider:ForEachQuest(fn)
        for _, e in ipairs(entries) do fn(e[1], e[2], e[3], e[4]) end
    end

    before_each(function()
        S = H.load({ "Logic/Search.lua" }).Search
        S.InvalidateIndex()
    end)

    local function ids(r)
        local out = {}
        for i, m in ipairs(r) do out[i] = m.id end
        table.sort(out)
        return table.concat(out, ",")
    end

    it("con filtro solo quedan las de mi raza y clase, y cuenta las ocultas", function()
        local r = S.Find(provider, "solo", 20, nil, { raceId = 1, classId = 1 })
        assert.are.equal("1,3", ids(r))
        assert.are.equal(3, r.hidden)
    end)

    it("sin filtro no se oculta nada (y la exacta sale sola, como siempre)", function()
        local r = S.Find(provider, "solo", 20)
        assert.are.equal("6", ids(r))
        assert.is_nil(r.hidden)
    end)

    it("una coincidencia exacta oculta no tapa a las demás", function()
        -- "Solo" (6) es exacta pero de otra raza: no debe dejar la lista vacía
        local r = S.Find(provider, "solo", 20, nil, { raceId = 1, classId = 7 })
        assert.are.equal("1,4", ids(r))
    end)

    it("raza o clase desconocida del jugador: no se filtra por ese criterio", function()
        -- "os": humanos, orcos, todos; con solo la clase conocida, la raza no filtra
        local r = S.Find(provider, "os", 20, nil, { classId = 1 })
        assert.are.equal("1,2,5", ids(r))
    end)
end)

-- Búsqueda por PNJ que da o recoge la misión (info.starterNpcs / info.enderNpcs + resolver.NpcName).
describe("Search por PNJ", function()
    local S
    local entries = {
        { 1, "Lobos en el bosque", 5, { starterNpcs = { 100 }, enderNpcs = { 100 } } },
        { 2, "Entrega el informe", 6, { starterNpcs = { 101 }, enderNpcs = { 100 } } },
        { 3, "El encargo", 7, { starterNpcs = { 100 }, enderNpcs = { 102 } } },
        { 4, "Otra cosa", 8, { starterNpcs = { 102 } } },
        { 5, "Mariscal McBride", 9, { starterNpcs = { 100 } } },  -- se llama como el PNJ: gana el nombre
    }
    local provider = { name = "Fake" }
    function provider:ForEachQuest(fn)
        for _, e in ipairs(entries) do fn(e[1], e[2], e[3], e[4]) end
    end
    local npcs = { [100] = "Mariscal McBride", [101] = "Guardia Thomas", [102] = "Tío Lobo" }
    local calls = 0
    local resolver = { NpcName = function(id) calls = calls + 1; return npcs[id] end }

    before_each(function()
        local ns = H.load({ "Logic/Search.lua" })
        S = ns.Search
        S.InvalidateIndex()
        calls = 0
    end)

    local function byId(r)
        local out = {}
        for _, m in ipairs(r) do out[m.id] = m end
        return out
    end

    it("encuentra las misiones que da o recoge, con su papel", function()
        local r = byId(S.Find(provider, "mcbride", 20, resolver))
        assert.are.equal("both", r[1].viaKind)
        assert.are.equal("ender", r[2].viaKind)
        assert.are.equal("starter", r[3].viaKind)
        assert.are.equal("Mariscal McBride", r[3].via)
        assert.is_nil(r[4])
        -- la que se llama igual que el PNJ coincide por nombre, no por PNJ
        assert.is_nil(r[5].viaKind)
        assert.is_nil(r[5].via)
    end)

    it("el nombre de cada PNJ se pide una sola vez", function()
        S.Find(provider, "thomas", 20, resolver)
        assert.are.equal(3, calls)
        assert.are.equal(2, S.Find(provider, "thomas", 20, resolver)[1].id)
    end)

    it("las coincidencias por nombre de misión van antes que las de PNJ", function()
        local r = S.Find(provider, "lobo", 20, resolver)
        assert.are.equal(1, r[1].id)       -- "Lobos en el bosque" (nombre)
        assert.are.equal(4, r[#r].id)      -- la da "Tío Lobo"
        assert.are.equal("starter", r[#r].viaKind)
    end)
end)

-- Búsqueda por objeto: recompensa, objeto que pide la misión o que la empieza (resolver.ItemEntries).
describe("Search por objeto", function()
    local S
    local entries = {
        { 1, "El golpe decisivo", 10, { races = { [1] = true } } },
        { 2, "El vigor del buitre", 12 },
        { 3, "Armas para la guardia", 15 },
        { 4, "Un hallazgo extraño", 8 },
        { 5, "Molleja de buitre", 9 },   -- se llama como el objeto: gana el nombre
    }
    local provider = { name = "Fake" }
    function provider:ForEachQuest(fn)
        for _, e in ipairs(entries) do fn(e[1], e[2], e[3], e[4]) end
    end
    local items = {
        { id = 701, name = "Molleja de buitre", altName = "Buzzard Gizzard", related = { 1, 2, 5, 999 } },
        { id = 702, name = "Espada de la guardia", rewards = { 3 } },
        { id = 703, name = "Carta arrugada", starts = 4 },
        { id = 704, name = "Escudo de la guardia", rewards = { 3 } },
    }
    local ready = true
    local resolver = { ItemEntries = function() return ready and items or nil end }

    before_each(function()
        local ns = H.load({ "Logic/Search.lua" })
        S = ns.Search
        S.InvalidateIndex()
        ready = true
    end)

    local function byId(r)
        local out = {}
        for _, m in ipairs(r) do out[m.id] = m end
        return out
    end

    it("objeto que pide la misión (componente)", function()
        local r = byId(S.Find(provider, "molleja", 20, resolver))
        assert.are.equal("item", r[1].viaKind)
        assert.are.equal("Molleja de buitre", r[1].via)
        assert.are.equal("item", r[2].viaKind)
        assert.is_nil(r[999])            -- misión desconocida: no sale
        assert.is_nil(r[5].viaKind)      -- coincide por su propio nombre
    end)

    it("por el nombre en inglés del objeto", function()
        assert.are.equal("item", byId(S.Find(provider, "buzzard gizzard", 20, resolver))[2].viaKind)
    end)

    it("recompensa (una sola vez aunque coincidan dos objetos) y objeto que la empieza", function()
        local r = S.Find(provider, "de la guardia", 20, resolver)
        local n = 0
        for _, m in ipairs(r) do if m.id == 3 then n = n + 1 end end
        assert.are.equal(1, n)
        -- "Armas para la guardia" coincide por nombre (todas las palabras), antes que por objeto
        assert.are.equal("reward", byId(S.Find(provider, "espada", 20, resolver))[3].viaKind)
        assert.are.equal("starts", byId(S.Find(provider, "carta", 20, resolver))[4].viaKind)
    end)

    it("respeta el filtro de raza y clase", function()
        local r = S.Find(provider, "molleja", 20, resolver, { raceId = 2 })
        assert.is_nil(byId(r)[1])
        assert.are.equal(1, r.hidden)
    end)

    it("objetos de la propia misión (info.itemIds + resolver.ItemName), aunque el objeto no diga nada", function()
        local quests = { { 6, "Una peste en la Cruzada", 20, { itemIds = { 801, 802 } } } }
        local p2 = { name = "Fake2" }
        function p2:ForEachQuest(fn) for _, e in ipairs(quests) do fn(e[1], e[2], e[3], e[4]) end end
        local names = { [801] = "Jarra de termitas vacía", [802] = "Jarra de termitas llena" }
        local calls = 0
        local res = { ItemName = function(id) calls = calls + 1; return names[id] end }
        local r = S.Find(p2, "jarra de termitas vacia", 20, res)
        assert.are.equal(6, r[1].id)
        assert.are.equal("item", r[1].viaKind)
        assert.are.equal("Jarra de termitas vacía", r[1].via)
        assert.are.equal(1, #S.Find(p2, "termitas", 20, res))   -- una vez aunque coincidan los dos objetos
        assert.are.equal(2, calls)                               -- cada nombre se pide una vez
    end)

    it("si el índice de objetos aún no está, busca sin él y lo usa en cuanto llega", function()
        ready = false
        assert.is_nil(byId(S.Find(provider, "espada", 20, resolver))[3])
        ready = true
        assert.is_truthy(byId(S.Find(provider, "espada", 20, resolver))[3])
    end)
end)
