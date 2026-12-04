local _, ns = ...
local L = ns.L

--[[
Convierte un result de Requirements.Evaluate en algo que mostrar. Todo es Lua puro (testeable)
salvo ToChat.

  ToRows(result, expanded) -> filas estructuradas (las usa la ventana para pintar el árbol)
  ToLines(result)          -> filas → texto con colores (chat y tests)
  ToTooltipLines(result)   -> resumen corto para el tooltip de un enlace de misión

fila = {
  kind      = "header"|"status"|"check"|"checkItem"|"group"|"quest"|"breadcrumb"|"verdict"
              (|"progress": la añade WithProgress para la ventana),
  depth     = 0..n,                 -- nivel de sangría
  state     = true|false|nil|NO_ICON,
  text      = "...",
  questId   = id|nil,               -- filas que llevan a otra misión (clic → ver sus requisitos)
  -- solo kind == "quest" (nodos del árbol de misiones previas):
  key         = "5/4/3",            -- ruta de IDs desde la raíz: única aunque la misión se repita
  collapsible = bool,               -- tiene misiones previas propias
  expanded    = bool,
  seen        = true|nil,           -- ya salió antes en el árbol (plegada por defecto)
}

Plegado por defecto del árbol: una misión completada no se despliega (su cadena ya no importa) y una
misión que ya salió antes se marca "(ver arriba)". `expanded[key] = true|false` lo cambia.
]]

local Output = {}
ns.Output = Output

local NO_ICON = "none"
Output.NO_ICON = NO_ICON

local ICON = {
    [true]  = "|cff00ff00[OK]|r",
    [false] = "|cffff3333[X]|r",
    unknown = "|cffffff00[?]|r",
}

local function icon(state)
    if state == nil then return ICON.unknown end
    return ICON[state]
end
Output.Icon = icon

-- Atlas candidatos para cada estado, por orden de preferencia. Los nombres NO están en la wiki:
-- la interfaz comprueba en el juego cuáles existen (C_Texture.GetAtlasInfo) y, si ninguno, queda el texto.
Output.ATLAS_CANDIDATES = {
    [true]  = { "common-icon-checkmark", "UI-LFG-ReadyMark" },
    [false] = { "common-icon-redx", "UI-LFG-DeclineMark" },
    unknown = { "UI-LFG-PendingMark", "QuestRepeatableTurnin" },
}

-- Estado de una misión (Requirements.Status) → icono. Texto por defecto; atlas si existen.
local STATUS_ICON = {
    done      = ICON[true],
    available = "|cffffd100[!]|r",
    active    = "|cffffd100[?]|r",
    blocked   = ICON[false],
    unknown   = "|cff999999[~]|r",
}
Output.STATUS_ATLAS_CANDIDATES = {
    done      = Output.ATLAS_CANDIDATES[true],
    available = { "QuestNormal" },                -- "!" amarilla de "misión disponible"
    active    = { "QuestActive", "QuestTurnin" },  -- "?" de "misión en curso"
    blocked   = Output.ATLAS_CANDIDATES[false],
}

--- Icono para un estado "done"|"available"|"active"|"blocked"|"unknown".
function Output.StatusIcon(status)
    return STATUS_ICON[status] or STATUS_ICON.unknown
end

--- Etiqueta de estado de la cabecera de la misión (ventana): { key, color (clave de Theme.status), text }.
--- Completada → en el registro → se puede aceptar → "te faltan N requisitos" (los que fallan) → sin comprobar.
function Output.HeaderStatus(result)
    if result.alreadyDone or result.state == "done" then
        return { key = "done", color = "done", text = L["HEADER_DONE"] }
    end
    if result.inLog or result.state == "active" then
        return { key = "active", color = "inLog", text = L["HEADER_IN_LOG"] }
    end
    if result.status == true then
        return { key = "available", color = "avail", text = L["HEADER_AVAILABLE"] }
    end
    local failed = 0
    for _, check in ipairs(result.checks or {}) do
        if check.ok == false then failed = failed + 1 end
    end
    if failed > 0 then
        local text = failed == 1 and L["HEADER_MISSING_ONE"] or L["HEADER_MISSING"]:format(failed)
        return { key = "blocked", color = "pending", text = text }
    end
    return { key = "unknown", color = "unknown", text = L["HEADER_UNKNOWN"] }
end

