local _, ns = ...

--[[
Seguimiento de varias misiones objetivo. Lua PURO (testeable).

Estado guardado por personaje (QuestPrereqDB.tracking["Nombre-Reino"]):
  state = { list = { entry, ... } }                 -- en el orden en que se añadieron
  entry = { questId, keep = {[id]=true}, ready = bool }
  (formato antiguo, una sola misión: { questId, keep, ready } → Tracking.Normalize lo migra)

Tracking.Update(entry, result, plan, turnedIn) -> events
  Compara el estado nuevo con el guardado, actualiza entry.ready y entry.keep y devuelve lo que ha pasado:
  { kind = "done" }      la objetivo está completada (hay que quitarla)
  { kind = "blocked" }   una excluyente la hace imposible (hay que quitarla)
  { kind = "ready" }     ya se puede aceptar la objetivo (antes no)
  { kind = "step", step, done, total }   un paso del plan se acaba de entregar

Tracking.View(entry, result, plan, provider, player) -> lo que pinta el panel (UI/Tracker.lua):
  { id, name, status, state (Requirements.Status de la objetivo), done, total, ready, impossible, unknown,
    blockers = { blocker, ... } | nil,        -- los que fallan (Plan.Blockers), sin los que no se saben
    next = { id, name, target, inLog, starter, objectives = {{text, finished}} | nil,
             complete (todos los objetivos hechos), ender (a quién se entrega, si complete) } | nil }
]]

local Tracking = {}
ns.Tracking = Tracking

Tracking.MAX = 5

--- Estado guardado → { list = {...} }. Acepta nil y el formato antiguo de una sola misión.
function Tracking.Normalize(saved)
    if type(saved) ~= "table" then return { list = {} } end
    if type(saved.list) == "table" then return saved end
    if saved.questId then
        return { list = { { questId = saved.questId, keep = saved.keep or {}, ready = saved.ready } } }
    end
    return { list = {} }
end

function Tracking.Find(state, questId)
    for i, e in ipairs(state.list) do
        if e.questId == questId then return e, i end
    end
    return nil
end

--- Añade una misión. @return entry | nil, "dup"|"max"
function Tracking.Add(state, questId, keep, ready)
    if Tracking.Find(state, questId) then return nil, "dup" end
    if #state.list >= Tracking.MAX then return nil, "max" end
    local entry = { questId = questId, keep = keep or {}, ready = ready == true }
    state.list[#state.list + 1] = entry
    return entry
end

--- Quita una misión. @return la entrada quitada o nil.
function Tracking.Remove(state, questId)
    local entry, i = Tracking.Find(state, questId)
    if i then table.remove(state.list, i) end
    return entry
end

function Tracking.Update(entry, result, plan, turnedIn)
    local events = {}
    if result.alreadyDone then
        events[1] = { kind = "done" }
        return events
    end
    if plan.blocked then
        events[1] = { kind = "blocked" }
        return events
    end
    local done, total = ns.Plan.Progress(plan)
    for _, step in ipairs(plan.steps) do
        if step.done and turnedIn and turnedIn[step.id] then
            events[#events + 1] = { kind = "step", step = step, done = done, total = total }
        end
    end
    local ready = result.status == true
    if ready and not entry.ready then events[#events + 1] = { kind = "ready" } end
    entry.ready = ready
    -- pasos nuevos (p.ej. otra alternativa de un "UNA de") pasan a formar parte del seguimiento
    for id in pairs(ns.Plan.StepIds(plan)) do entry.keep[id] = true end
    return events
end

local function allFinished(objectives)
    if not (objectives and objectives[1]) then return false end
    for _, o in ipairs(objectives) do
        if not o.finished then return false end
    end
    return true
end

--- Primer quien recoge la misión con datos (Starters.Describe sobre details.enders), o nil.
local function findEnder(questId, provider, player)
    if not (provider and provider.GetQuestDetails and ns.Starters) then return nil end
    local details = provider:GetQuestDetails(questId)
    if not (details and details.enders) then return nil end
    return ns.Starters.Describe({ starters = details.enders }, provider, player)[1]
end

function Tracking.View(entry, result, plan, provider, player)
    local q = result.quest
    local done, total = ns.Plan.Progress(plan)
    local view = {
        id = entry.questId, name = q and q.name or ("#" .. tostring(entry.questId)),
        status = result.status, done = done, total = total,
        ready = result.status == true or nil,
        impossible = plan.impossible, unknown = plan.unknown,
    }
    -- icono de estado: el de la propia objetivo en el plan (Requirements.Status)
    for _, s in ipairs(plan.steps) do
        if s.target then view.state = s.status end
    end
    local blockers = {}
    for _, b in ipairs(plan.blockers or {}) do
        if b.ok == false then blockers[#blockers + 1] = b end
    end
    if blockers[1] then view.blockers = blockers end

    local step = plan.next
    if step then
        local nxt = { id = step.id, name = step.name, target = step.target, inLog = step.inLog,
                      starter = step.starter }
        if step.inLog and player and player.GetQuestProgress then
            nxt.objectives = player.GetQuestProgress(step.id)
            if allFinished(nxt.objectives) then
                nxt.complete = true
                nxt.ender = findEnder(step.id, provider, player)
            end
        end
        view.next = nxt
    end
    return view
end
