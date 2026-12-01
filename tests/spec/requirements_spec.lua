local H = require("tests.helpers")

describe("Requirements", function()
    local ns, R

    local quests = {
        [1] = { id = 1, name = "Inicio", level = 1, minLevel = 1 },
        [2] = { id = 2, name = "Segunda", level = 5, minLevel = 4, preAll = { 1 } },
        [3] = { id = 3, name = "Guerrero", level = 10, minLevel = 10, classes = 1, preAny = { 2, 9 } },
        [4] = { id = 4, name = "Otra vía", level = 10, minLevel = 10, preAll = { 2 }, exclusiveTo = { 3 } },
        [5] = { id = 5, name = "Herrero", minLevel = 20, skill = { id = 164, value = 150 } },
        [6] = { id = 6, name = "Rep", minLevel = 1, repMin = { factionId = 72, value = 3000 } },
        [7] = { id = 7, name = "Ciclo A", preAll = { 8 } },
        [8] = { id = 8, name = "Ciclo B", preAll = { 7 } },
        [9] = { id = 9, name = "Alternativa", minLevel = 1 },
        [10] = { id = 10, name = "Solo Skyborne", races = { [95] = true, [96] = true } },
    }
    local provider = H.fakeProvider(quests)

    setup(function()
        ns = H.load({ "Logic/Requirements.lua" })
        R = ns.Requirements
    end)

    it("HasBit funciona sin librería bit", function()
        assert.is_true(R.HasBit(1, 1))
        assert.is_false(R.HasBit(1, 2))
        assert.is_true(R.HasBit(2 + 8, 4))
        assert.is_false(R.HasBit(2 + 8, 3))
    end)

    it("lógica triple AND/OR", function()
        -- las listas llevan .n porque pueden contener nil
        assert.is_true(R.All({ true, true }))
        assert.is_false(R.All({ n = 3, true, false, nil }))
        assert.is_nil(R.All({ n = 2, true, nil }))
        assert.is_nil(R.All({ n = 2, nil, true }))
        assert.is_true(R.Any({ false, true }))
        assert.is_false(R.Any({ false, false }))
        assert.is_nil(R.Any({ n = 2, false, nil }))
    end)

    it("nivel insuficiente → false (no nil)", function()
        local r = R.Evaluate(quests[2], H.fakePlayer({ level = 3, completed = { 1 } }), provider)
        assert.is_false(r.status)
        assert.are.equal("level", r.checks[1].kind)
        assert.is_false(r.checks[1].ok)
    end)

    it("cumple nivel y cadena → true", function()
        local r = R.Evaluate(quests[2], H.fakePlayer({ level = 5, completed = { 1 } }), provider)
        assert.is_true(r.status)
    end)

    it("falta misión previa → false", function()
        local r = R.Evaluate(quests[2], H.fakePlayer({ level = 5 }), provider)
        assert.is_false(r.status)
    end)

    it("clase incorrecta → false; correcta → ok", function()
        local wrong = R.Evaluate(quests[3], H.fakePlayer({ level = 10, class = 2, completed = { 2 } }), provider)
        assert.is_false(wrong.status)
        local right = R.Evaluate(quests[3], H.fakePlayer({ level = 10, class = 1, completed = { 2 } }), provider)
        assert.is_true(right.status)
    end)

    it("raza: conjunto de IDs de raza, incluidas las de Forever (Skyborne 95/96)", function()
        assert.is_true(R.Evaluate(quests[10], H.fakePlayer({ race = 95 }), provider).status)
        assert.is_true(R.Evaluate(quests[10], H.fakePlayer({ race = 96 }), provider).status)
        local human = R.Evaluate(quests[10], H.fakePlayer({ race = 1 }), provider)
        assert.is_false(human.status)
        assert.are.equal("race", human.checks[1].kind)
    end)

    it("misión en el registro: inLog = true aunque fallen requisitos", function()
        local r = R.Evaluate(quests[10], H.fakePlayer({ race = 1, inLog = { 10 } }), provider)
        assert.is_true(r.inLog)
        assert.is_false(r.status) -- el veredicto de requisitos no se toca
        assert.is_false(R.Evaluate(quests[10], H.fakePlayer({ race = 1 }), provider).inLog)
    end)

    it("jugador sin IsQuestInLog → inLog nil", function()
        local p = H.fakePlayer({ race = 95 })
        p.IsQuestInLog = nil
        assert.is_nil(R.Evaluate(quests[10], p, provider).inLog)
    end)

    it("raza del jugador desconocida → nil", function()
        assert.is_nil(R.Evaluate(quests[10], H.fakePlayer({}), provider).status)
    end)

    it("preAny: basta con una", function()
        local r = R.Evaluate(quests[3], H.fakePlayer({ level = 10, class = 1, completed = { 9 } }), provider)
        assert.is_true(r.status)
    end)

    it("exclusiveTo: haber hecho la excluyente bloquea", function()
        local r = R.Evaluate(quests[4], H.fakePlayer({ level = 10, completed = { 1, 2, 3 } }), provider)
        assert.is_false(r.status)
    end)

    it("profesión", function()
        assert.is_false(R.Evaluate(quests[5], H.fakePlayer({ level = 20, skills = { [164] = 100 } }), provider).status)
        assert.is_true(R.Evaluate(quests[5], H.fakePlayer({ level = 20, skills = { [164] = 150 } }), provider).status)
    end)

    it("reputación desconocida → nil", function()
        local r = R.Evaluate(quests[6], H.fakePlayer({ level = 1 }), provider)
        assert.is_nil(r.status)
    end)

    it("árbol de cadena recursivo", function()
        local chain = R.BuildChain(3, provider, H.fakePlayer({ completed = { 1 } }))
        assert.are.equal(3, chain.id)
        assert.are.equal("any", chain.groups[1].mode)
        local seg = chain.groups[1].children[1]
        assert.are.equal(2, seg.id)
        assert.are.equal(1, seg.groups[1].children[1].id)
        assert.is_true(seg.groups[1].children[1].completed)
    end)

    it("no entra en bucle con ciclos", function()
        local chain = R.BuildChain(7, provider, H.fakePlayer({}))
        local b = chain.groups[1].children[1]
        assert.are.equal(8, b.id)
        assert.is_true(b.groups[1].children[1].cycle)
    end)

    it("misión previa desconocida para el proveedor", function()
        local chain = R.BuildChain(3, provider, H.fakePlayer({}))
        assert.is_true(chain.groups[1].children[2].missing ~= true) -- 9 existe
        local p2 = H.fakeProvider({ [50] = { id = 50, name = "X", preAll = { 999 } } })
        local c2 = R.BuildChain(50, p2, H.fakePlayer({}))
        assert.is_true(c2.groups[1].children[1].missing)
    end)

    describe("Status (estado rápido para listas y cajas)", function()
        it("done > active > available / blocked / unknown", function()
            assert.are.equal("done", R.Status(quests[2], H.fakePlayer({ completed = { 2 } }), provider))
            assert.are.equal("active", R.Status(quests[2], H.fakePlayer({ inLog = { 2 } }), provider))
            assert.are.equal("available", R.Status(quests[2], H.fakePlayer({ level = 5, completed = { 1 } }), provider))
            assert.are.equal("blocked", R.Status(quests[2], H.fakePlayer({ level = 3, completed = { 1 } }), provider))
            assert.are.equal("unknown", R.Status(quests[6], H.fakePlayer({ level = 1 }), provider))
        end)

        it("Evaluate expone el mismo estado en result.state", function()
            local r = R.Evaluate(quests[2], H.fakePlayer({ level = 5, completed = { 1 } }), provider)
            assert.are.equal("available", r.state)
        end)

        it("los nodos del árbol llevan su estado y si la raza/clase lo permite", function()
            local chain = R.BuildChain(3, provider, H.fakePlayer({ level = 10, class = 2, completed = { 1 } }))
            assert.are.equal("blocked", chain.status)          -- 3 es de guerrero y el jugador es clase 2
            assert.is_false(chain.allowed)
            local seg = chain.groups[1].children[1]             -- 2: nivel 4, previa 1 hecha
            assert.are.equal("available", seg.status)
            assert.is_true(seg.allowed)
            assert.are.equal("done", seg.groups[1].children[1].status)
        end)
    end)

    describe("PendingPrereqs (nº de previas pendientes, para las tarjetas)", function()
        local q = {
            [1] = { id = 1, name = "A" },
            [2] = { id = 2, name = "B", preAll = { 1 } },
            [3] = { id = 3, name = "C", preAll = { 1 } },
            [4] = { id = 4, name = "D", preAll = { 2, 3 } },        -- 1 compartida: cuenta una vez
            [5] = { id = 5, name = "Larga", preAll = { 4 } },
            [6] = { id = 6, name = "Corta" },
            [7] = { id = 7, name = "Elige", preAny = { 5, 6 } },    -- "UNA de": la de menos pendientes
            [8] = { id = 8, name = "Ciclo A", preAll = { 9 } },
            [9] = { id = 9, name = "Ciclo B", preAll = { 8 } },
        }
        local pr = H.fakeProvider(q)

        it("cuenta previas distintas sin completar", function()
            assert.are.equal(3, R.PendingPrereqs(4, pr, H.fakePlayer({})))
            assert.are.equal(1, R.PendingPrereqs(4, pr, H.fakePlayer({ completed = { 1, 2 } })))
            assert.are.equal(0, R.PendingPrereqs(1, pr, H.fakePlayer({})))
        end)

        it("en 'UNA de' toma la alternativa más corta; si una está hecha, 0", function()
            assert.are.equal(1, R.PendingPrereqs(7, pr, H.fakePlayer({})))
            assert.are.equal(0, R.PendingPrereqs(7, pr, H.fakePlayer({ completed = { 5 } })))
        end)

        it("no se cuelga con ciclos y comparte memo entre llamadas", function()
            local memo = {}
            assert.is_true(R.PendingPrereqs(8, pr, H.fakePlayer({}), memo) >= 1)
            assert.are.equal(3, R.PendingPrereqs(4, pr, H.fakePlayer({}), memo))
        end)
    end)
end)