--- Cambia los iconos de texto por atlas del juego. exists(atlas) -> bool (lo da la interfaz).
--- @return tabla { [estado] = atlas elegido } (para depurar)
function Output.UseAtlasIcons(exists)
    local chosen = {}
    local function pick(target, key, candidates)
        for _, atlas in ipairs(candidates) do
            if exists(atlas) then
                target[key] = ("|A:%s:14:14|a"):format(atlas)
                return atlas
            end
        end
    end
    for state, candidates in pairs(Output.ATLAS_CANDIDATES) do
        chosen[state] = pick(ICON, state, candidates)
    end
    for status, candidates in pairs(Output.STATUS_ATLAS_CANDIDATES) do
        chosen[status] = pick(STATUS_ICON, status, candidates)
    end
    return chosen
end

local function v(x)
    if x == nil then return L["UNKNOWN"] end
    return tostring(x)
end

local function describeCheck(c)
    if c.kind == "level" then
        return L["REQ_LEVEL"]:format(c.required, c.current or 0)
    elseif c.kind == "race" then
        return L["REQ_RACE"]
    elseif c.kind == "class" then
        return L["REQ_CLASS"]
    elseif c.kind == "faction" then
        return L["REQ_FACTION"]:format(c.required)
    elseif c.kind == "preAll" then
        return L["REQ_PRE_ALL"]
    elseif c.kind == "preAny" then
        return L["REQ_PRE_ANY"]
    elseif c.kind == "exclusive" then
        return L["REQ_EXCLUSIVE"]
    elseif c.kind == "skill" then
        return L["REQ_SKILL"]:format(c.name, c.required, v(c.current))
    elseif c.kind == "repMin" then
        return L["REQ_REP_MIN"]:format(c.name, c.required, v(c.current))
    elseif c.kind == "repMax" then
        return L["REQ_REP_MAX"]:format(c.name, c.required, v(c.current))
    end
    return c.kind
end

local function questLabel(name, id)
    return ("%s [%d]"):format(name or "?", id)
end

-- Texto secundario de la ventana (Theme.ui.textDim)
local DIM = "|cff8b93a3%s|r"
Output.DIM = DIM

--- "Ana <Herrera> - Tanaris (40.3, 60.5) (+2 more)" / "Item: Carta" / "Cofre (object) - ..."
--- short (ventana): sin coordenadas (para eso está el botón del waypoint) y con lo secundario atenuado:
--- "Ana <Herrera> · Tanaris".
local function describeStarter(s, short)
    if s.kind == "item" then return L["STARTER_ITEM"]:format(s.name) end
    local text = s.name
    if s.kind == "object" then text = L["STARTER_OBJECT"]:format(s.name) end
    if short then
        if s.subName then text = text .. " " .. DIM:format("<" .. s.subName .. ">") end
        if s.zoneId then text = text .. DIM:format("  \194\183  " .. (s.zoneName or ("#" .. tostring(s.zoneId)))) end
        if s.more then text = text .. " " .. DIM:format(L["STARTER_MORE"]:format(s.more)) end
        return text
    end
    if s.subName then text = text .. " <" .. s.subName .. ">" end
    if s.zoneId then
        text = text .. " - " .. (s.zoneName or ("#" .. tostring(s.zoneId)))
        if s.x then text = text .. (" (%.1f, %.1f)"):format(s.x, s.y) end
    end
    if s.more then text = text .. " " .. L["STARTER_MORE"]:format(s.more) end
    return text
end
Output.DescribeStarter = describeStarter

local MAX_STARTERS = 3

local function verdict(result)
    if result.inLog and not result.alreadyDone then
        -- El juego ya dejó aceptarla: un [X] aquí es un dato incorrecto, no un requisito real.
        if result.status == false then
            return { kind = "verdict", state = NO_ICON, color = "ffffff00", text = L["IN_LOG_DATA_WARNING"] }
        end
        return nil
    elseif result.status == true then
        return { kind = "verdict", state = true, color = "ff00ff00", text = L["CAN_ACCEPT"] }
    elseif result.status == false then
        return { kind = "verdict", state = false, color = "ffff3333", text = L["CANNOT_ACCEPT"] }
    end
    return { kind = "verdict", state = nil, color = "ffffff00", text = L["UNKNOWN_RESULT"] }
end

