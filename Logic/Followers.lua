local _, ns = ...

--[[
Misiones que van DESPUÉS de una (las que la tienen como previa). Lua PURO (testeable).
Las bases de datos solo guardan las previas de cada misión; para ir hacia delante hace falta un índice
inverso de toda la base, que se construye por tramos (Step) para no congelar el juego.

  Followers.NewIndex(ids, getPrereqs) -> idx       getPrereqs(id) -> { preAll = {..}, preAny = {..} } | nil
  Followers.Step(idx, budget) -> done              procesa hasta `budget` misiones
  Followers.Get(idx, id) -> { ids } | nil          misiones que tienen a `id` como previa
  Followers.Collect(startId, getFollowers, maxNodes) -> { ends = {ids ordenados}, count, truncated }
      ends = finales de la cadena: misiones alcanzables hacia delante que ya no tienen siguientes.
      Vacío si `startId` no tiene siguientes. truncated = se pasó de maxNodes (def. 60) misiones.
Recorridos con `seen` (hay ciclos en las bases de datos).
]]

local Followers = {}
ns.Followers = Followers

local DEFAULT_MAX = 60

function Followers.NewIndex(ids, getPrereqs)
    return { ids = ids or {}, pos = 1, map = {}, done = false, getPrereqs = getPrereqs }
end

function Followers.Step(idx, budget)
    if idx.done then return true end
    local ids = idx.ids
    local last = math.min(#ids, idx.pos + (budget or 2000) - 1)
    for i = idx.pos, last do
        local id = ids[i]
        local p = idx.getPrereqs(id)
        if p then
            for _, list in ipairs({ p.preAll or {}, p.preAny or {} }) do
                for _, pre in ipairs(list) do
                    local bucket = idx.map[pre]
                    if not bucket then bucket = {}; idx.map[pre] = bucket end
                    if bucket[#bucket] ~= id then bucket[#bucket + 1] = id end
                end
            end
        end
    end
    idx.pos = last + 1
    if idx.pos > #ids then idx.done = true end
    return idx.done
end

function Followers.Get(idx, id)
    return idx and idx.map[id]
end

function Followers.Collect(startId, getFollowers, maxNodes)
    maxNodes = maxNodes or DEFAULT_MAX
    local seen, count, ends = { [startId] = true }, 0, {}
    local queue, head = { startId }, 1
    local truncated = false
    while head <= #queue do
        local cur = queue[head]
        head = head + 1
        local next = getFollowers(cur)
        local any = false
        for _, f in ipairs(next or {}) do
            if f ~= startId then any = true end
            if not seen[f] then
                seen[f] = true
                count = count + 1
                if count > maxNodes then
                    truncated = true
                    break
                end
                queue[#queue + 1] = f
            end
        end
        if truncated then break end
        if not any and cur ~= startId then ends[#ends + 1] = cur end
    end
    table.sort(ends)
    return { ends = ends, count = count, truncated = truncated }
end
