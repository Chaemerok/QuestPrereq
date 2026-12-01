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
