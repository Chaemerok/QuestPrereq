local _, ns = ...

--[[
Disposición del diagrama de misiones previas. Lua PURO (testeable): solo calcula filas, columnas y
recorridos de las líneas; UI/MainFrame.lua dibuja.

TreeLayout.Build(chain, opts) -> layout
  chain : nodo raíz de Requirements.BuildChain (o result.chain)
  opts  : {
    hideNotAllowed = true,   -- en los "UNA de", ocultar alternativas que la raza/clase no permite
    route = false,           -- solo la ruta sugerida: en cada "UNA de", la alternativa del plan
    mergeVariants = (por defecto = hideNotAllowed), -- en los "UNA de", las alternativas con el mismo
                             -- nombre (variantes por clase/raza) se dibujan como UNA caja "×N"
    targetId = id,           -- la misión elegida (kind "target"); por defecto, la raíz
  }

Cadena entera: chain puede ser una raíz VIRTUAL { virtual = true, groups = {{ mode = "all", children = {finales} }} }
que une los finales de la cadena (Logic/Followers.lua). Se añade como nodo kind "virtual" en la última fila, que
no cuenta en `rows` y no se dibuja (tampoco sus líneas). En ese modo se despliegan también las completadas: si
no, la misión elegida podría quedar escondida detrás de una ya hecha.

layout = {
  nodes = { node, ... },
  edges = { { from, to, via = { {col, row}, ... } }, ... },  -- de la previa (arriba) a la que la necesita
  rows, cols,                                               -- tamaño de la rejilla
  hiddenAlternatives = n,                                   -- alternativas ocultadas por raza/clase o ruta
}
node = { kind = "target"|"quest"|"any", id, name, completed, inLog, status, unknown, row, col,
         variants = n | nil, noneAllowed = true | nil }
  "any" = nodo de unión de un grupo "UNA de" con varias opciones.
  variants = caja que agrupa n variantes con el mismo nombre (id = la más relevante: hecha, en el registro,
  permitida...); noneAllowed = ninguna de ellas la permite tu raza/clase.

TreeLayout.Route(layout, geom) -> { { from, to, points = { {x, y}, ... } }, ... }
  Líneas EN CODO (en píxeles): cada tramo de una fila a la siguiente baja, cruza en horizontal por el hueco
  entre las dos filas y vuelve a bajar, con las esquinas achaflanadas. Las líneas que llegan a la misma caja
  comparten el tramo horizontal (como un organigrama); las que llegan a cajas distintas y se solaparían van a
  alturas distintas del hueco ("carriles"). geom = {
    center(col, row) -> x, y      centro de una celda
    halfH(node) -> media altura de la caja (0 en los puntos intermedios)
    rowTop(row) -> y del borde de arriba de las cajas de esa fila
    gap         hueco vertical entre filas (px)
    chamfer     tamaño del chaflán de las esquinas (px; por defecto 4)
  }

Algoritmo (Sugiyama simplificado):
  1. Grafo: una misión compartida es un solo nodo; una completada o sin datos es una hoja.
  2. Filas: camino más largo desde el objetivo (previas arriba, objetivo abajo; todas las líneas bajan).
  3. Puntos intermedios: una línea que salta k filas pasa por k-1 puntos, uno por fila, que se ordenan
     como si fueran nodos estrechos (así la línea no atraviesa cajas).
  4. Orden dentro de cada fila: baricentro de los vecinos, en pasadas alternas hacia abajo y hacia arriba
     (reduce los cruces).
  5. Columnas: cada elemento se acerca a la media de sus vecinos sin romper el orden ni solaparse.
]]

local TreeLayout = {}
ns.TreeLayout = TreeLayout

local SWEEPS = 6           -- pasadas de reducción de cruces
local ALIGN_PASSES = 4     -- pasadas de centrado
local WIDTH = { quest = 1, target = 1, any = 0.5, dummy = 0.35, virtual = 0 } -- anchura relativa (columnas)

