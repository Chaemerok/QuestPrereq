local _, ns = ...
local L = ns.L

--[[
Convierte un result de Requirements.Evaluate en algo que mostrar. Todo es Lua puro (testeable)
salvo ToChat.

  ToRows(result, expanded) -> filas estructuradas (las usa la ventana para pintar el árbol)
  ToLines(result)          -> filas → texto con colores (chat y tests)
  ToTooltipLines(result)   -> resumen corto para el tooltip de un enlace de misión

fila = {
  kind      = "header"|"status"|"check"|"checkItem"|"group"|"quest"|"breadcrumb"|"verdict",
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

--- "Ana <Herrera> - Tanaris (40.3, 60.5) (+2 more)" / "Item: Carta" / "Cofre (object) - ..."
local function describeStarter(s)
    if s.kind == "item" then return L["STARTER_ITEM"]:format(s.name) end
    local text = s.name
    if s.kind == "object" then text = L["STARTER_OBJECT"]:format(s.name) end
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

--- "¿Qué me falta?": filas del plan (Logic/Plan.lua) + requisitos que no son misiones y fallan.
function Output.PlanRows(result, plan)
    local q = result.quest
    local rows = {
        { kind = "header", depth = 0, state = NO_ICON,
          text = L["PLAN_TITLE"]:format(("|cffffd100%s|r [%d]"):format(q.name or "?", q.id)) },
    }
    local function add(row) rows[#rows + 1] = row end

    if plan.done then
        add({ kind = "status", depth = 0, state = true, text = L["ALREADY_DONE"] })
        return rows
    elseif plan.blocked then
        add({ kind = "status", depth = 0, state = false, text = L["PLAN_BLOCKED"] })
        return rows
    elseif result.status == true then
        add({ kind = "verdict", depth = 0, state = true, color = "ff00ff00", text = L["CAN_ACCEPT"] })
        return rows
    end

    add({ kind = "group", depth = 0, state = NO_ICON, text = L["PLAN_STEPS"] })
    for i, step in ipairs(plan.steps) do
        local text = ("%d. %s"):format(i, questLabel(step.name, step.id))
        if step.minLevel and step.minLevel > 1 then text = text .. " (" .. L["PLAN_LEVEL"]:format(step.minLevel) .. ")" end
        if step.alternatives then text = text .. " (" .. L["PLAN_CHOICE"]:format(step.alternatives) .. ")" end
        if step.inLog then text = text .. " |cff00ff00" .. L["PLAN_IN_LOG"] .. "|r" end
        if step.unknown then text = text .. " " .. L["CHAIN_NO_DATA"] end
        add({ kind = "step", depth = 1, state = NO_ICON, questId = step.id, text = text })
        if step.starter then
            add({ kind = "starter", depth = 2, state = NO_ICON, text = describeStarter(step.starter),
                  starter = step.starter })
        end
    end

    local also = {}
    for _, c in ipairs(result.checks) do
        if c.ok ~= true and c.kind ~= "preAll" and c.kind ~= "preAny" and c.kind ~= "exclusive" then
            also[#also + 1] = { kind = "check", depth = 1, state = c.ok, text = describeCheck(c), check = c }
        end
    end
    if #also > 0 then
        add({ kind = "group", depth = 0, state = NO_ICON, text = L["PLAN_ALSO"] })
        for _, row in ipairs(also) do add(row) end
    end
    if plan.unknown then
        add({ kind = "verdict", depth = 0, state = nil, color = "ffffff00", text = L["PLAN_UNKNOWN"] })
    end
    return rows
end

--- Página de la misión en Wowhead (sección Forever; patrón verificado 2026-12-01 con quest=3528).
function Output.WowheadURL(questId)
    return "https://www.wowhead.com/forever/quest=" .. tostring(questId)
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
