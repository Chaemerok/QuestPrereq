local _, ns = ...

--[[
Evaluación de requisitos. Lua PURO: no llama a la API de WoW.

Evaluate(quest, player, provider) -> result

  quest    : quest normalizado (ver CLAUDE.md)
  player   : objeto con GetLevel, GetRaceId, GetClassId, GetFaction, IsQuestCompleted, IsQuestInLog (opcional),
             GetSkill, GetSkillName, GetReputation, GetFactionName  (Game/PlayerState.lua o un mock)
  provider : proveedor compuesto (para resolver nombres y la cadena de misiones previas)

result = {
  quest       = quest,
  alreadyDone = bool|nil,
  inLog       = bool|nil,               -- ya está en el registro de misiones

  status      = true | false | nil      -- nil = algún requisito desconocido y ninguno fallido
  state       = "done"|"active"|"available"|"blocked"|"unknown" (icono; ver Requirements.Status)
  checks      = { {kind=..., ok=true|false|nil, ...datos...}, ... },
  chain       = nodo raíz del árbol de misiones previas (ver buildChain)
  starters    = quién la da y dónde (Logic/Starters.lua), si está cargado
}

Estado triple: true = cumple, false = no cumple, nil = no se puede saber.
]]

local Requirements = {}
ns.Requirements = Requirements

Requirements.MAX_DEPTH = 30

--- ¿Está activo el bit n (1-based) de mask? Sin depender de la librería bit.
local function hasBit(mask, n)
    return math.floor(mask / 2 ^ (n - 1)) % 2 == 1
end
Requirements.HasBit = hasBit

-- OJO: los estados pueden ser nil, así que las listas llevan su tamaño en `.n`
-- (ipairs se pararía en el primer nil y perderíamos los "desconocidos").

--- Combina estados triples con AND.
local function all(states)
    local unknown = false
    for i = 1, states.n or #states do
        local s = states[i]
        if s == false then return false end
        if s == nil then unknown = true end
    end
    if unknown then return nil end
    return true
end

--- Combina estados triples con OR.
local function any(states)
    local unknown = false
    for i = 1, states.n or #states do
        local s = states[i]
        if s == true then return true end
        if s == nil then unknown = true end
    end
    if unknown then return nil end
    return false
end

Requirements.All, Requirements.Any = all, any

--- cond ? value : nil  respetando false (evita la trampa `a and false or nil`).
local function ifKnown(known, value)
    if known == nil then return nil end
    return value
end

local function questName(provider, id)
    if provider and provider.GetQuestName then return provider:GetQuestName(id) end
    local q = provider and provider:GetQuest(id)
    return q and q.name or ("#" .. tostring(id))
end

