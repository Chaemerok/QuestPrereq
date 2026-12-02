local _, ns = ...

--[[
Agrupa los resultados de una búsqueda por línea de misiones. Lua PURO (testeable).

  Chains.Group(ids, getPrereqs, getBreadcrumbOf, maxNodes) -> { {id, depth, root}, ... }
      ids             : resultados en orden de relevancia
      getPrereqs(id)  : lista de previas (preAll + preAny) o nil
      getBreadcrumbOf : function(id) -> misión a la que lleva (breadcrumb) o nil   (opcional)
      maxNodes        : tope de misiones recorridas hacia atrás por resultado (def. 300)

Un resultado R es la "final" de un bloque si ningún otro resultado depende de él. Debajo de R van, con
depth = 1, los resultados que llevan a R (previas a cualquier distancia, aunque las intermedias no salgan en
la búsqueda, y breadcrumbs), en orden de la cadena: primero los que tienen menos previas.
Una previa común a varias finales va solo con la primera. Los bloques siguen el orden de su mejor resultado.

Recorrido por ID con `seen` (hay ciclos en las bases de datos; ver CLAUDE.md sobre árboles compartidos).
]]

local Chains = {}
ns.Chains = Chains

local DEFAULT_MAX = 300

--- Previas (a cualquier distancia) de `id`: conjunto y cuántas son.
local function ancestors(id, getPrereqs, crumbsTo, maxNodes)
    local seen, count = {}, 0
    local queue, head = { id }, 1
    while head <= #queue and count < maxNodes do
        local cur = queue[head]
        head = head + 1
        local links = getPrereqs(cur)
        local crumbs = crumbsTo[cur]
        for pass = 1, 2 do
            local list = pass == 1 and links or crumbs
            for _, p in ipairs(list or {}) do
                if p ~= id and not seen[p] and count < maxNodes then
                    seen[p] = true
                    count = count + 1
                    queue[#queue + 1] = p
                end
            end
        end
    end
    return seen, count
end

function Chains.Group(ids, getPrereqs, getBreadcrumbOf, maxNodes)
    ids = ids or {}
    maxNodes = maxNodes or DEFAULT_MAX
    local index = {}
    for i, id in ipairs(ids) do index[id] = index[id] or i end

    -- breadcrumbs entre los resultados: misión destino → breadcrumbs que llevan a ella
    local crumbsTo = {}
    if getBreadcrumbOf then
        for _, id in ipairs(ids) do
            local target = getBreadcrumbOf(id)
            if target then
                crumbsTo[target] = crumbsTo[target] or {}
                table.insert(crumbsTo[target], id)
            end
        end
    end

    local anc, ancCount = {}, {}
    for _, id in ipairs(ids) do
        if not anc[id] then anc[id], ancCount[id] = ancestors(id, getPrereqs, crumbsTo, maxNodes) end
    end

    -- ¿m lleva a r? (y no al revés: en un ciclo los dos son finales)
    local function leadsTo(m, r)
        return m ~= r and anc[r][m] and not anc[m][r]
    end

    local roots, parentOf = {}, {}
    for _, m in ipairs(ids) do
        local isRoot = true
        for _, r in ipairs(ids) do
            if leadsTo(m, r) then isRoot = false break end
        end
        if isRoot and not parentOf[m] then
            roots[#roots + 1] = m
            parentOf[m] = m
        end
    end
    -- cada previa va con la primera final (por relevancia) a la que lleva
    for _, m in ipairs(ids) do
        if not parentOf[m] then
            for _, r in ipairs(roots) do
                if leadsTo(m, r) then parentOf[m] = r break end
            end
        end
    end

    local groups = {}
    for _, r in ipairs(roots) do groups[r] = { root = r, best = index[r], children = {}, has = {} } end
    for _, m in ipairs(ids) do
        local r = parentOf[m]
        if r and r ~= m and groups[r] and not groups[r].has[m] then
            local g = groups[r]
            g.has[m] = true
            g.children[#g.children + 1] = m
            if index[m] < g.best then g.best = index[m] end
        end
    end

    local ordered = {}
    for _, r in ipairs(roots) do ordered[#ordered + 1] = groups[r] end
    table.sort(ordered, function(a, b) return a.best < b.best end)

    local out = {}
    for _, g in ipairs(ordered) do
        out[#out + 1] = { id = g.root, depth = 0, root = g.root }
        local kids = {}
        for i = 1, #g.children do kids[i] = g.children[i] end
        table.sort(kids, function(a, b)
            if ancCount[a] ~= ancCount[b] then return ancCount[a] < ancCount[b] end
            return index[a] < index[b]
        end)
        for _, k in ipairs(kids) do out[#out + 1] = { id = k, depth = 1, root = g.root } end
    end
    return out
end