local function chainRows(node, rows, depth, path, expanded, shown)
    for _, group in ipairs(node.groups or {}) do
        local label = group.mode == "all" and L["REQ_PRE_ALL"] or L["REQ_PRE_ANY"]
        rows[#rows + 1] = { kind = "group", depth = depth, state = group.ok, text = label }
        for _, child in ipairs(group.children) do
            local key = path .. "/" .. child.id
            local row = {
                kind = "quest", depth = depth + 1, state = child.completed, questId = child.id, key = key,
                collapsible = false, expanded = false,
            }
            local suffix = ""
            if child.cycle then suffix = " " .. L["CHAIN_CYCLE"]
            elseif child.truncated then suffix = " " .. L["CHAIN_TRUNCATED"]
            elseif child.missing then suffix = " " .. L["CHAIN_NO_DATA"]
            elseif child.groups[1] then
                row.collapsible = true
                if shown[child.id] then row.seen = true end
                local open = expanded and expanded[key]
                if open == nil then open = child.completed ~= true and not row.seen end
                row.expanded = open
                if row.seen and not open then suffix = " " .. L["CHAIN_SEEN"] end
            end
            row.text = questLabel(child.name, child.id) .. suffix
            rows[#rows + 1] = row
            if row.expanded then
                shown[child.id] = true
                chainRows(child, rows, depth + 2, key, expanded, shown)
            end
        end
    end
end

--- @param expanded table|nil  { [key] = true|false } para cambiar el plegado por defecto
function Output.ToRows(result, expanded)
    local q = result.quest
    local rows = {}
    rows[1] = { kind = "header", depth = 0, state = NO_ICON,
                text = L["HEADER"]:format(("|cffffd100%s|r [%d] (%s)"):format(q.name or "?", q.id, v(q.level))) }

    if result.alreadyDone then
        rows[#rows + 1] = { kind = "status", depth = 0, state = true, text = L["ALREADY_DONE"] }
    elseif result.inLog then
        rows[#rows + 1] = { kind = "status", depth = 0, state = true, text = L["IN_LOG"] }
    end

    local starters = result.starters
    if starters and starters[1] then
        rows[#rows + 1] = { kind = "group", depth = 0, state = NO_ICON, text = L["STARTED_BY"] }
        for i = 1, math.min(#starters, MAX_STARTERS) do
            rows[#rows + 1] = { kind = "starter", depth = 1, state = NO_ICON, text = describeStarter(starters[i]),
                                starter = starters[i] }
        end
        if #starters > MAX_STARTERS then
            rows[#rows + 1] = { kind = "starter", depth = 1, state = NO_ICON,
                                text = L["STARTER_MORE"]:format(#starters - MAX_STARTERS) }
        end
    end

    for _, c in ipairs(result.checks) do
        -- las misiones previas se muestran en el árbol de abajo
        if c.kind ~= "preAll" and c.kind ~= "preAny" then
            rows[#rows + 1] = { kind = "check", depth = 0, state = c.ok, text = describeCheck(c), check = c }
            for _, item in ipairs(c.quests or {}) do
                rows[#rows + 1] = { kind = "checkItem", depth = 1, state = item.ok, questId = item.id,
                                    text = questLabel(item.name, item.id) }
            end
        end
    end

    if result.chain then chainRows(result.chain, rows, 0, tostring(q.id), expanded, {}) end

    if result.breadcrumbOf then
        rows[#rows + 1] = { kind = "breadcrumb", depth = 0, state = NO_ICON, questId = result.breadcrumbOf.id,
                            text = L["REQ_BREADCRUMB"]:format(result.breadcrumbOf.name) }
    end

    local last = verdict(result)
    if last then rows[#rows + 1] = last end
    return rows
end

--- Bloqueo (Plan.Blockers) en texto: el requisito y, si se sabe, cuánto falta.
local function describeBlocker(b)
    local text = describeCheck(b)
    if b.missing and b.missing > 0 then text = text .. " |cffff8040(" .. L["PLAN_MISSING"]:format(b.missing) .. ")|r" end
    return text
end

local GREY = "|cff808080%s|r"

--- Panel de seguimiento: líneas de una misión seguida (Tracking.View).
--- line = { kind = "title"|"warn"|"blocker"|"next"|"ready"|"starter"|"objective"|"turnin", depth, text,
---          questId (title), starter (líneas con waypoint) }
function Output.TrackerLines(tv)
    local out = {}
    local function add(line) out[#out + 1] = line end
    local count = tv.total > 0 and (" |cff999999%d/%d|r"):format(tv.done, tv.total) or ""
    add({ kind = "title", depth = 0, questId = tv.id,
          text = Output.StatusIcon(tv.state or "unknown") .. " " .. (tv.name or "?") .. count })
    if tv.impossible then
        add({ kind = "warn", depth = 1, text = "|cffff6040" .. L["PLAN_IMPOSSIBLE"] .. "|r" })
        return out
    end
    for _, b in ipairs(tv.blockers or {}) do
        add({ kind = "blocker", depth = 1, text = "|cffff8040" .. describeBlocker(b) .. "|r" })
    end
    local n = tv.next
    if not n then return out end
    if n.target and tv.ready and not n.inLog then
        add({ kind = "ready", depth = 1, text = "|cff40ff40" .. L["TRACKER_READY"] .. "|r" })
    else
        add({ kind = "next", depth = 1, questId = n.id,
              text = L["TRACKER_NEXT"]:format("|cffffd100" .. (n.name or "?") .. "|r") })
    end
    if n.inLog then
        for _, o in ipairs(n.objectives or {}) do
            local color = o.finished and "|cff40c040" or "|cffd0d0d0"
            add({ kind = "objective", depth = 2, text = color .. "- " .. o.text .. "|r" })
        end
        if n.complete and n.ender then
            add({ kind = "turnin", depth = 2, starter = n.ender,
                  text = "|cff40ff40" .. L["TRACKER_TURN_IN"]:format(describeStarter(n.ender)) .. "|r" })
        end
    elseif n.starter then
        add({ kind = "starter", depth = 2, starter = n.starter, text = describeStarter(n.starter) })
    end
    return out
end

--- "¿Qué me falta?": filas del plan (Logic/Plan.lua).
--- opts = { byZone = bool (agrupar por zona), tracking = bool (la misión se está siguiendo) }
function Output.PlanRows(result, plan, opts)
    opts = opts or {}
    local q = result.quest
    local rows = {
        { kind = "header", depth = 0, state = NO_ICON,
          text = L["PLAN_TITLE"]:format(("|cffffd100%s|r [%d]"):format(q.name or "?", q.id)) },
    }
    local function add(row) rows[#rows + 1] = row end

    if opts.tracking and not plan.done then
        local done, total = ns.Plan.Progress(plan)
        add({ kind = "status", depth = 0, state = NO_ICON,
              text = "|cff33ff99" .. L["PLAN_TRACKING"]:format(done, total) .. "|r" })
    end

    if plan.done then
        add({ kind = "status", depth = 0, state = true, text = L["ALREADY_DONE"] })
        return rows
    elseif plan.blocked then
        add({ kind = "status", depth = 0, state = false, text = L["PLAN_BLOCKED"] })
        return rows
    end

    if #plan.blockers > 0 then
        add({ kind = "group", depth = 0, state = NO_ICON, text = L["PLAN_BLOCKERS"] })
        for _, b in ipairs(plan.blockers) do
            add({ kind = "check", depth = 1, state = b.ok, text = describeBlocker(b), check = b })
        end
    end
    if plan.impossible then
        add({ kind = "status", depth = 0, state = false, text = L["PLAN_IMPOSSIBLE"] })
        return rows
    end

    local anyDone = false
    for _, step in ipairs(plan.steps) do if step.done then anyDone = true end end
    if result.status == true and not anyDone then
        add({ kind = "verdict", depth = 0, state = true, color = "ff00ff00", text = L["CAN_ACCEPT"] })
        return rows
    end

    local steps = plan.steps
    if opts.byZone then steps = ns.Plan.OrderByZone(plan.steps) end
    add({ kind = "group", depth = 0, state = NO_ICON, text = opts.byZone and L["PLAN_STEPS_ZONE"] or L["PLAN_STEPS"] })
    local zone
    for i, step in ipairs(steps) do
        if opts.byZone then
            local s = step.starter
            local key = s and s.zoneId or false
            if i == 1 or key ~= zone then
                zone = key
                local name = s and s.zoneId and (s.zoneName or ("#" .. tostring(s.zoneId))) or L["PLAN_ZONE_UNKNOWN"]
                add({ kind = "zone", depth = 0, state = NO_ICON, text = "|cffffd100" .. name .. "|r" })
            end
        end
        -- plain: sin número ni icono (la ventana los pinta aparte); text: lo de siempre (chat)
        local plain = questLabel(step.name, step.id)
        local text
        if step.done then
            text = Output.StatusIcon("done") .. " " .. GREY:format(("%d. %s"):format(i, plain))
        else
            if step.minLevel and step.minLevel > 1 then
                plain = plain .. " " .. DIM:format("(" .. L["PLAN_LEVEL"]:format(step.minLevel) .. ")")
            end
            if step.alternatives then plain = plain .. " " .. DIM:format("(" .. L["PLAN_CHOICE"]:format(step.alternatives) .. ")") end
            if step.inLog then plain = plain .. " |cff00ff00" .. L["PLAN_IN_LOG"] .. "|r" end
            if step.unknown then plain = plain .. " " .. L["CHAIN_NO_DATA"] end
            if plan.next == step then plain = plain .. " |cff00ff00" .. L["PLAN_NEXT"] .. "|r" end
            text = ("%d. %s"):format(i, plain)
            if step.status then text = Output.StatusIcon(step.status) .. " " .. text end
        end
        local stepState = step.done and "done" or (plan.next == step and "next") or step.status or "unknown"
        add({ kind = "step", depth = 1, state = NO_ICON, questId = step.id, text = text, done = step.done,
              num = i, plain = plain, stepState = stepState })
        if not step.done then
            if step.starter then
                add({ kind = "starter", depth = 2, state = NO_ICON, text = describeStarter(step.starter),
                      starter = step.starter })
            end
            -- los bloqueos de la objetivo ya salen arriba
            if not step.target then
                for _, b in ipairs(step.blockers or {}) do
                    add({ kind = "check", depth = 2, state = b.ok, text = describeBlocker(b), check = b })
                end
            end
        end
    end

    if result.status == true then
        add({ kind = "verdict", depth = 0, state = true, color = "ff00ff00", text = L["CAN_ACCEPT"] })
    end
    if plan.unknown then
        add({ kind = "verdict", depth = 0, state = nil, color = "ffffff00", text = L["PLAN_UNKNOWN"] })
    end
    return rows
end

--- Requisitos cumplidos: (cumplidos, total) de result.checks (los desconocidos cuentan como no cumplidos).
function Output.ReqProgress(result)
    local met, total = 0, 0
    for _, c in ipairs(result.checks or {}) do
        total = total + 1
        if c.ok == true then met = met + 1 end
    end
    return met, total
end

--- Ventana: mete una fila de progreso ({kind = "progress", done, total}) detrás de la cabecera.
--- Sin nada que contar (total 0), las filas no cambian.
function Output.WithProgress(rows, done, total, fmt)
    if not total or total <= 0 then return rows end
    local out = { rows[1] }
    out[2] = { kind = "progress", depth = 0, state = NO_ICON, done = done, total = total, text = fmt:format(done, total) }
    for i = 2, #rows do out[#out + 1] = rows[i] end
    return out
end

---------------------------------------------------------------------------
-- Ventana: filtros rápidos de la búsqueda, pantalla de inicio y misiones recientes (puro)
---------------------------------------------------------------------------
Output.MATCH_FILTERS = { "all", "available", "blocked", "done" }

--- Filtro al que pertenece un estado de ns:QuestStatus ("en curso" cuenta como disponible: ya la tienes).
--- Las de estado desconocido solo salen en "all".
function Output.MatchFilterKey(status)
    if status == "done" then return "done" end
    if status == "available" or status == "active" then return "available" end
    if status == "blocked" then return "blocked" end
    return nil
end

--- Filtra los resultados de la búsqueda. statusOf(id) -> estado. Devuelve la lista filtrada (conserva .total y
--- .hidden) y cuántas hay de cada filtro { all, available, blocked, done }.
function Output.FilterMatches(matches, statusOf, filter)
    local out = { total = matches.total, hidden = matches.hidden }
    local counts = { all = #matches, available = 0, blocked = 0, done = 0 }
    for _, m in ipairs(matches) do
        local key = Output.MatchFilterKey(statusOf(m.id))
        if key then counts[key] = counts[key] + 1 end
        if filter == nil or filter == "all" or key == filter then out[#out + 1] = m end
    end
    return out, counts
end

--- Registro de misiones del juego: líneas del tooltip del botón "Cadena" (dónde está la misión en su cadena).
--- done/total: pasos hechos / pasos del plan hasta la misión (ella incluida, Plan.Progress); after: nº de
--- misiones que vienen después (nil si el índice de siguientes aún no está listo); truncated: hay más de `after`.
function Output.ChainTip(done, total, after, truncated)
    local lines = {}
    if total and total > 1 then
        lines[#lines + 1] = L["QUESTLOG_STEP"]:format(math.min(done + 1, total), total)
    else
        lines[#lines + 1] = L["QUESTLOG_FIRST"]
    end
    if after == 0 then
        lines[#lines + 1] = L["QUESTLOG_LAST"]
    elseif after then
        lines[#lines + 1] = L["QUESTLOG_AFTER"]:format(tostring(after) .. (truncated and "+" or ""))
    end
    return lines
end

--- Mete una misión al principio de la lista de recientes (sin repetir; como mucho `max`).
function Output.PushRecent(list, id, max)
    for i = #list, 1, -1 do
        if list[i] == id then table.remove(list, i) end
    end
    table.insert(list, 1, id)
    for i = #list, (max or 8) + 1, -1 do list[i] = nil end
    return list
end

--- Pantalla de inicio (sin misión abierta): las que sigues, las últimas que abriste y unos consejos.
--- info(id) -> nombre, estado (ns:QuestStatus). Las recientes que ya se siguen no se repiten.
function Output.HomeRows(tracked, recent, info)
    local rows = { { kind = "header", depth = 0, state = NO_ICON, text = L["HOME_TITLE"] } }
    local function add(r) rows[#rows + 1] = r end
    local function quest(id)
        local name, status = info(id)
        add({ kind = "home", depth = 1, state = NO_ICON, questId = id,
              text = Output.StatusIcon(status or "unknown") .. " " .. (name or ("#" .. tostring(id))) })
    end
    local seen = {}
    if tracked[1] then
        add({ kind = "group", depth = 0, state = NO_ICON, text = L["HOME_TRACKED"] })
        for _, id in ipairs(tracked) do seen[id] = true; quest(id) end
    end
    local any = false
    for _, id in ipairs(recent) do
        if not seen[id] then
            if not any then add({ kind = "group", depth = 0, state = NO_ICON, text = L["HOME_RECENT"] }) end
            any = true
            quest(id)
        end
    end
    add({ kind = "group", depth = 0, state = NO_ICON, text = L["HOME_TIPS"] })
    for _, key in ipairs({ "HOME_TIP_SEARCH", "HOME_TIP_KEYS", "HOME_TIP_TREE", "HOME_TIP_CHAT" }) do
        add({ kind = "tip", depth = 1, state = NO_ICON, text = DIM:format(L[key]) })
    end
    return rows
end

--- Página en Wowhead (sección Forever; patrón verificado 2026-12-01 con quest=3528).
--- kind = "quest" (por defecto) | "npc" | "object" | "item" | "faction" | "spell".
function Output.WowheadURL(id, kind)
    return ("https://www.wowhead.com/forever/%s=%s"):format(kind or "quest", tostring(id))
end

--- Dinero en texto (respaldo si el juego no da el de iconos): "1o 20p 5c" con los colores de las monedas.
function Output.MoneyText(copper)
    local g, sv, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = ("|cffffd700%d%s|r"):format(g, L["MONEY_GOLD"]) end
    if sv > 0 then parts[#parts + 1] = ("|cffc7c7cf%d%s|r"):format(sv, L["MONEY_SILVER"]) end
    if c > 0 or #parts == 0 then parts[#parts + 1] = ("|cffeda55f%d%s|r"):format(c, L["MONEY_COPPER"]) end
    return table.concat(parts, " ")
end

local MAX_WHERE = 3
local OBJ_LABEL = { npc = "OBJ_NPC", object = "OBJ_OBJECT", item = "OBJ_ITEM", rep = "OBJ_REP", spell = "OBJ_SPELL",
                    event = "OBJ_EVENT" }

--- Filas de la ficha de una misión (pestaña "Ficha" y panel lateral del árbol). PURO.
---   details  = provider:GetQuestDetails(id)  ({ objectivesText, objectives } | nil)
---   rewards  = PlayerState.GetQuestRewards(id) ({ xp, money, items, choices, inLog } | nil)
---              + dbItems = {itemIds} (QuestieDB, si el juego no da objetos) | dbLoading = true (índice a medias)
---   progress = PlayerState.GetQuestProgress(id) ({ {text, finished}, ... } | nil)
---   ctx      = { npcName, objectName, itemName, factionName, itemIcon = fn(id), money = fn(cobre) | nil,
---                where = { starts = {starter}, ends = {starter} } }  (Starters.Describe; un starter de tipo
---                "item" puede llevar drops = {starter} = quién suelta el objeto)
--- fila = { kind = "header"|"label"|"text"|"line"|"note", text,   (label = subtítulo: "Se consigue de:")
---          link = {kind, id} | nil, itemId, texture, depth }
--- La cabecera de recompensas lleva section = "rewards" (la ventana pinta desde ahí la banda oscura).
---   link → botón de Wowhead; itemId → tooltip del objeto al pasar el ratón.
function Output.DetailRows(quest, details, rewards, progress, ctx)
    ctx = ctx or {}
    local rows = {}
    local function add(r) rows[#rows + 1] = r; return r end
    local function nameOf(fn, id)
        local n = fn and fn(id)
        if n and n ~= "" then return n end
        return "#" .. tostring(id)
    end

    -- Dónde se consigue y dónde se entrega
    local function where(list, title)
        add({ kind = "label", text = title, depth = 1 })
        if not list or not list[1] then
            add({ kind = "note", text = L["DETAIL_NO_DATA"], depth = 2 })
            return
        end
        for k, s in ipairs(list) do
            if k > MAX_WHERE then
                add({ kind = "note", text = L["STARTER_MORE"]:format(#list - MAX_WHERE), depth = 2 })
                break
            end
            add({ kind = "line", text = describeStarter(s, true), depth = 2, link = { kind = s.kind, id = s.id },
                  itemId = s.kind == "item" and s.id or nil, starter = s })
            for j, d in ipairs(s.drops or {}) do
                if j > MAX_WHERE then
                    add({ kind = "note", text = L["STARTER_MORE"]:format(#s.drops - MAX_WHERE), depth = 3 })
                    break
                end
                add({ kind = "line", text = L["DETAIL_DROPPED_BY"]:format(describeStarter(d, true)), depth = 3,
                      link = { kind = d.kind, id = d.id }, starter = d })
            end
        end
    end
    add({ kind = "header", text = L["DETAIL_WHERE"] })
    where(ctx.where and ctx.where.starts, L["STARTED_BY"])
    where(ctx.where and ctx.where.ends, L["DETAIL_ENDED_BY"])

    -- Objetivos
    add({ kind = "header", text = L["DETAIL_OBJECTIVES"] })
    if progress then
        for _, p in ipairs(progress) do
            add({ kind = "line", text = icon(p.finished and true or nil) .. " " .. p.text, depth = 1 })
        end
    end
    for _, line in ipairs(details and details.objectivesText or {}) do
        add({ kind = "text", text = line, depth = 1 })
    end
    local objectives = details and details.objectives or {}
    for _, o in ipairs(objectives) do
        local label = DIM:format(L[OBJ_LABEL[o.kind] or "OBJ_EVENT"])
        local r = { kind = "line", depth = 1 }
        if o.kind == "npc" then
            r.text, r.link = ("%s: %s"):format(label, nameOf(ctx.npcName, o.id)), { kind = "npc", id = o.id }
        elseif o.kind == "object" then
            r.text, r.link = ("%s: %s"):format(label, nameOf(ctx.objectName, o.id)), { kind = "object", id = o.id }
        elseif o.kind == "item" then
            r.text, r.link, r.itemId = ("%s: %s"):format(label, nameOf(ctx.itemName, o.id)), { kind = "item", id = o.id }, o.id
        elseif o.kind == "rep" then
            r.text = ("%s: %s (%d)"):format(label, nameOf(ctx.factionName, o.factionId), o.value or 0)
            r.link = { kind = "faction", id = o.factionId }
        elseif o.kind == "spell" then
            local what = o.text or (o.itemId and nameOf(ctx.itemName, o.itemId)) or label
            r.text = ("%s: %s"):format(label, what)
            if o.itemId then r.link, r.itemId = { kind = "item", id = o.itemId }, o.itemId end
        else
            r.text = ("%s: %s"):format(label, o.text or "?")
        end
        if o.text and o.kind ~= "spell" and o.kind ~= "event" then r.text = r.text .. " - " .. o.text end
        add(r)
    end
    if not progress and #objectives == 0 and not (details and details.objectivesText) then
        add({ kind = "note", text = L["DETAIL_NO_OBJECTIVES"], depth = 1 })
    end

    -- Recompensas
    add({ kind = "header", text = L["DETAIL_REWARDS"], section = "rewards" })
    local any = false
    if rewards and rewards.xp then
        add({ kind = "line", text = L["DETAIL_XP"]:format(rewards.xp), depth = 1 }); any = true
    end
    if rewards and rewards.money then
        local m = (ctx.money and ctx.money(rewards.money)) or Output.MoneyText(rewards.money)
        add({ kind = "line", text = L["DETAIL_MONEY"]:format(m), depth = 1 }); any = true
    end
    local function items(list, title)
        if not list then return end
        add({ kind = "label", text = title, depth = 1 })
        for k, it in ipairs(list) do
            if it.pending then
                add({ kind = "note", text = L["DETAIL_ITEM_LOADING"]:format(k), depth = 2 })
            else
                local name = it.name or (it.id and nameOf(ctx.itemName, it.id)) or "?"
                if it.count and it.count > 1 then name = ("%s x%d"):format(name, it.count) end
                add({ kind = "line", text = name, itemId = it.id, texture = it.texture, depth = 2,
                      link = it.id and { kind = "item", id = it.id } or nil })
            end
        end
        any = true
    end
    items(rewards and rewards.items, L["DETAIL_ITEMS"])
    items(rewards and rewards.choices, L["DETAIL_CHOICES"])
    if rewards and rewards.dbItems then
        local list = {}
        for k, id in ipairs(rewards.dbItems) do list[k] = { id = id } end
        items(list, L["DETAIL_ITEMS_DB"])
    elseif rewards and rewards.dbLoading then
        add({ kind = "note", text = L["DETAIL_ITEMS_DB_LOADING"], depth = 1 })
    end
    for _, rep in ipairs(quest and quest.repRewards or {}) do
        if rep.value > 0 then
            add({ kind = "line", text = ("+%d %s"):format(rep.value, nameOf(ctx.factionName, rep.factionId)), depth = 1,
                  link = { kind = "faction", id = rep.factionId } })
            any = true
        end
    end
    if not (rewards and rewards.inLog) and not (rewards and (rewards.items or rewards.choices or rewards.dbItems))
        and not (rewards and rewards.dbLoading) then
        -- fuera del registro el juego a veces no manda los objetos
        add({ kind = "note", text = L["DETAIL_REWARDS_LOG_ONLY"], depth = 1 })
    elseif not any then
        add({ kind = "note", text = L["DETAIL_NO_REWARDS"], depth = 1 })
    end
    -- todos los objetos con su icono
    if ctx.itemIcon then
        for _, r in ipairs(rows) do
            if r.itemId and not r.texture then r.texture = ctx.itemIcon(r.itemId) end
        end
    end
    return rows
end

--- Contenido de una tarjeta de la lista de resultados.
--- ctx = { status, playerLevel, levelColor ("ffrrggbb", color de dificultad), zoneName,
---         className (ya coloreada), pending (nº de previas pendientes), factionName = fn(id) }
--- @return { title, levelText, metaText }
function Output.CardModel(quest, ctx)
    local card = { title = Output.StatusIcon(ctx.status) .. " " .. (quest.name or ("#" .. tostring(quest.id))) }

    local parts = {}
    if quest.level then
        local lvl = L["PLAN_LEVEL"]:format(quest.level)
        if ctx.levelColor then lvl = ("|c%s%s|r"):format(ctx.levelColor, lvl) end
        parts[#parts + 1] = lvl
    end
    if quest.minLevel and quest.minLevel > 1 then
        local from = L["CARD_FROM"]:format(quest.minLevel)
        if ctx.playerLevel and ctx.playerLevel < quest.minLevel then from = "|cffff3333" .. from .. "|r" end
        parts[#parts + 1] = from
    end
    card.levelText = table.concat(parts, " - ")

    local meta = {}
    if ctx.zoneName then meta[#meta + 1] = ctx.zoneName end
    if ctx.className then meta[#meta + 1] = ctx.className end
    if ctx.pending and ctx.pending > 0 then meta[#meta + 1] = L["CARD_PENDING"]:format(ctx.pending) end
    local rep = quest.repRewards and quest.repRewards[1]
    if rep and rep.value > 0 and ctx.factionName then
        local faction = ctx.factionName(rep.factionId)
        if faction then meta[#meta + 1] = ("+%d %s"):format(rep.value, faction) end
    end
    card.metaText = table.concat(meta, " - ")
    return card
end

--- Filas → líneas de texto para el chat (sangría según depth).
function Output.RowsToLines(rows)
    local lines = {}
    for _, row in ipairs(rows) do
        local indent = ""
        if row.kind ~= "header" and row.kind ~= "verdict" then
            indent = "  " .. ("    "):rep(row.depth)
        end
        lines[#lines + 1] = indent .. Output.RowText(row)
    end
    return lines
end

--- Texto de una fila sin sangría: icono + texto (o texto coloreado para el veredicto).
function Output.RowText(row)
    if row.kind == "verdict" then return ("|c%s%s|r"):format(row.color, row.text) end
    if row.state == NO_ICON then return row.text end
    return icon(row.state) .. " " .. row.text
end

function Output.ToLines(result)
    return Output.RowsToLines(Output.ToRows(result))
end

--- Resumen para el tooltip: veredicto + requisitos que fallan o no se pueden comprobar.
--- @return table lista de { text = ..., r = , g = , b = }
function Output.ToTooltipLines(result)
    local lines = {}
    local function add(text, r, g, b) lines[#lines + 1] = { text = text, r = r, g = g, b = b } end
    local prefix = "QuestPrereq: "

    if result.alreadyDone then
        add(prefix .. L["ALREADY_DONE"], 0, 1, 0)
        return lines
    elseif result.inLog then
        add(prefix .. L["IN_LOG"], 0, 1, 0)
        return lines
    end

    if result.status == true then
        add(prefix .. L["CAN_ACCEPT"], 0, 1, 0)
        return lines
    elseif result.status == false then
        add(prefix .. L["CANNOT_ACCEPT"], 1, 0.2, 0.2)
    else
        add(prefix .. L["UNKNOWN_RESULT"], 1, 1, 0)
    end

    for _, c in ipairs(result.checks) do
        if c.ok ~= true then
            add("  " .. icon(c.ok) .. " " .. describeCheck(c), 1, 1, 1)
            for _, item in ipairs(c.quests or {}) do
                if item.ok ~= true then
                    add("      " .. icon(item.ok) .. " " .. questLabel(item.name, item.id), 1, 1, 1)
                end
            end
        end
    end
    return lines
end

function Output.ToChat(result)
    for _, line in ipairs(Output.ToLines(result)) do
        DEFAULT_CHAT_FRAME:AddMessage(line)
    end
end