local function isUnknown(node)
    return node.cycle or node.truncated or node.missing
end

--- Hijos de un grupo que se dibujan, según las opciones. Devuelve la lista y cuántos se ocultaron.
local function visibleChildren(group, opts)
    local children = group.children
    if group.mode ~= "any" or #children < 2 then return children, 0 end
    if opts.route and ns.Plan and ns.Plan.ChooseAlternative then
        local chosen = ns.Plan.ChooseAlternative(group)
        if chosen then return { chosen }, #children - 1 end
    end
    if opts.hideNotAllowed ~= false then
        local allowed = {}
        for _, c in ipairs(children) do
            if c.allowed ~= false then allowed[#allowed + 1] = c end
        end
        if #allowed > 0 and #allowed < #children then return allowed, #children - #allowed end
    end
    return children, 0
end

--- Agrupa las alternativas con el mismo nombre: devuelve entradas (nodo o { variants = {nodos} }).
local function mergeByName(children)
    local entries, byName = {}, {}
    for _, c in ipairs(children) do
        local key = c.name
        local e = key and byName[key]
        if e then
            if not e.variants then
                local first = e.node
                e.node, e.variants = nil, { first }
            end
            table.insert(e.variants, c)
        else
            e = { node = c }
            entries[#entries + 1] = e
            if key then byName[key] = e end
        end
    end
    return entries
end

--- La variante que representa al grupo: hecha > en el registro > permitida > la primera.
local function representative(list)
    local function find(pred)
        for _, n in ipairs(list) do
            if pred(n) then return n end
        end
    end
    return find(function(n) return n.completed == true end)
        or find(function(n) return n.inLog == true end)
        or find(function(n) return n.allowed ~= false and not isUnknown(n) end)
        or list[1]
end

function TreeLayout.Build(chain, opts)
    opts = opts or {}
    local nodes, edges = {}, {}
    local byQuest, primary, edgeSeen = {}, {}, {}
    local hidden = 0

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

    local build, buildVariants
    local function attach(entry, parent)
        local idx, isNew
        if entry.variants then
            idx, isNew = buildVariants(entry.variants)
        else
            idx, isNew = build(entry.node, false)
        end
        addEdge(idx, parent)
        if isNew then table.insert(primary[parent], idx) end
    end

    local merge = opts.mergeVariants
    if merge == nil then merge = opts.hideNotAllowed ~= false end

    -- Dibuja los grupos de previas de los nodos `owners` colgando de `idx`.
    local function expandGroups(owners, idx)
        for _, owner in ipairs(owners) do
            for _, group in ipairs(owner.groups or {}) do
                local children, nHidden = visibleChildren(group, opts)
                hidden = hidden + nHidden
                local entries
                if merge and group.mode == "any" and #children > 1 then
                    entries = mergeByName(children)
                    for _, e in ipairs(entries) do
                        if e.variants then hidden = hidden + #e.variants - 1 end
                    end
                else
                    entries = {}
                    for k, c in ipairs(children) do entries[k] = { node = c } end
                end
                if group.mode == "any" and #entries > 1 then
                    local j = addNode({ kind = "any" })
                    addEdge(j, idx)
                    table.insert(primary[idx], j)
                    for _, e in ipairs(entries) do attach(e, j) end
                else
                    for _, e in ipairs(entries) do attach(e, idx) end
                end
            end
        end
    end

    local virtualMode = chain and chain.virtual == true
    build = function(node, isTarget)
        if node.virtual then
            local v = addNode({ kind = "virtual" })
            expandGroups({ node }, v)
            return v, true
        end
        -- un nodo "ciclo" es una repetición dentro de su propia rama: hoja aparte
        if not node.cycle and byQuest[node.id] then return byQuest[node.id], false end
        local selected
        if opts.targetId then selected = node.id == opts.targetId else selected = isTarget end
        local idx = addNode({
            kind = selected and "target" or "quest",
            id = node.id, name = node.name, status = node.status,
            completed = node.completed == true, inLog = node.inLog == true or nil,
            unknown = isUnknown(node) and true or nil,
        })
        if not node.cycle then byQuest[node.id] = idx end

        local expand = isTarget or (node.completed ~= true and not isUnknown(node))
            or (virtualMode and not isUnknown(node))
        if expand then expandGroups({ node }, idx) end
        return idx, true
    end

    -- Caja que agrupa variantes con el mismo nombre; sus previas son las de todas las variantes.
    buildVariants = function(list)
        local ids = {}
        for k, n in ipairs(list) do ids[k] = n.id end
        table.sort(ids)
        local key = "v:" .. table.concat(ids, ",")
        if byQuest[key] then return byQuest[key], false end
        local rep = representative(list)
        local anyAllowed = false
        for _, n in ipairs(list) do
            if n.allowed ~= false then anyAllowed = true end
        end
        local idx = addNode({
            kind = "quest", id = rep.id, name = rep.name, status = rep.status,
            completed = rep.completed == true, inLog = rep.inLog == true or nil,
            unknown = isUnknown(rep) and true or nil,
            variants = #list, noneAllowed = (not anyAllowed) or nil,
        })
        byQuest[key] = idx
        if rep.completed ~= true then
            local owners = {}
            for _, n in ipairs(list) do
                if not isUnknown(n) then owners[#owners + 1] = n end
            end
            expandGroups(owners, idx)
        end
        return idx, true
    end

    local root = build(chain, true)

    -- 2. Filas: camino más largo desde el objetivo.
    local depth = { [root] = 0 }
    local changed, guard = true, 0
    while changed and guard <= #nodes do
        changed, guard = false, guard + 1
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

    -- Elementos que se ordenan por filas: nodos reales + puntos intermedios de las líneas largas.
    -- items[k] = { kind, row, node = índice | nil, up = {items}, down = {items} }
    local items = {}
    local function addItem(kind, row, nodeIdx)
        local it = { kind = kind, row = row, node = nodeIdx, up = {}, down = {} }
        items[#items + 1] = it
        return it
    end
    local itemOf = {}
    for i, n in ipairs(nodes) do itemOf[i] = addItem(n.kind, n.row, i) end
    local function link(a, b) -- a arriba, b abajo
        table.insert(a.down, b)
        table.insert(b.up, a)
    end

    -- 3. Puntos intermedios.
    for _, e in ipairs(edges) do
        local a, b = itemOf[e.from], itemOf[e.to]
        e.points = {}
        local prev = a
        for r = a.row + 1, b.row - 1 do
            local d = addItem("dummy", r)
            link(prev, d)
            table.insert(e.points, d)
            prev = d
        end
        link(prev, b)
    end

    -- Orden inicial: recorrido en profundidad desde el objetivo (como el árbol "natural").
    local rows = {}
    for r = 0, maxDepth do rows[r] = {} end
    local seen = {}
    local function visit(it)
        if seen[it] then return end
        seen[it] = true
        table.insert(rows[it.row], it)
        -- primero los hijos primarios (orden de la cadena), después el resto de vecinos de arriba
        if it.node then
            for _, k in ipairs(primary[it.node]) do
                -- el hijo primario puede estar a varias filas: se entra por su cadena de puntos
                for _, up in ipairs(it.up) do
                    local target = up
                    while target.kind == "dummy" do target = target.up[1] end
                    if target.node == k then visit(up) end
                end
            end
        end
        for _, up in ipairs(it.up) do visit(up) end
    end
    visit(itemOf[root])
    for _, it in ipairs(items) do
        if not seen[it] then visit(it) end
    end
    local function renumber(list)
        for i, it in ipairs(list) do it.pos = i end
    end
    for r = 0, maxDepth do renumber(rows[r]) end

    -- 4. Reducción de cruces: baricentro alternando hacia abajo y hacia arriba.
    local function bary(it, side)
        local list = it[side]
        if #list == 0 then return it.pos end
        local sum = 0
        for _, o in ipairs(list) do sum = sum + o.pos end
        return sum / #list
    end
    local function sortRow(list, side)
        for _, it in ipairs(list) do it.key = bary(it, side) end
        table.sort(list, function(x, y)
            if x.key ~= y.key then return x.key < y.key end
            return x.pos < y.pos
        end)
        renumber(list)
    end
    for s = 1, SWEEPS do
        if s % 2 == 1 then
            for r = 1, maxDepth do sortRow(rows[r], "up") end
        else
            for r = maxDepth - 1, 0, -1 do sortRow(rows[r], "down") end
        end
    end

    -- 5. Columnas: posición inicial = orden; después cada elemento hacia la media de sus vecinos.
    local function gap(a, b) return (WIDTH[a.kind] + WIDTH[b.kind]) / 2 end
    for r = 0, maxDepth do
        local x = 0
        for i, it in ipairs(rows[r]) do
            if i > 1 then x = x + gap(rows[r][i - 1], it) end
            it.x = x
        end
    end
    local function place(list, side)
        for _, it in ipairs(list) do
            local nb = it[side]
            if #nb > 0 then
                local sum = 0
                for _, o in ipairs(nb) do sum = sum + o.x end
                it.want = sum / #nb
            else
                it.want = it.x
            end
        end
        -- izquierda → derecha sin solaparse; después se desplaza la fila entera para que, de media,
        -- cada elemento quede donde quiere (si no, las filas se irían corriendo a la derecha)
        local drift = 0
        for i, it in ipairs(list) do
            it.x = it.want
            if i > 1 then it.x = math.max(it.x, list[i - 1].x + gap(list[i - 1], it)) end
            drift = drift + (it.want - it.x)
        end
        drift = drift / #list
        for _, it in ipairs(list) do it.x = it.x + drift end
    end
    for _ = 1, ALIGN_PASSES do
        for r = 1, maxDepth do place(rows[r], "up") end
        for r = maxDepth - 1, 0, -1 do place(rows[r], "down") end
    end

    -- Normalizar a columnas >= 0.
    local minX, maxX = math.huge, -math.huge
    for _, it in ipairs(items) do
        if it.x < minX then minX = it.x end
        if it.x > maxX then maxX = it.x end
    end
    for _, it in ipairs(items) do it.x = it.x - minX end
    for i, n in ipairs(nodes) do n.col = itemOf[i].x end
    for _, e in ipairs(edges) do
        e.via = {}
        for k, d in ipairs(e.points) do e.via[k] = { col = d.x, row = d.row } end
        e.points = nil
    end

    return {
        nodes = nodes, edges = edges,
        rows = virtualMode and maxDepth or (maxDepth + 1), cols = math.floor(maxX - minX + 1e-9) + 1,
        hiddenAlternatives = hidden,
    }
end

--- Carriles: los tramos horizontales que acaban en el mismo sitio (key) se juntan; los de sitios distintos que
--- se solapan en horizontal van a carriles distintos (reparto de intervalos, de izquierda a derecha).
local function assignLanes(spans)
    local groups, byKey = {}, {}
    for _, sp in ipairs(spans) do
        local g = byKey[sp.key]
        if not g then
            g = { key = sp.key, xmin = sp.xmin, xmax = sp.xmax }
            byKey[sp.key] = g
            groups[#groups + 1] = g
        else
            g.xmin, g.xmax = math.min(g.xmin, sp.xmin), math.max(g.xmax, sp.xmax)
        end
    end
    table.sort(groups, function(a, b)
        if a.xmin ~= b.xmin then return a.xmin < b.xmin end
        return tostring(a.key) < tostring(b.key)
    end)
    local laneEnd = {}   -- carril → x donde acaba su último tramo
    for _, g in ipairs(groups) do
        local lane = 1
        while laneEnd[lane] and laneEnd[lane] >= g.xmin - 4 do lane = lane + 1 end
        laneEnd[lane] = g.xmax
        g.lane = lane
    end
    return byKey, #laneEnd
end

function TreeLayout.Route(layout, geom)
    local chamfer = geom.chamfer or 4
    local nodes = layout.nodes
    -- 1. Tramos: de un punto de una fila al de la fila siguiente.
    local paths, spansByRow = {}, {}
    for ei, e in ipairs(layout.edges) do
        local from, to = nodes[e.from], nodes[e.to]
        if to.kind ~= "virtual" and from.kind ~= "virtual" then
            local fx, fy = geom.center(from.col, from.row)
            local pts = { { x = fx, y = fy + geom.halfH(from), row = from.row } }
            for k, v in ipairs(e.via or {}) do
                local x, y = geom.center(v.col, v.row)
                pts[#pts + 1] = { x = x, y = y, row = v.row, key = "e" .. ei .. ":" .. k }
            end
            local tx, ty = geom.center(to.col, to.row)
            pts[#pts + 1] = { x = tx, y = ty - geom.halfH(to), row = to.row, key = "n" .. e.to }
            local path = { from = e.from, to = e.to, pts = pts }
            paths[#paths + 1] = path
            for k = 1, #pts - 1 do
                local a, b = pts[k], pts[k + 1]
                if math.abs(a.x - b.x) > 0.5 then
                    local list = spansByRow[b.row] or {}
                    spansByRow[b.row] = list
                    list[#list + 1] = { key = b.key, xmin = math.min(a.x, b.x), xmax = math.max(a.x, b.x) }
                end
            end
        end
    end
    -- 2. Carriles por fila de llegada.
    local lanes = {}
    for row, spans in pairs(spansByRow) do
        local byKey, n = assignLanes(spans)
        lanes[row] = { byKey = byKey, n = n }
    end
    -- 3. Polilíneas en codo con chaflán.
    local out = {}
    for _, path in ipairs(paths) do
        local p = path.pts
        local points = { { p[1].x, p[1].y } }
        local function add(x, y)
            local last = points[#points]
            if math.abs(last[1] - x) > 0.01 or math.abs(last[2] - y) > 0.01 then points[#points + 1] = { x, y } end
        end
        for k = 1, #p - 1 do
            local a, b = p[k], p[k + 1]
            if math.abs(a.x - b.x) > 0.5 then
                local L = lanes[b.row]
                local lane = L.byKey[b.key].lane
                local cy = geom.rowTop(b.row) - geom.gap * lane / (L.n + 1)
                local dir = b.x > a.x and 1 or -1
                local c = math.min(chamfer, math.abs(b.x - a.x) / 2, cy - a.y, b.y - cy)
                if c < 0 then c = 0 end
                add(a.x, cy - c)
                add(a.x + dir * c, cy)
                add(b.x - dir * c, cy)
                add(b.x, cy + c)
            end
            add(b.x, b.y)
        end
        out[#out + 1] = { from = path.from, to = path.to, points = points }
    end
    return out
end

--- Camino de una caja: las líneas de sus previas (hacia arriba, a cualquier distancia) y de las que la necesitan
--- (hacia abajo). index = posición de la caja en layout.nodes. Devuelve { ["from>to"] = true } (claves de las
--- líneas de layout.edges / Route) para resaltarlas; con index nil, una tabla vacía.
function TreeLayout.PathEdges(layout, index)
    local out = {}
    if not index then return out end
    local function walk(start, forward)
        local seen, queue = { [start] = true }, { start }
        local head = 1
        while queue[head] do
            local n = queue[head]
            head = head + 1
            for _, e in ipairs(layout.edges) do
                local here, there = e.from, e.to
                if not forward then here, there = e.to, e.from end
                if here == n and layout.nodes[there] and layout.nodes[there].kind ~= "virtual" then
                    out[e.from .. ">" .. e.to] = true
                    if not seen[there] then
                        seen[there] = true
                        queue[#queue + 1] = there
                    end
                end
            end
        end
    end
    walk(index, true)    -- hacia abajo: las que la necesitan
    walk(index, false)   -- hacia arriba: sus previas
    return out
end
