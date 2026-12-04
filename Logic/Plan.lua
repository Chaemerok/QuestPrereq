local _, ns = ...

--[[
"¿Qué me falta?": orden sugerido de misiones para desbloquear la objetivo. Lua PURO (testeable).

Plan.Build(result, provider, player, opts) -> plan
  result   : lo que devuelve Requirements.Evaluate (usa result.chain y result.checks)
  provider : para leer el nivel mínimo y quién da cada paso (opcional)
  player   : zona de cada paso y bloqueos de cada paso (opcional)
  opts     : { keep = {[id]=true} } pasos de un seguimiento que se conservan aunque ya estén hechos

plan = {
  steps    = { step, ... },   -- en orden: cada misión después de sus requisitos; la objetivo al final
  next     = step|nil,        -- siguiente paso a hacer (requisitos hechos; mejor si ya se puede aceptar)
  blockers = { blocker, ... },-- lo que bloquea la objetivo y no es una misión (ver Plan.Blockers)
  done     = true|nil,        -- la objetivo ya está completada
  blocked  = true|nil,        -- hay una misión excluyente completada: la objetivo ya no es posible
  impossible = true|nil,      -- raza, clase o facción no lo permiten
  unknown  = true|nil,        -- algún paso sin datos (ciclo, profundidad máxima o desconocido para la BD)
}
step = { id, name, minLevel, inLog, unknown, alternatives (nº de opciones si salió de un "UNA de"), target,
         starter (el primero de Starters.Describe, si hay), deps (IDs de pasos que van antes),
         status (Requirements.Status), done (solo con opts.keep), blockers (los suyos, si fallan) }

Plan.OrderByZone(steps) -> los mismos pasos agrupados por zona sin romper el orden de requisitos.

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


---------------------------------------------------------------------------
-- Bloqueos que no son misiones (nivel, profesión, reputación, raza, clase, facción)
---------------------------------------------------------------------------
local QUEST_KINDS = { preAll = true, preAny = true, exclusive = true }
-- No se arreglan jugando: la misión nunca será para este personaje.
local PERMANENT = { race = true, class = true, faction = true }

--- Comprobaciones que fallan (o no se pueden saber) y no son misiones, con cuánto falta.
--- blocker = { kind, ok (false|nil), required, current, name, missing (nº que falta | nil), permanent }
function Plan.Blockers(checks)
    local out = {}
    for _, c in ipairs(checks or {}) do
        if c.ok ~= true and not QUEST_KINDS[c.kind] then
            local b = { kind = c.kind, ok = c.ok, required = c.required, current = c.current, name = c.name,
                        permanent = PERMANENT[c.kind] or nil }
            if c.ok == false and type(c.required) == "number" and type(c.current) == "number"
                and (c.kind == "level" or c.kind == "skill" or c.kind == "repMin") then
                b.missing = c.required - c.current
            end
            out[#out + 1] = b
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Construcción del plan
---------------------------------------------------------------------------
--- Alternativa de un "UNA de". Si se sigue la misión (ctx.keep), se mantiene la que ya estaba en el
--- plan aunque ahora esté completada: así la lista "se marca sola" en vez de perder el paso.
--- Con ctx.withDone (opts.withDone: TODAS las previas hechas se quedan como pasos hechos, para saber en qué
--- paso de la cadena está la misión), la alternativa que se hizo.
local function pickAlternative(group, ctx)
    local kept, anyDone
    for _, child in ipairs(group.children) do
        if child.completed == true then
            if ctx.keep[child.id] or ctx.withDone then return child end
            anyDone = true
        elseif ctx.keep[child.id] then
            kept = kept or child
        end
    end
    if anyDone then return nil end -- cumplido con otra alternativa: no hay paso que mostrar
    return kept or choose(group, ctx.memo)
end

local function stepBlockers(ctx, quest)
    if not (quest and ctx.player and ns.Requirements and ns.Requirements.Checks) then return nil end
    local list = Plan.Blockers(ns.Requirements.Checks(quest, ctx.player, ctx.provider))
    if #list > 0 then return list end
    return nil
end

--- Recorrido en post-orden: primero los requisitos, después la propia misión.
local function emit(node, plan, ctx, alternatives, isTarget)
    local done = node.completed == true
    if done and not isTarget and not ctx.keep[node.id] and not ctx.withDone then return end
    -- ya emitida (y con ella toda su cadena): los nodos se comparten entre ramas, no se recorre otra vez
    if ctx.emitted[node.id] then return end
    local deps = {}
    local function visit(child, alts)
        emit(child, plan, ctx, alts, false)
        if ctx.emitted[child.id] then deps[#deps + 1] = child.id end
    end
    if not isUnknown(node) then
        for _, group in ipairs(node.groups or {}) do
            if group.mode == "all" then
                for _, child in ipairs(group.children) do visit(child, nil) end
            else
                local child = pickAlternative(group, ctx)
                if child then
                    local n = #group.children
                    visit(child, n > 1 and n or nil)
                end
            end
        end
    end
    if ctx.emitted[node.id] then return end
    ctx.emitted[node.id] = true
    local provider = ctx.provider
    local quest = provider and provider.GetQuest and provider:GetQuest(node.id)
    local step = {
        id = node.id, name = node.name, minLevel = quest and quest.minLevel or nil,
        inLog = node.inLog or nil, alternatives = alternatives, deps = deps,
        status = done and "done" or node.status,
    }
    if done then step.done = true end
    if isUnknown(node) then step.unknown = true; plan.unknown = true end
    if quest and ns.Starters then step.starter = ns.Starters.Describe(quest, provider, ctx.player)[1] end
    if not done then step.blockers = stepBlockers(ctx, quest) end
    if isTarget then step.target = true end
    plan.steps[#plan.steps + 1] = step
end

--- Primer paso pendiente con sus requisitos (misiones) hechos; entre ellos, mejor uno que ya se pueda
--- aceptar o esté en el registro.
local function findNext(steps)
    local done = {}
    for _, s in ipairs(steps) do if s.done then done[s.id] = true end end
    local first
    for _, s in ipairs(steps) do
        if not s.done then
            local ready = true
            for _, d in ipairs(s.deps or {}) do
                if not done[d] then ready = false; break end
            end
            if ready then
                if s.status == "available" or s.status == "active" then return s end
                first = first or s
            end
        end
    end
    return first
end

--- opts.keep = { [questId] = true }: pasos de un plan anterior (seguimiento) que se conservan aunque
--- ya estén completados, marcados con step.done. opts.withDone = true: todas las previas hechas se quedan
--- (el botón "Cadena" del registro de misiones cuenta así en qué paso de la cadena está la misión).
function Plan.Build(result, provider, player, opts)
    local plan = { steps = {}, blockers = Plan.Blockers(result.checks) }
    for _, c in ipairs(result.checks or {}) do
        if c.kind == "exclusive" and c.ok == false then plan.blocked = true end
    end
    for _, b in ipairs(plan.blockers) do
        if b.permanent and b.ok == false then plan.impossible = true end
    end
    if result.alreadyDone then
        plan.done = true
        return plan
    end
    if result.chain then
        local ctx = { emitted = {}, memo = {}, provider = provider, player = player,
                      keep = opts and opts.keep or {}, withDone = opts and opts.withDone or false }
        emit(result.chain, plan, ctx, nil, true)
    end
    plan.next = findNext(plan.steps)
    return plan
end

--- Pasos hechos y total (para el seguimiento).
function Plan.Progress(plan)
    local done = 0
    for _, s in ipairs(plan.steps) do if s.done then done = done + 1 end end
    return done, #plan.steps
end

--- IDs de los pasos como conjunto (para guardar el seguimiento).
function Plan.StepIds(plan)
    local set = {}
    for _, s in ipairs(plan.steps) do set[s.id] = true end
    return set
end

---------------------------------------------------------------------------
-- Agrupar por zona
---------------------------------------------------------------------------
local function zoneKey(step)
    return step.starter and step.starter.zoneId or false
end

--- Reordena los pasos para viajar menos SIN romper el orden de requisitos: entre los pasos listos
--- (requisitos ya colocados) se prefiere uno de la misma zona que el anterior; si no hay, el primero
--- del orden sugerido. Devuelve una lista nueva; no toca plan.steps.
function Plan.OrderByZone(steps)
    local index = {}
    for i, s in ipairs(steps) do index[s.id] = i end
    local placed, out = {}, {}
    local zone = nil
    local function ready(s)
        for _, d in ipairs(s.deps or {}) do
            if index[d] and not placed[index[d]] then return false end
        end
        return true
    end
    while #out < #steps do
        local same, first
        for i, s in ipairs(steps) do
            if not placed[i] and ready(s) then
                first = first or i
                if zone ~= nil and zoneKey(s) == zone then same = i; break end
            end
        end
        local pick = same or first
        if not pick then -- dependencias en ciclo: se coloca el primero que falte
            for i = 1, #steps do
                if not placed[i] then pick = i; break end
            end
        end
        placed[pick] = true
        out[#out + 1] = steps[pick]
        zone = zoneKey(steps[pick])
    end
    return out
end
