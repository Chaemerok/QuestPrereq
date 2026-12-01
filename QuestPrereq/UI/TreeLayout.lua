local _, ns = ...

--[[
Disposición del diagrama de misiones previas. Lua PURO (testeable): solo calcula filas y columnas;
UI/MainFrame.lua dibuja las cajas y las líneas.

TreeLayout.Build(chain) -> layout
  chain : nodo raíz de Requirements.BuildChain (o result.chain)

layout = {
  nodes = { node, ... },
  edges = { { from = índice, to = índice }, ... },   -- de la previa (arriba) a la que la necesita (abajo)
  rows, cols,                                        -- tamaño de la rejilla
}
node = { kind = "target"|"quest"|"any", id, name, completed, inLog, unknown, row, col }
  "any" = nodo de unión de un grupo "UNA de" con varias opciones.

Reglas:
  - Previas arriba, objetivo abajo: fila = (profundidad máxima - profundidad), con la profundidad
    del CAMINO MÁS LARGO desde el objetivo (así todas las líneas bajan).
  - Una misión compartida por varias ramas es un solo nodo con varias líneas.
  - Una misión completada o sin datos es una hoja (no se despliega su historia).
  - Columnas: hojas en orden, cada padre en la media de sus hijos; después, en cada fila, se separan
    los nodos que se pisen (mínimo una columna).
]]

local TreeLayout = {}
ns.TreeLayout = TreeLayout

local function isUnknown(node)
    return node.cycle or node.truncated or node.missing
end

function TreeLayout.Build(chain)
    local nodes, edges = {}, {}
    local byQuest = {}       -- questId → índice (para no repetir misiones)
    local primary = {}       -- índice → hijos colocados por primera vez bajo él (para las columnas)
    local edgeSeen = {}

    local function addNode(n)
        nodes[#nodes + 1] = n
        primary[#nodes] = {}
        return #nodes
    end

    local function addEdge(from, to)
        local key = from .. ">" .. to
        if edgeSeen[key] then return end
        edgeSeen[key] = true
        edges[#edges + 1] = { from = from, to = to }
    end

    local build -- recursiva

    -- Coloca un hijo bajo `parent`: devuelve su índice y lo apunta como hijo "primario" si es nuevo.
    local function attach(child, parent)
        local idx, isNew = build(child, false)
        addEdge(idx, parent)
        if isNew then table.insert(primary[parent], idx) end
    end

    build = function(node, isTarget)
        -- un nodo "ciclo" es una repetición dentro de su propia rama: hoja aparte (si se reutilizara
        -- el nodo existente se crearía un ciclo en el diagrama)
        if not node.cycle and byQuest[node.id] then return byQuest[node.id], false end
        local idx = addNode({
            kind = isTarget and "target" or "quest",
            id = node.id, name = node.name,
            completed = node.completed == true, inLog = node.inLog == true or nil,
            unknown = isUnknown(node) and true or nil,
        })
        if not node.cycle then byQuest[node.id] = idx end

        local expand = isTarget or (node.completed ~= true and not isUnknown(node))
        if expand then
            for _, group in ipairs(node.groups or {}) do
                if group.mode == "any" and #group.children > 1 then
                    local j = addNode({ kind = "any" })
                    addEdge(j, idx)
                    table.insert(primary[idx], j)
                    for _, child in ipairs(group.children) do attach(child, j) end
                else
                    for _, child in ipairs(group.children) do attach(child, idx) end
                end
            end
        end
        return idx, true
    end

    local root = build(chain, true)

    -- Profundidad = camino más largo desde el objetivo (relajación; el grafo no tiene ciclos).
    local depth = { [root] = 0 }
    local changed = true
    local guard = 0
    while changed and guard <= #nodes do
        changed = false
        guard = guard + 1
        for _, e in ipairs(edges) do
            local d = depth[e.to]
            if d and (depth[e.from] == nil or depth[e.from] < d + 1) then
                depth[e.from] = d + 1
                changed = true
            end
        end
    end
    local maxDepth = 0
    for i = 1, #nodes do
        if (depth[i] or 0) > maxDepth then maxDepth = depth[i] or 0 end
    end
    for i, n in ipairs(nodes) do n.row = maxDepth - (depth[i] or 0) end

    -- Columnas: hojas en orden de recorrido, padres en la media de sus hijos primarios.
    local nextLeaf = 0
    local function place(i)
        local kids = primary[i]
        if #kids == 0 then
            nodes[i].col = nextLeaf
            nextLeaf = nextLeaf + 1
            return
        end
        local sum = 0
        for _, k in ipairs(kids) do
            place(k)
            sum = sum + nodes[k].col
        end
        nodes[i].col = sum / #kids
    end
    place(root)

    -- Separar nodos que se pisan en la misma fila.
    local byRow = {}
    for _, n in ipairs(nodes) do
        byRow[n.row] = byRow[n.row] or {}
        table.insert(byRow[n.row], n)
    end
    local maxCol = 0
    for _, list in pairs(byRow) do
        table.sort(list, function(a, b) return a.col < b.col end)
        for i = 2, #list do
            if list[i].col < list[i - 1].col + 1 then list[i].col = list[i - 1].col + 1 end
        end
        if list[#list].col > maxCol then maxCol = list[#list].col end
    end

    return { nodes = nodes, edges = edges, rows = maxDepth + 1, cols = math.floor(maxCol) + 1 }
end
