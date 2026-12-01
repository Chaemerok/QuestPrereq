local H = require("tests.helpers")

describe("Search", function()
    local S
    local provider = H.fakeProvider({
        [1] = { id = 1, name = "La Hermandad Defias", level = 18 },
        [2] = { id = 2, name = "La Hermandad Defias", level = 22 },
        [3] = { id = 3, name = "Árboles de Elwynn", level = 5 },
        [4] = { id = 4, name = "El camino a Ventormenta", level = 10 },
        [5] = { id = 5, name = "Defias en Páramos", level = 15 },
    })

    before_each(function()
        local ns = H.load({ "Logic/Search.lua" })
        S = ns.Search
    end)

    it("normaliza acentos, mayúsculas y puntuación", function()
        assert.are.equal("arboles de elwynn", S.Normalize("¡ÁRBOLES de Elwynn!"))
        assert.are.equal("paramos", S.Normalize("Páramos"))
    end)

    it("quita apóstrofos (ASCII y tipográficos) sin partir la palabra", function()
        assert.are.equal("hoggers revenge", S.Normalize("Hogger's Revenge"))
        assert.are.equal("lombre", S.Normalize("L’ombre"))
    end)

    it("normaliza letras de otros idiomas y puntuación tipográfica", function()
        assert.are.equal("coeur de lion", S.Normalize("“Cœur” — de Lion…"))
        assert.are.equal("sao joao", S.Normalize("São João"))
        assert.are.equal("aether", S.Normalize("Æther"))
    end)

    it("encuentra con o sin apóstrofo", function()
        local p = H.fakeProvider({ [7] = { id = 7, name = "Hogger's Revenge", level = 11 } })
        S.InvalidateIndex()
        assert.are.equal(7, S.Find(p, "hoggers")[1].id)
        assert.are.equal(7, S.Find(p, "hogger's revenge")[1].id)
        S.InvalidateIndex()
    end)

    it("coincidencia exacta con varios IDs devuelve todos", function()
        local r = S.Find(provider, "la hermandad defias")
        assert.are.equal(2, #r)
        assert.are.equal(1, r[1].id) -- ordenado por nivel
    end)

    it("sin acentos encuentra con acentos", function()
        local r = S.Find(provider, "arboles")
        assert.are.equal(1, #r)
        assert.are.equal(3, r[1].id)
    end)

    it("palabras sueltas en cualquier orden", function()
        local r = S.Find(provider, "ventormenta camino")
        assert.are.equal(4, r[1].id)
    end)

    it("parcial ordena prefijo antes que contenido", function()
        local r = S.Find(provider, "defias")
        assert.are.equal(5, r[1].id) -- "Defias en..." empieza por la búsqueda
    end)

    it("respeta maxResults y total", function()
        local r = S.Find(provider, "e", 2)
        assert.are.equal(2, #r)
        assert.is_true(r.total >= 2)
    end)

    it("vacío → nada", function()
        assert.are.equal(0, #S.Find(provider, "   "))
    end)
end)
