local _, ns = ...

--[[
"¿Qué me falta?": orden sugerido de misiones para desbloquear la objetivo. Lua PURO (testeable).

Plan.Build(result, provider, player) -> plan
  result   : lo que devuelve Requirements.Evaluate (usa result.chain y result.checks)
  provider : para leer el nivel mínimo y quién da cada paso (opcional)
  player   : para el nombre de la zona de cada paso (opcional; Logic/Starters.lua)

plan = {
  steps   = { step, ... },   -- en orden: cada misión después de sus requisitos; la objetivo al final
  done    = true|nil,        -- la objetivo ya está completada
  blocked = true|nil,        -- hay una misión excluyente completada: la objetivo ya no es posible
  unknown = true|nil,        -- algún paso sin datos (ciclo, profundidad máxima o desconocido para la BD)
}
step = { id, name, minLevel, inLog, unknown, alternatives (nº de opciones si salió de un "UNA de"), target,
         starter (el primero de Starters.Describe, si hay) }

Reglas:
  - Las misiones completadas no salen; una misión compartida por varias ramas sale una vez.
  - En un grupo "UNA de" ya cumplido no se añade nada. Si no, se elige la alternativa con menos pasos
    pendientes; en empate, la que ya está en el registro, y después la de menor ID (resultado estable).
]]

local Plan = {}
ns.Plan = Plan

local function isUnknown(node)
    return node.cycle or node.truncated or node.missing
end

--- Nº de pasos pendientes para completar `node` (0 si ya está completada). `memo` por nodo:
--- el árbol puede repetir subárboles y choose() pregunta varias veces por los mismos.
local function cost(node, memo)
    if memo[node] then return memo[node] end
    local total
    if node.completed == true then
        total = 0
    elseif isUnknown(node) then
        total = 1
    else
        total = 1
        for _, group in ipairs(node.groups or {}) do
            if group.mode == "all" then
                for _, child in ipairs(group.children) do total = total + cost(child, memo) end
            else
                local best = nil
                for _, child in ipairs(group.children) do
                    local c = cost(child, memo)
                    if best == nil or c < best then best = c end
                end
                total = total + (best or 0)
            end
        end
    end
    memo[node] = total
    return total
end

--- ¿Es `a` (con coste ca) mejor opción que `b` (coste cb)? Menos pasos > en el registro > menor ID.
local function better(a, ca, b, cb)
    if ca ~= cb then return ca < cb end
    local la, lb = a.inLog == true, b.inLog == true
    if la ~= lb then return la end
    return a.id < b.id
end

--- Mejor alternativa de un grupo "UNA de", o nil si el grupo ya está cumplido.
local function choose(group, memo)
    local best, bestCost
    for _, child in ipairs(group.children) do
        if child.completed == true then return nil end
        local c = cost(child, memo)
        if best == nil or better(child, c, best, bestCost) then best, bestCost = child, c end
    end
    return best
end

--- Alternativa que elegiría el plan en un grupo "UNA de" (nil si ya está cumplido). La usa el árbol
--- en modo "solo ruta sugerida" (UI/TreeLayout.lua).
function Plan.ChooseAlternative(group)
    return choose(group, {})
end

local function minLevelOf(provider, id)
    local q = provider and provider.GetQuest and provider:GetQuest(id)
    return q and q.minLevel or nil
end

--- Recorrido en post-orden: primero los requisitos, después la propia misión.
local function emit(node, plan, ctx, alternatives, isTarget)
    if node.completed == true and not isTarget then return end
    -- ya emitida (y con ella toda su cadena): los nodos se comparten entre ramas, no se recorre otra vez
    if ctx.emitted[node.id] then return end
    if not isUnknown(node) then
        for _, group in ipairs(node.groups or {}) do
            if group.mode == "all" then
                for _, child in ipairs(group.children) do
                    emit(child, plan, ctx, nil, false)
                end
            else
                local child = choose(group, ctx.memo)
                if child then
                    local n = #group.children
                    emit(child, plan, ctx, n > 1 and n or nil, false)
                end
            end
        end
    end
    if ctx.emitted[node.id] then return end
    ctx.emitted[node.id] = true
    local step = {
        id = node.id, name = node.name, minLevel = minLevelOf(ctx.provider, node.id),
        inLog = node.inLog or nil, alternatives = alternatives,
    }
    if isUnknown(node) then step.unknown = true; plan.unknown = true end
    local provider = ctx.provider
    if ns.Starters and provider and provider.GetQuest then
        local quest = provider:GetQuest(node.id)
        if quest then step.starter = ns.Starters.Describe(quest, provider, ctx.player)[1] end
    end
    if isTarget then step.target = true end
    plan.steps[#plan.steps + 1] = step
end

function Plan.Build(result, provider, player)
    local plan = { steps = {} }
    for _, c in ipairs(result.checks or {}) do
        if c.kind == "exclusive" and c.ok == false then plan.blocked = true end
    end
    if result.alreadyDone then
        plan.done = true
        return plan
    end
    if result.chain then
        emit(result.chain, plan, { emitted = {}, memo = {}, provider = provider, player = player }, nil, true)
    end
    return plan
end
