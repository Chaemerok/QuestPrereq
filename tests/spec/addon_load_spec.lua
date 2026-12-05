local WoW = require("tests.mocks.wow")

describe("Carga completa del addon (mock)", function()
    local ns

    before_each(function()
        WoW.install({ level = 10, completed = { 900001, 900002 } })
        ns = WoW.loadAddon()
    end)

    it("inicializa SavedVariables y registra el slash command", function()
        assert(ns.db, "ns.db no inicializado")
        assert.are.equal(ns.db, _G.QuestPrereqDB)
        assert(_G.SlashCmdList.QUESTPREREQ, "slash command no registrado")
    end)

    it("nombra las facciones aún no descubiertas (el juego no las nombra)", function()
        assert.are.equal("Tribu Zandalar", ns.PlayerState.GetFactionName(270))
        assert.are.equal("facción 99999", ns.PlayerState.GetFactionName(99999))
        _G.C_Reputation.GetFactionDataByID = function() return { name = "Desde el juego" } end
        assert.are.equal("Desde el juego", ns.PlayerState.GetFactionName(270))
    end)

    it("usa el proveedor estático cuando no hay QuestieDB", function()
        local p = ns.Provider.GetActive()
        assert(p, "sin proveedor")
        assert.are.equal("Static", p.providers[1].name)
    end)

    it("con QuestieDB cargado, QuestieDB va primero y Static queda de respaldo", function()
        local H = require("tests.helpers")
        WoW.install({ level = 10 })
        _G.LibQuestieDB = H.fakeQuestieDB({ [500] = { name = "Misión de QuestieDB", requiredLevel = 5 } })
        ns = WoW.loadAddon()
        local p = ns.Provider.GetActive()
        _G.LibQuestieDB = nil
        assert.are.equal("QuestieDB", p.providers[1].name)
        assert.are.equal("Static", p.providers[2].name)
        assert.are.equal("Misión de QuestieDB", p:GetQuest(500).name)
    end)

    it("búsqueda por el PNJ que da o recoge la misión, con su papel", function()
        local H = require("tests.helpers")
        WoW.install({ level = 10 })
        _G.LibQuestieDB = H.fakeQuestieDB({
            [500] = { name = "Encargo", questLevel = 5, startedBy = { { 800 } }, finishedBy = { { 801 } } },
            [501] = { name = "Respuesta", questLevel = 6, startedBy = { { 801 } }, finishedBy = { { 801 } } },
        }, { npcs = { [800] = { name = "Mariscal McBride" }, [801] = { name = "Guardia Thomas" } } })
        ns = WoW.loadAddon()
        local m = ns:Find("mcbride")
        local t = ns:Find("thomas")
        _G.LibQuestieDB = nil
        assert.are.equal(500, m[1].id)
        assert.are.equal(ns.L["VIA_NPC_STARTER"]:format("Mariscal McBride"), m[1].via)
        local via = {}
        for _, r in ipairs(t) do via[r.id] = r.via end
        assert.are.equal(ns.L["VIA_NPC_ENDER"]:format("Guardia Thomas"), via[500])
        assert.are.equal(ns.L["VIA_NPC_BOTH"]:format("Guardia Thomas"), via[501])
    end)

    it("búsqueda por objeto (recompensa y objeto que pide la misión)", function()
        local H = require("tests.helpers")
        WoW.install({ level = 10 })
        _G.LibQuestieDB = H.fakeQuestieDB({
            [500] = { name = "El golpe decisivo", questLevel = 5 },
            [501] = { name = "Armas nuevas", questLevel = 6 },
        }, { items = { [701] = { name = "Molleja de buitre", relatedQuests = { 500 } },
                       [702] = { name = "Espada del héroe", questRewards = { 501 } } } })
        ns = WoW.loadAddon()
        ns.MainFrame:Toggle()
        ns.MainFrame:Search("molleja", false)
        ns.MainFrame:OnItemIndexReady()   -- repite la búsqueda de la lista
        local via = {}
        for _, r in ipairs(ns.MainFrame:GetMatchRows()) do if r.questId then via[r.questId] = true end end
        local m = ns:Find("espada")
        _G.LibQuestieDB = nil
        assert.is_true(via[500])
        assert.are.equal(501, m[1].id)
        assert.are.equal(ns.L["VIA_ITEM_REWARD"]:format("Espada del héroe"), m[1].via)
        assert.are.equal(ns.L["VIA_ITEM_NEEDED"]:format("Molleja de buitre"), ns:Find("molleja")[1].via)
    end)

    it("ficha: si el juego no da objetos, salen los de QuestieDB (índice construido por tramos)", function()
        local H = require("tests.helpers")
        WoW.install({ level = 10 })
        _G.LibQuestieDB = H.fakeQuestieDB({ [500] = { name = "Con premio", objectives = {} } },
            { items = { [701] = { name = "Espada del héroe", questRewards = { 500 } }, [702] = { name = "Otra" } } })
        ns = WoW.loadAddon()
        ns.MainFrame:OpenQuest(500)
        ns.MainFrame:SetTab("info")
        local found
        for _, r in ipairs(ns.MainFrame:GetDetailRows("info")) do
            if r.itemId == 701 and r.text:find("Espada del héroe", 1, true) then found = r end
        end
        _G.LibQuestieDB = nil
        assert(found, "falta el objeto de QuestieDB en la ficha")
        assert.are.same({ kind = "item", id = 701 }, found.link)
        assert.are.equal(100701, found.texture, "icono con C_Item.GetItemInfoInstant")
    end)

    it("/qp <nombre> imprime requisitos en el chat", function()
        WoW.chat = {}
        _G.SlashCmdList.QUESTPREREQ("camino del guerrero")
        local out = table.concat(WoW.chat, "\n")
        assert(out:find("Camino del guerrero", 1, true), "no aparece la misión:\n" .. out)
        assert(out:find("Puedes aceptar", 1, true), "veredicto esperado 'Puedes aceptar':\n" .. out)
    end)

    it("buscar por clase (español o inglés) lista sus misiones con su estado", function()
        WoW.chat = {}
        _G.SlashCmdList.QUESTPREREQ("guerrero")
        local out = table.concat(WoW.chat, "\n")
        assert(out:find("Camino del guerrero", 1, true), out)
        WoW.chat = {}
        _G.SlashCmdList.QUESTPREREQ("warrior")
        out = table.concat(WoW.chat, "\n")
        assert(out:find("[900003]", 1, true), out)
    end)

    it("/qp id <n> y búsquedas sin resultado", function()
        WoW.chat = {}
        _G.SlashCmdList.QUESTPREREQ("id 900004")
        assert(table.concat(WoW.chat, "\n"):find("NO haber completado", 1, true))
        WoW.chat = {}
        _G.SlashCmdList.QUESTPREREQ("zzzz no existe")
        assert(table.concat(WoW.chat, "\n"):find("No se ha encontrado", 1, true))
    end)

    describe("ventana", function()
        local function rowFor(rows, id)
            for _, r in ipairs(rows) do
                if r.questId == id then return r end
            end
        end

        it("/qp sin argumentos abre la ventana con la pista", function()
            _G.SlashCmdList.QUESTPREREQ("")
            assert.is_true(ns.MainFrame:IsShown())
            assert.are.equal(ns.L["WINDOW_HINT"], ns.MainFrame:GetMatchRows()[1].text)
        end)

        it("autocompletado: al escribir lista coincidencias sin tocar el chat", function()
            ns.MainFrame:Create()
            _G.SlashCmdList.QUESTPREREQ("")
            WoW.chat = {}
            local eb = ns.MainFrame.editBox
            eb:SetText("ejemplo")
            eb:GetScript("OnTextChanged")(eb, true)
            local rows = ns.MainFrame:GetMatchRows()
            assert.are.equal("match", rows[2].kind)
            assert.are.equal(4, #rows - 1)
            assert.are.equal(0, #WoW.chat)
        end)

        it("la lista marca completadas (true) y pendientes (false)", function()
            -- before_each: 900001 y 900002 completadas
            ns.MainFrame:Search("ejemplo", false)
            local byId = {}
            for _, r in ipairs(ns.MainFrame:GetMatchRows()) do
                if r.questId then byId[r.questId] = r end
            end
            assert.is_true(byId[900001].completed)
            assert.is_false(byId[900004].completed)
        end)

        it("misión pendiente con previas abre el Árbol; completada o sin previas, Requisitos", function()
            ns.MainFrame:OpenQuest(900004)   -- pendiente, con previas
            assert.are.equal("tree", ns.MainFrame:GetTab())
            local layout = ns.MainFrame:GetTreeLayout()
            assert.are.equal("target", layout.nodes[1].kind)
            assert.are.equal(900004, layout.nodes[1].id)
            ns.MainFrame:OpenQuest(900002)   -- completada
            assert.are.equal("reqs", ns.MainFrame:GetTab())
            ns.MainFrame:OpenQuest(900001)   -- sin previas
            assert.are.equal("reqs", ns.MainFrame:GetTab())
        end)

        it("árbol con la cadena entera (también las siguientes) y clic que solo selecciona", function()
            -- ejemplo: 900001 → 900002 → 900003 / 900004; se abre la del medio
            ns.MainFrame:OpenQuest(900002)
            ns.MainFrame:SetTab("tree")
            local layout = ns.MainFrame:GetTreeLayout()
            local byId = {}
            for _, n in ipairs(layout.nodes) do if n.id then byId[n.id] = n end end
            for _, id in ipairs({ 900001, 900002, 900003, 900004 }) do
                assert(byId[id], "falta " .. id .. " en el árbol")
            end
            assert.are.equal("target", byId[900002].kind)
            -- clic en otra caja: cambia la misión de la cabecera, pero el árbol es el mismo
            ns.MainFrame:SelectInTree(900003)
            assert.are.equal("tree", ns.MainFrame:GetTab())
            assert.are.equal(layout, ns.MainFrame:GetTreeLayout())
            ns.MainFrame:SetTab("reqs")
            assert(ns.MainFrame:GetRows()[1].text:find("Camino del guerrero", 1, true), ns.MainFrame:GetRows()[1].text)
            -- "<" vuelve a la anterior
            ns.MainFrame:Back()
            ns.MainFrame:SetTab("reqs")
            assert(ns.MainFrame:GetRows()[1].text:find("Segunda parte", 1, true), ns.MainFrame:GetRows()[1].text)
        end)

        it("árbol: iconos dibujados en ajustar/centrar y leyenda de colores plegable", function()
            ns.MainFrame:OpenQuest(900004)
            local tools = ns.MainFrame:GetTreeTools()
            assert.are.equal("fit", tools.fit.glyph)
            assert.are.equal("center", tools.center.glyph)
            assert.are.equal("", tools.center:GetText(), "sin la C")
            local legend = tools.legend
            assert.are.equal(7, #legend.rows)
            assert.are.equal(ns.L["LEGEND_DONE"], legend.rows[1].text:GetText())
            assert.is_true(legend.rows[1].swatch:IsShown())
            legend.title:GetScript("OnClick")(legend.title)
            assert.is_false(ns.db.treeLegend)
            assert.is_false(legend.rows[1].swatch:IsShown())
            legend.title:GetScript("OnClick")(legend.title)
            assert.is_true(ns.db.treeLegend)
            assert.is_true(legend.rows[7].text:IsShown())
        end)

        it("pocas letras o cambios no tecleados no buscan", function()
            ns.MainFrame:Create()
            local eb = ns.MainFrame.editBox
            eb:SetText("ej")
            eb:GetScript("OnTextChanged")(eb, true)
            eb:SetText("ejemplo")
            eb:GetScript("OnTextChanged")(eb, false)
            assert.are.equal(0, #WoW.timers)
        end)

        it("Enter con una coincidencia abre la misión", function()
            ns.MainFrame:Create()
            local eb = ns.MainFrame.editBox
            eb:SetText("otro camino")
            eb:GetScript("OnEnterPressed")(eb)
            assert.are.equal("header", ns.MainFrame:GetRows()[1].kind)
            assert(rowFor(ns.MainFrame:GetRows(), 900003), "falta la excluyente 900003")
        end)

        it("tarjetas: una por resultado, con estado, nivel con color y previas pendientes", function()
            -- before_each: nivel 10, completadas 900001 y 900002
            ns.MainFrame:Search("ejemplo", false)
            local byId = {}
            for _, c in ipairs(ns.MainFrame:GetCards()) do byId[c.id] = c end
            assert.are.equal("done", byId[900001].status)
            assert(byId[900004].levelText:find("|cff", 1, true), byId[900004].levelText)
            assert(byId[900003].metaText:find("Guerrero", 1, true), byId[900003].metaText) -- misión de clase
            assert.are.equal(4, #ns.MainFrame:GetCards())
        end)

        it("resultados agrupados por cadena: la final arriba y sus previas debajo, tabuladas", function()
            -- ejemplo: 900001 → 900002 → 900003 / 900004
            ns.MainFrame:Search("ejemplo", false)
            local rows = ns.MainFrame:GetMatchRows()
            local pos, depth = {}, {}
            for i, r in ipairs(rows) do
                if r.questId then pos[r.questId], depth[r.questId] = i, r.depth end
            end
            assert.are.equal(1, depth[900001])
            assert.are.equal(1, depth[900002])
            assert.are.equal(0, depth[900003])
            assert.are.equal(0, depth[900004])
            assert(pos[900001] < pos[900002], "las previas van en orden de la cadena")
            local root = math.min(pos[900003], pos[900004])
            assert(root < pos[900001], "la final va encima de sus previas")
            -- las tarjetas siguen el mismo orden y llevan la sangría
            local cards = ns.MainFrame:GetCards()
            assert.are.equal(rows[2].questId, cards[1].id)
            for _, c in ipairs(cards) do assert.are.equal(depth[c.id], c.depth) end
        end)

        it("clic en la lista de la izquierda: siempre al Árbol (tarjetas y lista compacta)", function()
            ns.MainFrame:Toggle()
            ns.MainFrame:Search("ejemplo", false)
            local cards = ns.MainFrame:GetListButtons()
            local card
            for _, c in ipairs(cards) do if c.questId == 900001 then card = c end end   -- completada, sin previas
            card:GetScript("OnClick")(card)
            assert.are.equal("tree", ns.MainFrame:GetTab())

            ns.MainFrame:SetTab("info")
            ns.MainFrame:ToggleListStyle()
            local _, rows = ns.MainFrame:GetListButtons()
            local row
            for _, b in ipairs(rows) do
                if b:IsShown() and rawget(b, "data") and b.data.questId == 900002 then row = b end
            end
            assert(row, "fila de 900002 en la lista compacta")
            row:GetScript("OnClick")(row)
            assert.are.equal("tree", ns.MainFrame:GetTab())
            ns.MainFrame:ToggleListStyle()
        end)

        it("buscando por clase, la clase no sale dos veces en la tarjeta", function()
            ns.MainFrame:Search("guerrero", false)
            local card = ns.MainFrame:GetCards()[1]
            local _, n = card.metaText:gsub("Guerrero", "")
            assert.are.equal(1, n, card.metaText)
        end)

        it("el botón Lista/Tarjetas alterna el estilo y se guarda", function()
            assert.are.equal("cards", ns.db.listStyle)
            ns.MainFrame:Create()
            ns.MainFrame:ToggleListStyle()
            assert.are.equal("compact", ns.db.listStyle)
            ns.MainFrame:ToggleListStyle()
            assert.are.equal("cards", ns.db.listStyle)
        end)

        it("zoom: botones/función con límites y Ctrl+rueda", function()
            ns.MainFrame:OpenQuest(900004)
            assert.are.equal("tree", ns.MainFrame:GetTab())
            ns.MainFrame:SetZoom(1.5)
            assert.are.equal(1.5, ns.MainFrame:GetZoom())
            ns.MainFrame:SetZoom(10)
            assert.are.equal(2.0, ns.MainFrame:GetZoom())
            ns.MainFrame:SetZoom(0.01)
            assert.are.equal(0.35, ns.MainFrame:GetZoom())
            -- Ctrl+rueda hacia arriba acerca
            local before = ns.MainFrame:GetZoom()
            WoW.ctrl = true
            local sf = ns.MainFrame._TreeScroll()
            sf:GetScript("OnMouseWheel")(sf, 1)
            WoW.ctrl = false
            assert.is_true(ns.MainFrame:GetZoom() > before)
        end)

        it("el árbol se mueve libremente (también fuera de la vista) y 'C' lo vuelve a centrar", function()
            ns.MainFrame:OpenQuest(900004)
            local cx, cy = ns.MainFrame:GetPan()
            assert(cx and cy, "sin desplazamiento inicial")
            -- arrastrar muy lejos: no se limita
            local sf = ns.MainFrame._TreeScroll()
            WoW.cursor = { 0, 0 }
            sf:GetScript("OnMouseDown")(sf, "LeftButton")
            WoW.cursor = { 5000, -5000 }
            sf:GetScript("OnUpdate")(sf)
            sf:GetScript("OnMouseUp")(sf)
            local x, y = ns.MainFrame:GetPan()
            assert.are.equal(cx + 5000, x)
            assert.are.equal(cy + 5000, y)
            -- la rueda también mueve sin límite
            sf:GetScript("OnMouseWheel")(sf, 1)
            local _, y2 = ns.MainFrame:GetPan()
            assert.are.equal(y + 40, y2)
            ns.MainFrame:CenterTree()
            local x3, y3 = ns.MainFrame:GetPan()
            assert.are.equal(cx, x3)
            assert.are.equal(cy, y3)
        end)

        it("el zoom mantiene el punto central de la vista", function()
            ns.MainFrame:OpenQuest(900004)
            ns.MainFrame:SetZoom(1)
            ns.MainFrame:SetPan(100, 50)
            ns.MainFrame:SetZoom(2)
            local x, y = ns.MainFrame:GetPan()
            local vw, vh = ns.MainFrame._TreeScroll():GetWidth(), ns.MainFrame._TreeScroll():GetHeight()
            -- punto del lienzo en el centro antes = después
            assert.are.equal((vw / 2 - 100) / 1, (vw / 2 - x) / 2)
            assert.are.equal((vh / 2 - 50) / 1, (vh / 2 - y) / 2)
        end)

        it("opciones del árbol: solo ruta sugerida recalcula la disposición", function()
            ns.MainFrame:OpenQuest(900004)
            local full = ns.MainFrame:GetTreeLayout()
            ns.MainFrame:ToggleTreeOption("treeRoute")
            assert.is_true(ns.db.treeRoute)
            assert.are_not.equal(full, ns.MainFrame:GetTreeLayout())
        end)

        it("pestaña Ficha: objetivos y recompensas de la misión abierta", function()
            WoW.install({ level = 10, rewards = { [900004] = { xp = 1450, money = 300 } } })
            ns = WoW.loadAddon()
            ns.MainFrame:OpenQuest(900004)
            ns.MainFrame:SetTab("info")
            local rows = ns.MainFrame:GetDetailRows("info")
            local text = {}
            for _, r in ipairs(rows) do text[#text + 1] = r.text end
            text = table.concat(text, " | ")
            assert(text:find(ns.L["DETAIL_OBJECTIVES"], 1, true), text)
            assert(text:find("1450", 1, true), text)
            -- fuera del registro el juego también da el dinero (comprobado en Forever)
            assert(text:find(ns.L["DETAIL_REWARDS_LOG_ONLY"], 1, true), text)
            assert(text:find("300c", 1, true), text)
        end)

        it("la ficha pide los datos de la misión al servidor una sola vez (sin bucle de repintado)", function()
            local calls = 0
            _G.C_QuestLog.RequestLoadQuestByID = function() calls = calls + 1 end
            ns.MainFrame:OpenQuest(900004)
            ns.MainFrame:SetTab("info")
            ns.MainFrame:Render()
            ns.MainFrame:Render()
            assert.are.equal(1, calls)
        end)

        it("árbol: clic derecho en una caja abre su ficha al lado; en la misma la cierra", function()
            ns.MainFrame:OpenQuest(900004)
            ns.MainFrame:SetTab("tree")
            local box
            for _, f in ipairs(WoW.frames) do
                local n = rawget(f, "node")
                if type(n) == "table" and n.id == 900002 then box = f end
            end
            assert(box, "falta la caja de 900002")
            box.scripts.OnClick(box, "RightButton")
            assert.are.equal(900002, ns.MainFrame:GetSideQuest())
            assert.are.equal("tree", ns.MainFrame:GetTab(), "el clic derecho no navega")
            box.scripts.OnClick(box, "RightButton")
            assert.is_nil(ns.MainFrame:GetSideQuest())
            -- clic izquierdo sigue navegando
            box.scripts.OnClick(box, "LeftButton")
            assert(ns.MainFrame:GetRows()[1].text:find("900002", 1, true))
        end)

        it("el panel lateral se cierra al cambiar de pestaña o de misión", function()
            ns.MainFrame:OpenQuest(900004)
            ns.MainFrame:SetTab("tree")
            ns.MainFrame:ShowDetail(900002)
            assert.are.equal(900002, ns.MainFrame:GetSideQuest())
            ns.MainFrame:SetTab("reqs")
            assert.is_nil(ns.MainFrame:GetSideQuest())
            ns.MainFrame:OpenQuest(900003)
            ns.MainFrame:SetTab("tree")
            assert.is_nil(ns.MainFrame:GetSideQuest())
        end)

        it("clic en una misión previa navega y '<' vuelve", function()
            ns.MainFrame:OpenQuest(900004)
            ns.MainFrame:SetTab("reqs")
            local rows = ns.MainFrame:GetRows()
            assert(rows[1].text:find("900004", 1, true))
            ns.MainFrame:OpenQuest(rowFor(rows, 900002).questId, true)
            assert(ns.MainFrame:GetRows()[1].text:find("900002", 1, true))
            ns.MainFrame:Back()
            assert(ns.MainFrame:GetRows()[1].text:find("900004", 1, true))
        end)
    end)

    describe("misiones de otra raza o clase", function()
        -- 900003 es solo para guerrero (classes = 1); el personaje será chamán (classId 7)
        before_each(function()
            WoW.install({ level = 10, classId = 7 })
            ns = WoW.loadAddon()
        end)

        local function listIds()
            local ids = {}
            for _, r in ipairs(ns.MainFrame:GetMatchRows()) do
                if r.questId then ids[r.questId] = true end
            end
            return ids
        end

        it("ventana: se ocultan por defecto y el botón las muestra", function()
            ns.MainFrame:Search("ejemplo", false)
            assert.is_nil(listIds()[900003])
            assert.is_true(listIds()[900004])
            ns:ToggleUnavailable()
            assert.is_true(listIds()[900003])
            assert.is_true(ns.db.showUnavailable)
        end)

        it("chat: avisa de cuántas hay ocultas y /qp all las muestra", function()
            WoW.chat = {}
            _G.SlashCmdList.QUESTPREREQ("ejemplo")
            local out = table.concat(WoW.chat, "\n")
            assert(out:find(ns.L["HIDDEN_COUNT"]:format(1), 1, true), out)
            _G.SlashCmdList.QUESTPREREQ("all")
            WoW.chat = {}
            _G.SlashCmdList.QUESTPREREQ("ejemplo")
            out = table.concat(WoW.chat, "\n")
            assert(out:find("[900003]", 1, true), out)
        end)
    end)

    describe("¿qué me falta?", function()
        it("/qp plan <nombre> imprime el orden sugerido en el chat", function()
            WoW.install({ level = 10 })
            ns = WoW.loadAddon()
            WoW.chat = {}
            _G.SlashCmdList.QUESTPREREQ("plan otro camino")
            local out = table.concat(WoW.chat, "\n")
            assert(out:find(ns.L["PLAN_STEPS"], 1, true), out)
            assert(out:find("1. Ejemplo: El comienzo [900001]", 1, true), out)
            assert(out:find("3. Ejemplo: El otro camino [900004]", 1, true), out)
        end)

        it("ventana: clic en un paso de '¿Qué falta?' abre su Ficha y '<' vuelve al plan", function()
            WoW.install({ level = 10 })
            ns = WoW.loadAddon()
            ns.MainFrame:OpenQuest(900004)
            ns.MainFrame:SetTab("plan")
            local stepBtn
            for _, f in ipairs(WoW.frames) do
                local d = rawget(f, "data")
                if type(d) == "table" and d.questId == 900001 and d.kind ~= "header" and f.scripts.OnClick then
                    stepBtn = f
                end
            end
            assert(stepBtn, "fila del paso 900001")
            stepBtn.scripts.OnClick(stepBtn, "LeftButton")
            assert.are.equal("info", ns.MainFrame:GetTab())
            ns.MainFrame:Back()
            assert.are.equal("plan", ns.MainFrame:GetTab())
        end)

        it("ventana: botón '¿Qué falta?' muestra el plan y '<' sin anterior lleva al inicio", function()
            WoW.install({ level = 10 })
            ns = WoW.loadAddon()
            ns.MainFrame:OpenQuest(900004)
            ns.MainFrame:ShowPlan()
            local rows = ns.MainFrame:GetRows()
            assert(rows[1].text:find(ns.L["PLAN_TITLE"]:sub(1, 8), 1, true), rows[1].text)
            ns.MainFrame:Back()
            local home = ns.MainFrame:GetRows()
            assert.are.equal(ns.L["HOME_TITLE"], home[1].text)
            local recent
            for _, r in ipairs(home) do if r.kind == "home" and r.questId == 900004 then recent = r end end
            assert(recent, "la misión abierta debería salir en 'vistas hace poco'")
        end)
    end)

    describe("seguimiento", function()
        local NL = string.char(10)
        local function chat() return table.concat(WoW.chat, NL) end

        before_each(function()
            WoW.install({ level = 10 })
            ns = WoW.loadAddon()
            WoW.chat = {}
        end)

        local function trackerText()
            local out = {}
            for _, line in ipairs(ns.Tracker:GetLines()) do out[#out + 1] = line.text end
            return table.concat(out, NL)
        end

        it("/qp track: el progreso va al panel; al chat solo 'ya puedes aceptarla' y el final", function()
            _G.SlashCmdList.QUESTPREREQ("track 900004")
            assert(chat():find("900004", 1, true), chat())
            assert.is_true(ns:IsTracking(900004))
            assert(ns.db.tracking["Tester-Reino"].list, "se guarda por personaje")
            assert(ns.Tracker:IsShown(), "el panel se muestra")
            assert(trackerText():find("0/3", 1, true), trackerText())
            assert(trackerText():find("Ejemplo: El comienzo", 1, true), "paso siguiente: " .. trackerText())

            WoW.chat = {}
            WoW.complete(900001)
            WoW.fire("QUEST_TURNED_IN", 900001, 0, 0)
            assert.are.equal(0, #WoW.chat, "sin avisos de paso en el chat: " .. chat())
            assert(trackerText():find("1/3", 1, true), trackerText())

            WoW.complete(900002)
            WoW.fire("QUEST_TURNED_IN", 900002, 0, 0)
            assert(chat():find(ns.L["TRACK_READY"]:sub(1, 10), 1, true), chat())
            assert(trackerText():find(ns.L["TRACKER_READY"], 1, true), trackerText())

            WoW.chat = {}
            WoW.complete(900004)
            WoW.fire("QUEST_TURNED_IN", 900004, 0, 0)
            assert(chat():find(ns.L["TRACK_TARGET_DONE"]:sub(1, 10), 1, true), chat())
            assert.is_false(ns:IsTracking(900004))
            assert.is_false(ns.Tracker:IsShown(), "sin misiones seguidas el panel se oculta")
        end)

        it("varias misiones a la vez; /qp untrack <ID> quita una y sin nada, todas", function()
            ns:Track(900004)
            ns:Track(900002)
            assert.are.equal(2, #ns:GetTracked())
            local blocks = {}
            for _, line in ipairs(ns.Tracker:GetLines()) do
                if line.kind == "title" then blocks[#blocks + 1] = line.questId end
            end
            assert.are.same({ 900004, 900002 }, blocks)
            WoW.chat = {}
            ns:Track(900004)
            assert(chat():find(ns.L["TRACK_ALREADY"]:sub(1, 6), 1, true), chat())
            _G.SlashCmdList.QUESTPREREQ("untrack 900004")
            assert.is_false(ns:IsTracking(900004))
            assert.is_true(ns:IsTracking(900002))
            _G.SlashCmdList.QUESTPREREQ("untrack")
            assert.are.equal(0, #ns:GetTracked())
        end)

        it("migra el seguimiento guardado con el formato antiguo", function()
            ns.db.tracking["Tester-Reino"] = { questId = 900004, keep = { [900001] = true }, ready = false }
            assert.is_true(ns:IsTracking(900004))
            assert.are.equal(900004, ns.db.tracking["Tester-Reino"].list[1].questId)
        end)

        it("/qp tracker oculta y muestra el panel; clic derecho en el título deja de seguir", function()
            ns:Track(900004)
            _G.SlashCmdList.QUESTPREREQ("tracker")
            assert.is_false(ns.Tracker:IsShown())
            _G.SlashCmdList.QUESTPREREQ("tracker")
            assert.is_true(ns.Tracker:IsShown())
            local titleBtn
            for _, f in ipairs(WoW.frames) do
                local d = rawget(f, "data")
                if type(d) == "table" and d.kind == "title" then titleBtn = f end
            end
            assert(titleBtn, "botón del título")
            titleBtn.scripts.OnClick(titleBtn, "LeftButton")
            assert.is_true(ns.MainFrame:IsShown())
            assert.are.equal("info", ns.MainFrame:GetTab())
            titleBtn.scripts.OnClick(titleBtn, "RightButton")
            assert.is_false(ns:IsTracking(900004))
        end)

        it("en combate espera a PLAYER_REGEN_ENABLED", function()
            ns:Track(900004)
            WoW.chat = {}
            local old = _G.InCombatLockdown
            _G.InCombatLockdown = function() return true end
            WoW.complete(900001)
            WoW.complete(900002)
            WoW.fire("QUEST_TURNED_IN", 900002, 0, 0)
            assert.are.equal(0, #WoW.chat)
            _G.InCombatLockdown = old
            WoW.fire("PLAYER_REGEN_ENABLED")
            assert(chat():find(ns.L["TRACK_READY"]:sub(1, 10), 1, true), chat())
        end)

        it("/qp untrack y /qp track sin argumentos", function()
            _G.SlashCmdList.QUESTPREREQ("track")
            assert(chat():find(ns.L["TRACK_NONE"], 1, true), chat())
            ns:Track(900004)
            WoW.chat = {}
            _G.SlashCmdList.QUESTPREREQ("track")
            assert(chat():find("0/3", 1, true), chat())
            _G.SlashCmdList.QUESTPREREQ("untrack")
            assert.are.equal(0, #ns:GetTracked())
        end)

        it("ventana: 'Seguir' muestra el progreso y los pasos hechos se tachan solos", function()
            ns.MainFrame:OpenQuest(900004)
            ns.MainFrame:SetTab("plan")
            ns.MainFrame:ToggleTrack()
            assert.is_true(ns:IsTracking(900004))
            WoW.complete(900001)
            WoW.fire("QUEST_TURNED_IN", 900001, 0, 0)
            local rows = ns.MainFrame:GetRows()
            local text = {}
            for _, r in ipairs(rows) do text[#text + 1] = r.text end
            text = table.concat(text, NL)
            assert(text:find(ns.L["PLAN_TRACKING"]:format(1, 3), 1, true), text)
            local doneRow
            for _, r in ipairs(rows) do if r.questId == 900001 then doneRow = r end end
            assert(doneRow and doneRow.done, "el paso entregado sigue en la lista, marcado")
            assert.are.equal("plan", ns.MainFrame:GetTab(), "no cambia de pestaña al refrescar")

            ns.MainFrame:TogglePlanByZone()
            rows = ns.MainFrame:GetRows()
            local found = false
            for _, r in ipairs(rows) do if r.text == ns.L["PLAN_STEPS_ZONE"] then found = true end end
            assert.is_true(found)
            ns.MainFrame:ToggleTrack()
            assert.is_false(ns:IsTracking(900004))
        end)
    end)

    describe("waypoints", function()
        local H = require("tests.helpers")
        local NL2 = string.char(10)
        local function chat() return table.concat(WoW.chat, NL2) end

        -- misión 500 la da Marshal (Bosque de Elwynn 42.5, 65); 501 la da alguien en una instancia
        local function load(extra)
            WoW.install({ level = 10, zones = { [12] = "Bosque de Elwynn" },
                          maps = { [1429] = { name = "Bosque de Elwynn", mapType = 3, parentMapID = 1415 },
                                   [1415] = { name = "Reinos del Este", mapType = 2, parentMapID = 947 } } })
            _G.LibQuestieDB = H.fakeQuestieDB({
                [500] = { name = "Con guía", startedBy = { { 601 } }, zoneOrSort = 12 },
                [501] = { name = "En mazmorra", startedBy = { { 602 } }, zoneOrSort = 1584 },
            }, { npcs = {
                [601] = { name = "Marshal", zoneID = 12, spawns = { [12] = { { 42.5, 65 } } } },
                [602] = { name = "Jefe", zoneID = 1584, spawns = { [1584] = { { -1, -1 } } } },
            } })
            if extra then extra() end
            ns = WoW.loadAddon()
            _G.LibQuestieDB = nil
            WoW.chat = {}
        end

        it("/qp way <ID>: chincheta del juego en el mapa de la zona, con flecha", function()
            load()
            _G.SlashCmdList.QUESTPREREQ("way 500")
            local p = WoW.userWaypoint
            assert(p, "sin chincheta: " .. chat())
            assert.are.equal(1429, p.uiMapID)
            assert.are.equal(0.425, p.x)
            assert.are.equal(0.65, p.y)
            assert.is_true(WoW.superTracked)
            assert(chat():find("Marshal (42.5, 65.0)", 1, true), chat())
        end)

        it("waypoint de un enlace de la ficha: NPC, objeto que suelta un NPC; facción o instancia, no", function()
            load(function()
                _G.LibQuestieDB.Item = H.fakeQuestieDB({}, { items = {
                    [801] = { name = "Garra", npcDrops = { 601 } },
                    [802] = { name = "Gema" },
                } }).Item
            end)
            local npc = ns:WaypointForLink({ kind = "npc", id = 601 })
            assert(npc, "sin punto para el NPC")
            assert.are.equal(12, npc.zoneId)
            local item = ns:WaypointForLink({ kind = "item", id = 801 })
            assert(item, "sin punto para el objeto que suelta 601")
            assert.are.equal(601, item.id)
            assert.is_nil(ns:WaypointForLink({ kind = "item", id = 802 }))
            assert.is_nil(ns:WaypointForLink({ kind = "faction", id = 529 }))
            -- una misión: donde está quien la da
            assert.are.equal(601, ns:WaypointForLink({ kind = "quest", id = 500 }).id)
            assert.is_nil(ns:WaypointForLink({ kind = "quest", id = 501 }))   -- la da alguien en una instancia
            assert.is_nil(ns:WaypointForLink({ kind = "npc", id = 602 }))   -- en instancia: sin coordenadas
            assert.is_nil(ns:WaypointForLink(nil))
            -- el punto sirve para ns:GoTo
            _G.SlashCmdList.QUESTPREREQ("way 500")
            WoW.userWaypoint = nil
            ns:GoTo({ item })
            assert.are.equal(1429, WoW.userWaypoint.uiMapID)
        end)

        it("zonas propias de QuestieDB sin nombre (10074 Reinos del Este) van al mapa fijado a mano", function()
            load()
            assert.are.equal(1415, ns:ResolveMap(10074))
            assert.are.equal(1429, ns:ResolveMap(12))
        end)

        it("con TomTom usa su API (0–1, sin guardar, en silencio, con flecha)", function()
            local added, removed = {}, 0
            load(function()
                _G.TomTom = {
                    AddWaypoint = function(_, m, x, y, opts)
                        local uid = { m, x, y, title = opts.title }
                        added[#added + 1] = { m = m, x = x, y = y, opts = opts }
                        return uid
                    end,
                    RemoveWaypoint = function() removed = removed + 1 end,
                    IsCrazyArrowEmpty = function() return true end,
                }
            end)
            _G.SlashCmdList.QUESTPREREQ("way 500")
            _G.SlashCmdList.QUESTPREREQ("way 500")
            _G.TomTom = nil
            assert.are.equal(2, #added)
            local a = added[1]
            assert.are.equal(1429, a.m)
            assert.are.equal(0.425, a.x)
            assert.are.equal("QuestPrereq", a.opts.from)
            assert.is_false(a.opts.persistent)
            assert.is_true(a.opts.silent)
            assert.is_true(a.opts.crazy)
            assert.are_not.equal(added[1].opts, added[2].opts, "una tabla de opciones por waypoint")
            assert.are.equal(1, removed, "quita el anterior antes de poner otro")
            assert.is_nil(WoW.userWaypoint, "con TomTom no usa la chincheta del juego")
        end)

        local function fakeTomTom(added)
            return {
                AddWaypoint = function(_, m, x, y) added[#added + 1] = { m = m, x = x, y = y }; return {} end,
                RemoveWaypoint = function() end,
                IsCrazyArrowEmpty = function() return true end,
            }
        end

        it("opción: con TomTom instalado se puede elegir la chincheta del juego (/qp waymode)", function()
            local added = {}
            load(function() _G.TomTom = fakeTomTom(added) end)
            _G.SlashCmdList.QUESTPREREQ("waymode juego")
            assert.is_false(ns.db.useTomTom)
            assert(chat():find(ns.L["WAYMODE_GAME"], 1, true), chat())
            _G.SlashCmdList.QUESTPREREQ("way 500")
            assert.are.equal(0, #added, "no usa TomTom")
            assert.are.equal(1429, WoW.userWaypoint.uiMapID)
            assert.is_false(ns:UseTomTom())

            WoW.userWaypoint = nil
            _G.SlashCmdList.QUESTPREREQ("waymode")   -- sin argumento: alterna
            assert.is_true(ns.db.useTomTom)
            _G.SlashCmdList.QUESTPREREQ("way 500")
            _G.TomTom = nil
            assert.are.equal(1, #added)
            assert.is_nil(WoW.userWaypoint)
        end)

        it("opción en el menú del juego: casilla ligada a QuestPrereqDB.useTomTom", function()
            load()
            assert.are.equal(1, #WoW.settings.categories)
            local cb = WoW.settings.checkboxes[1]
            assert.are.equal("useTomTom", cb.key)
            assert.are.equal(ns.db, cb.tbl)
            assert.are.equal("boolean", cb.vtype)
            cb:SetValue(false)
            assert.is_false(ns.db.useTomTom)
            _G.SlashCmdList.QUESTPREREQ("opciones")
            assert.are.equal(42, WoW.settings.opened)
        end)

        it("opciones de aspecto: escala de la ventana y escala/opacidad del panel de seguimiento", function()
            load()
            local byVar = {}
            for _, sl in ipairs(WoW.settings.sliders) do byVar[sl.variable] = sl end
            assert.are.equal(5, #WoW.settings.sliders)   -- idioma + 4 de aspecto
            assert.are.equal("number", byVar.QuestPrereq_Scale.vtype)
            assert.are.equal(ns.db.tracker, byVar.QuestPrereq_TrackerAlpha.tbl)
            assert.are.equal(1, byVar.QuestPrereq_Scale.options.label)

            _G.SlashCmdList.QUESTPREREQ("track 900004")
            byVar.QuestPrereq_TrackerScale:SetValue(1.2)
            byVar.QuestPrereq_TrackerAlpha:SetValue(0.3)
            local tf = ns.Tracker:GetFrame()
            assert.are.equal(1.2, tf.scale)
            assert.are.equal(0.3, tf.backdropColor[4])

            ns.MainFrame:Toggle()
            assert.are.equal(1, ns.MainFrame:GetFrame().scale)
            byVar.QuestPrereq_Scale:SetValue(0.8)
            assert.are.equal(0.8, ns.MainFrame:GetFrame().scale)
            -- valores raros del archivo guardado: recortados o el de fábrica
            byVar.QuestPrereq_Scale:SetValue(9)
            assert.are.equal(1.5, ns.MainFrame:GetFrame().scale)
            ns.db.tracker.alpha = "x"
            ns.Tracker:ApplyLook()
            assert.are.equal(0.9, tf.backdropColor[4])
        end)

        it("engranaje: menú propio dentro de la ventana, sin cerrarla", function()
            load()
            ns.MainFrame:Toggle()
            local gear = ns.MainFrame.optionsButton
            local menu = ns.Options.GetMenu()
            assert.is_false(menu:IsShown())
            gear:GetScript("OnClick")(gear)
            assert.is_true(menu:IsShown())
            assert.is_true(ns.MainFrame:GetFrame():IsShown(), "la ventana sigue abierta")

            -- escala de la ventana: +, se aplica y se ve el valor; la página del juego queda igual
            local row = menu.rows.scale
            assert.are.equal("1.00", row.value:GetText())
            row.plus:GetScript("OnClick")(row.plus)
            assert.are.equal(1.05, ns.db.scale)
            assert.are.equal(1.05, ns.MainFrame:GetFrame().scale)
            assert.are.equal("1.05", row.value:GetText())
            -- opacidad del panel: −, en porcentaje
            row = menu.rows.trackerAlpha
            row.minus:GetScript("OnClick")(row.minus)
            assert.are.equal(0.85, ns.db.tracker.alpha)
            assert.are.equal("85%", row.value:GetText())
            -- tope
            for _ = 1, 40 do menu.rows.trackerScale.plus:GetScript("OnClick")(menu.rows.trackerScale.plus) end
            assert.are.equal(1.5, ns.db.tracker.scale)
            -- casilla de TomTom
            local cb = menu.rows.useTomTom.check
            assert.is_true(cb:GetChecked())
            cb:GetScript("OnClick")(cb)
            assert.is_false(ns.db.useTomTom)
            assert.is_false(cb:GetChecked())
            -- otro clic en el engranaje lo cierra
            gear:GetScript("OnClick")(gear)
            assert.is_false(menu:IsShown())
            -- botón a la página del juego: esa sí cierra la ventana
            menu.gameButton:GetScript("OnClick")(menu.gameButton)
            assert.are.equal(42, WoW.settings.opened)
            assert.is_false(ns.MainFrame:GetFrame():IsShown())
        end)

        it("tamaño de letra: menú y página del juego; rehace los textos de la ventana", function()
            load()
            ns.MainFrame:OpenQuest(900004)
            local legendText = ns.MainFrame:GetTreeTools().legend.rows[1].text
            local before = legendText.fontSize
            ns.Options.ToggleMenu()
            local row = ns.Options.GetMenu().rows.fontSize
            assert.are.equal("0", row.value:GetText())
            row.plus:GetScript("OnClick")(row.plus)
            row.plus:GetScript("OnClick")(row.plus)
            assert.are.equal(2, ns.db.fontSize)
            assert.are.equal("+2", row.value:GetText())
            assert.are.equal(before + 2, legendText.fontSize)
            for _ = 1, 10 do row.minus:GetScript("OnClick")(row.minus) end
            assert.are.equal(-2, ns.db.fontSize, "tope por abajo")
            assert.are.equal(before - 2, legendText.fontSize)
            local slider
            for _, sl in ipairs(WoW.settings.sliders) do
                if sl.variable == "QuestPrereq_FontSize" then slider = sl end
            end
            assert(slider, "también en la página del juego")
            slider:SetValue(0)
            assert.are.equal(before, legendText.fontSize)
        end)

        it("menú propio sin la API de Settings: funciona igual", function()
            load(function() _G.Settings = nil end)
            ns.MainFrame:Toggle()
            local menu = ns.Options.GetMenu()
            ns.Options.ToggleMenu()
            menu.rows.scale.minus:GetScript("OnClick")(menu.rows.scale.minus)
            assert.are.equal(0.95, ns.db.scale)
            menu.gameButton:GetScript("OnClick")(menu.gameButton)
            assert(chat():find(ns.L["OPTIONS_UNAVAILABLE"], 1, true), chat())
            assert.is_true(ns.MainFrame:GetFrame():IsShown())
        end)

        it("sin la API de Settings el addon carga igual y /qp opciones lo dice", function()
            load(function() _G.Settings = nil end)
            _G.SlashCmdList.QUESTPREREQ("opciones")
            assert(chat():find(ns.L["OPTIONS_UNAVAILABLE"], 1, true), chat())
        end)

        it("sin coordenadas (instancia) lo dice y no pone nada", function()
            load()
            _G.SlashCmdList.QUESTPREREQ("way 501")
            assert.is_nil(WoW.userWaypoint)
            assert(chat():find(ns.L["WAY_WHY_nocoords"], 1, true), chat())
        end)

        it("en combate no hace nada", function()
            load()
            local old = _G.InCombatLockdown
            _G.InCombatLockdown = function() return true end
            ns:WayToQuest(500)
            _G.InCombatLockdown = old
            assert.is_nil(WoW.userWaypoint)
        end)

        it("/qp mapcheck cuenta las zonas con mapa", function()
            load()
            _G.SlashCmdList.QUESTPREREQ("mapcheck")
            -- 2 mapas; Marshal (Elwynn) con coordenadas y mapa; Jefe en instancia, sin coordenadas
            assert(chat():find(ns.L["MAPCHECK"]:format(2, 1, 1, 100, 1), 1, true), chat())
        end)

        it("ventana: clic en una fila 'Se consigue de' pone el waypoint", function()
            load()
            ns.MainFrame:OpenQuest(500)
            ns.MainFrame:SetTab("reqs")
            local starterRow
            for _, r in ipairs(ns.MainFrame:GetRows()) do if r.starter then starterRow = r end end
            assert(starterRow, "sin fila de quién la da")
            ns:GoTo({ starterRow.starter })
            assert.are.equal(1429, WoW.userWaypoint.uiMapID)
        end)

        it("seguimiento: al avanzar pone el waypoint al siguiente paso", function()
            load()
            ns:Track(500)
            WoW.userWaypoint = nil
            ns:WayToTracked()
            assert.are.equal(1429, WoW.userWaypoint.uiMapID)
        end)
    end)

    describe("wowhead", function()
        it("/qp wowhead <ID> abre la ventana con la URL lista para copiar", function()
            _G.SlashCmdList.QUESTPREREQ("wowhead 900004")
            assert.is_true(ns.MainFrame:IsShown())
            local box = ns.MainFrame.copyBox
            assert.are.equal("https://www.wowhead.com/forever/quest=900004", box:GetText())
            assert.is_true(box:IsShown())
            assert(ns.MainFrame:GetRows()[1].text:find("900004", 1, true))
        end)

        it("el cuadro es de solo lectura y Escape lo cierra", function()
            ns.MainFrame:ShowLink(900002)
            local box = ns.MainFrame.copyBox
            box:SetText("basura")
            box:GetScript("OnTextChanged")(box, true)
            assert.are.equal("https://www.wowhead.com/forever/quest=900002", box:GetText())
            box:GetScript("OnEscapePressed")(box)
            assert.is_false(box:IsShown())
        end)

        it("al navegar a otra misión se cierra el cuadro", function()
            ns.MainFrame:ShowLink(900002)
            ns.MainFrame:OpenQuest(900001, true)
            assert.is_false(ns.MainFrame.copyBox:IsShown())
        end)
    end)

    describe("tooltip", function()
        local function fakeTooltip()
            local t = { lines = {}, shown = 0 }
            function t:AddLine(text) self.lines[#self.lines + 1] = text end
            function t:Show() self.shown = self.shown + 1 end
            return t
        end

        it("se registra para el tipo Quest y añade el resumen", function()
            local calls = WoW.tooltipPostCalls[23]
            assert.are.equal(1, #calls)
            local tt = fakeTooltip()
            calls[1](tt, { id = 900003 })
            assert(tt.lines[1]:find("QuestPrereq", 1, true))
            assert.are.equal(1, tt.shown)
        end)

        it("ignora datos sin id y respeta /qp tooltip", function()
            local cb = WoW.tooltipPostCalls[23][1]
            local tt = fakeTooltip()
            cb(tt, {})
            cb(tt, nil)
            _G.SlashCmdList.QUESTPREREQ("tooltip")
            cb(tt, { id = 900003 })
            assert.are.equal(0, #tt.lines)
        end)

        it("clic en un enlace de misión del chat añade el resumen a ItemRefTooltip", function()
            local tt = _G.ItemRefTooltip
            WoW.clickLink("questie:900003:Player-1-0000")
            assert(tt.lines[1] and tt.lines[1]:find("QuestPrereq", 1, true), "sin resumen")
            assert.are.equal(1, tt.shown)
            local n = #tt.lines
            WoW.clickLink("questie:900003:Player-1-0000")        -- misma misión ya resumida: no duplica
            assert.are.equal(n, #tt.lines)
            tt.hooks.OnHide(tt)                                   -- al cerrarse se puede volver a añadir
            tt.lines = {}
            WoW.clickLink("|Hquest:900003:10|h[x]|h")
            assert(tt.lines[1], "sin resumen tras cerrar")
        end)

        it("no toca el tooltip con otros enlaces, Mayús+clic o tooltip cerrado", function()
            local tt = _G.ItemRefTooltip
            tt.lines = {}
            WoW.clickLink("item:16846:0:0")
            assert.are.equal(0, #tt.lines)
            WoW.modified = true
            WoW.clickLink("quest:900003:10")
            WoW.modified = false
            assert.are.equal(0, #tt.lines)
            tt.visible = false
            WoW.clickLink("quest:900003:10")
            assert.are.equal(0, #tt.lines)
        end)

        it("el post-call de tipo Quest no toca ItemRefTooltip (evita duplicados)", function()
            local tt = _G.ItemRefTooltip
            tt.lines = {}
            WoW.tooltipPostCalls[23][1](tt, { id = 900003 })
            assert.are.equal(0, #tt.lines)
        end)

        it("QuestIdFromLink acepta enlace completo o fragmento", function()
            assert.are.equal(53370, ns.Tooltip.QuestIdFromLink("|cffffff00|Hquest:53370:-1:110:120:3|h[Hour]|h|r"))
            assert.are.equal(40746, ns.Tooltip.QuestIdFromLink("quest:40746:113"))
            assert.are.equal(3528, ns.Tooltip.QuestIdFromLink("|Hquestie:3528:Player-1234-ABCD|h[El dios Hakkar]|h"))
            assert.is_nil(ns.Tooltip.QuestIdFromLink("item:16846"))
            assert.is_nil(ns.Tooltip.QuestIdFromLink(nil))
        end)

        it("la traza de diagnóstico solo escribe con debug y no repite", function()
            local trace = WoW.tooltipPostCalls["ALL"][1]
            WoW.chat = {}
            trace(nil, { type = 2, id = 5 })
            assert.are.equal(0, #WoW.chat)
            ns.db.debug = true
            trace(nil, { type = 0, id = 9411 })   -- objeto: se ignora
            trace(nil, { type = 1, id = 133 })    -- hechizo: se ignora
            trace(nil, { type = 23, id = 900003 })
            trace(nil, { type = 23, id = 900003 })
            ns.db.debug = false
            assert.are.equal(1, #WoW.chat)
            assert(WoW.chat[1]:find("tipo=23 id=900003", 1, true))
        end)
    end)

    it("bloquea en combate", function()
        WoW.install({ inCombat = true })
        ns = WoW.loadAddon()
        WoW.chat = {}
        _G.SlashCmdList.QUESTPREREQ("ejemplo")
        assert(table.concat(WoW.chat, "\n"):find("combate", 1, true))
    end)
end)
