local WoW = require("tests.mocks.wow")

-- Rediseño (fase 2): Requisitos como lista de comprobación con progreso, ¿Qué falta? con pasos numerados,
-- franja de estado en la lista y el árbol.
describe("Ventana: lista de comprobación y pasos", function()
    local ns

    local function open(questId, tab, completed)
        WoW.install({ level = 10, completed = completed or { 900001, 900002 } })
        ns = WoW.loadAddon()
        ns.MainFrame:OpenQuest(questId, false, tab)
        return ns.MainFrame:GetRows()
    end

    local function shownRows()
        local pool = ns.MainFrame:GetRowButtons()
        local out = {}
        for _, b in ipairs(pool) do
            if b:IsShown() then out[#out + 1] = b end
        end
        return out
    end

    it("Requisitos: fila de progreso tras la cabecera, que no se pinta", function()
        local rows = open(900004, "reqs")
        assert.are.equal("header", rows[1].kind)
        assert.are.equal("progress", rows[2].kind)
        assert.are.equal(rows[2].total, rows[2].done)   -- nivel 10 y la previa hecha: todo cumplido
        local pool = ns.MainFrame:GetRowButtons()
        assert.is_false(pool[1]:IsShown())
        assert.is_true(pool[2].bar:IsShown())
        assert.is_true(pool[2].barFill:IsShown())
    end)

    it("Requisitos: casilla de color en cada requisito, sin el icono de texto", function()
        open(900004, "reqs")
        local boxes = 0
        for _, b in ipairs(shownRows()) do
            local row = b.data
            if row.kind == "check" then
                assert.is_true(b.box:IsShown())
                assert.are.equal(row.text, b.label:GetText())
                boxes = boxes + 1
            elseif row.kind == "progress" or row.kind == "verdict" then
                assert.is_false(b.box:IsShown())
            end
        end
        assert.is_true(boxes > 0)
    end)

    it("¿Qué falta?: pasos con insignia numerada y progreso", function()
        local rows = open(900004, "plan", { 900001 })
        local progress
        for _, r in ipairs(rows) do if r.kind == "progress" then progress = r end end
        assert(progress, "falta la fila de progreso")
        local steps = 0
        for _, b in ipairs(shownRows()) do
            if b.data.kind == "step" then
                steps = steps + 1
                assert.is_true(b.badge:IsShown())
                assert.are.equal(b.data.plain, b.label:GetText())
                if b.data.stepState ~= "done" then
                    assert.are.equal(tostring(b.data.num), b.badge.num:GetText())
                end
            end
        end
        assert.are.equal(progress.total, steps)
    end)

    it("lista de resultados y árbol: franja del color del estado", function()
        open(900004, "tree")
        local _, nodes = ns.MainFrame:GetRowButtons()
        local striped = 0
        for _, box in ipairs(nodes) do
            if box:IsShown() and box.node.kind ~= "any" then
                assert.is_true(box.stripe:IsShown())
                striped = striped + 1
            end
        end
        assert.is_true(striped > 0)
        ns.MainFrame:Search("Ejemplo", true)
        for _, r in ipairs(ns.MainFrame:GetMatchRows()) do
            if r.kind == "match" then assert(r.status, "fila sin estado") end
        end
    end)
end)