---------------------------------------------------------------------------
-- Árbol de misiones previas
---------------------------------------------------------------------------
--[[
nodo = {
  id, name, completed (bool|nil), inLog (bool|nil, si el jugador expone IsQuestInLog),
  status  = "done"|"active"|"available"|"blocked"|"unknown" (ver Requirements.Status),
  allowed = false si raza o clase no lo permiten (para ocultar alternativas imposibles),
  groups = {                     -- grupos de prerequisitos de esta misión
    { mode = "all"|"any", ok = bool|nil, children = {nodo, ...} },
  },
  cycle = true|nil,              -- ya visitado en esta rama → se corta
  truncated = true|nil,          -- se alcanzó MAX_DEPTH
  missing = true|nil,            -- el proveedor no conoce esta misión
}
]]
--[[
Cada misión se construye UNA vez y su nodo se reutiliza en todas las ramas donde aparece (el árbol
es en realidad un grafo). Antes se recorría cada camino por separado y en cadenas muy entrelazadas
("Mea Culpa, Lord Valthalak") el número de nodos crecía de forma exponencial y colgaba el juego.
Quien recorra el árbol debe tenerlo en cuenta: un mismo nodo puede aparecer bajo varios padres.
  visiting : misiones en el camino actual (para detectar ciclos; esos nodos no se guardan en memo)
  memo     : misiones ya construidas
]]
local function buildChain(id, provider, player, visiting, memo, depth)
    if memo[id] then return memo[id] end
    local node = {
        id = id,
        name = questName(provider, id),
        completed = player.IsQuestCompleted(id),
        groups = {},
    }
    if player.IsQuestInLog then node.inLog = player.IsQuestInLog(id) end

    if visiting[id] then node.cycle = true; return node end
    if depth > Requirements.MAX_DEPTH then node.truncated = true; return node end

    local quest = provider and provider:GetQuest(id)
    if not quest then
        node.missing = true
        node.status = "unknown"
        memo[id] = node
        return node
    end
    node.status, node.allowed = Requirements.Status(quest, player, provider)

    visiting[id] = true
    -- Si la misión ya está completada no hace falta expandir su cadena,
    -- pero la expandimos igualmente para que el usuario vea la historia completa.
    for _, spec in ipairs({ { "all", quest.preAll }, { "any", quest.preAny } }) do
        local mode, ids = spec[1], spec[2]
        if ids and #ids > 0 then
            local group = { mode = mode, children = {} }
            local states = { n = #ids }
            for i, preId in ipairs(ids) do
                local child = buildChain(preId, provider, player, visiting, memo, depth + 1)
                group.children[i] = child
                states[i] = child.completed
            end
            if mode == "all" then group.ok = all(states) else group.ok = any(states) end
            node.groups[#node.groups + 1] = group
        end
    end
    visiting[id] = nil
    memo[id] = node
    return node
end
Requirements.BuildChain = function(id, provider, player)
    return buildChain(id, provider, player, {}, {}, 0)
end

---------------------------------------------------------------------------
-- Comprobaciones individuales
---------------------------------------------------------------------------
local function checkLevel(quest, player)
    if not quest.minLevel or quest.minLevel <= 1 then return nil end
    local lvl = player.GetLevel()
    return { kind = "level", required = quest.minLevel, current = lvl,
             ok = ifKnown(lvl, lvl and lvl >= quest.minLevel) }
end

local function checkMask(kind, mask, currentId)
    if not mask then return nil end
    return { kind = kind, mask = mask, current = currentId,
             ok = ifKnown(currentId, currentId and hasBit(mask, currentId)) }
end

--- quest.races es un conjunto { [raceId] = true }: cada proveedor traduce su propia
--- codificación (p.ej. la máscara de QuestieDB, donde Skyborne usa los bits 32/33).
local function checkRace(quest, player)
    if not quest.races then return nil end
    local raceId = player.GetRaceId()
    return { kind = "race", races = quest.races, current = raceId,
             ok = ifKnown(raceId, raceId ~= nil and quest.races[raceId] == true) }
end

local function checkFaction(quest, player)
    if not quest.faction then return nil end
    local f = player.GetFaction()
    return { kind = "faction", required = quest.faction, current = f,
             ok = ifKnown(f, f == quest.faction) }
end

local function checkQuestList(kind, ids, player, provider, wantCompleted, combine)
    if not ids or #ids == 0 then return nil end
    local items, states = {}, { n = #ids }
    for i, id in ipairs(ids) do
        local done = player.IsQuestCompleted(id)
        local ok
        if done == nil then ok = nil elseif wantCompleted then ok = done else ok = not done end
        items[i] = { id = id, name = questName(provider, id), completed = done, ok = ok }
        states[i] = ok
    end
    return { kind = kind, quests = items, ok = combine(states) }
end

local function checkSkill(quest, player)
    if not quest.skill then return nil end
    local cur = player.GetSkill(quest.skill.id)
    return { kind = "skill", skillId = quest.skill.id, name = player.GetSkillName(quest.skill.id),
             required = quest.skill.value, current = cur,
             ok = ifKnown(cur, cur and cur >= quest.skill.value) }
end

local function checkRep(kind, rep, player)
    if not rep then return nil end
    local cur = player.GetReputation(rep.factionId)
    local ok = nil
    if cur then
        if kind == "repMin" then ok = cur >= rep.value else ok = cur < rep.value end
    end
    return { kind = kind, factionId = rep.factionId, name = player.GetFactionName(rep.factionId),
             required = rep.value, current = cur, ok = ok }
end

---------------------------------------------------------------------------
-- API pública
---------------------------------------------------------------------------
--- Comprobaciones de una misión (sin el árbol de previas).
local function computeChecks(quest, player, provider)
    local checks = {}
    local function add(c) if c then checks[#checks + 1] = c end end

    add(checkLevel(quest, player))
    add(checkRace(quest, player))
    add(checkMask("class", quest.classes, player.GetClassId()))
    add(checkFaction(quest, player))
    add(checkQuestList("preAll", quest.preAll, player, provider, true, all))
    add(checkQuestList("preAny", quest.preAny, player, provider, true, any))
    add(checkQuestList("exclusive", quest.exclusiveTo, player, provider, false, all))
    add(checkSkill(quest, player))
    add(checkRep("repMin", quest.repMin, player))
    add(checkRep("repMax", quest.repMax, player))

    local states = { n = #checks }
    for i, c in ipairs(checks) do states[i] = c.ok end
    return checks, all(states)
end

--- Comprobaciones de una misión sin construir su árbol (las usa Plan para los bloqueos de cada paso).
function Requirements.Checks(quest, player, provider)
    return (computeChecks(quest, player, provider))
end

--- ¿Lo permiten raza y clase? false solo si alguna de las dos falla con seguridad.
local function allowedFor(checks)
    for _, c in ipairs(checks) do
        if (c.kind == "race" or c.kind == "class") and c.ok == false then return false end
    end
    return true
end

--- Estado de una misión para listas e iconos, SIN construir su árbol de previas:
---   "done" completada | "active" en el registro | "available" cumple todo | "blocked" falla algo
---   | "unknown" no se puede saber.  Segundo valor: si raza y clase lo permiten.
function Requirements.Status(quest, player, provider)
    local checks, status = computeChecks(quest, player, provider)
    local allowed = allowedFor(checks)
    if player.IsQuestCompleted(quest.id) == true then return "done", allowed end
    if player.IsQuestInLog and player.IsQuestInLog(quest.id) == true then return "active", allowed end
    if status == true then return "available", allowed end
    if status == false then return "blocked", allowed end
    return "unknown", allowed
end

function Requirements.Evaluate(quest, player, provider)
    local checks, status = computeChecks(quest, player, provider)
    local result = {
        quest = quest,
        alreadyDone = player.IsQuestCompleted(quest.id),
        checks = checks,
        status = status,
        state = (Requirements.Status(quest, player, provider)),
        chain = Requirements.BuildChain(quest.id, provider, player),
    }
    -- true si ya está en el registro: el juego dejó aceptarla, así que cualquier [X] es un dato dudoso.
    -- (if explícito: `f() or nil` convertiría un false en nil)
    if player.IsQuestInLog then
        result.inLog = player.IsQuestInLog(quest.id)
    end
    -- Quién da la misión y dónde (Logic/Starters.lua; opcional para poder testear Requirements solo).
    if ns.Starters then result.starters = ns.Starters.Describe(quest, provider, player) end
    if quest.breadcrumbOf then
        result.breadcrumbOf = { id = quest.breadcrumbOf, name = questName(provider, quest.breadcrumbOf) }
    end
    return result
end

---------------------------------------------------------------------------
-- Nº de previas pendientes (para las tarjetas de la lista): misiones distintas sin completar que
-- hacen falta antes de esta. En un "UNA de" cuenta la alternativa más corta (0 si alguna está hecha).
-- `memo` se puede compartir entre llamadas de una misma lista.
---------------------------------------------------------------------------
local function pendingSet(id, provider, player, memo, visiting)
    if memo[id] then return memo[id] end
    if visiting[id] then return {} end -- ciclo en los datos
    visiting[id] = true
    local set = {}
    local quest = provider and provider:GetQuest(id)
    local function addWithChain(p)
        set[p] = true
        for k in pairs(pendingSet(p, provider, player, memo, visiting)) do set[k] = true end
    end
    if quest then
        for _, p in ipairs(quest.preAll or {}) do
            if player.IsQuestCompleted(p) ~= true then addWithChain(p) end
        end
        local alternatives = quest.preAny
        if alternatives and #alternatives > 0 then
            local done = false
            for _, p in ipairs(alternatives) do
                if player.IsQuestCompleted(p) == true then done = true end
            end
            if not done then
                local best, bestSize
                for _, p in ipairs(alternatives) do
                    local size = 1
                    for _ in pairs(pendingSet(p, provider, player, memo, visiting)) do size = size + 1 end
                    if best == nil or size < bestSize or (size == bestSize and p < best) then best, bestSize = p, size end
                end
                addWithChain(best)
            end
        end
    end
    visiting[id] = nil
    memo[id] = set
    return set
end

function Requirements.PendingPrereqs(questId, provider, player, memo)
    local n = 0
    for _ in pairs(pendingSet(questId, provider, player, memo or {}, {})) do n = n + 1 end
    return n
end

