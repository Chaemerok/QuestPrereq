local _, ns = ...
local L = ns.L

--[[
Convierte un result de Requirements.Evaluate en líneas de texto con colores.
Output.ToLines es Lua puro (testeable); ToChat las imprime.
]]

local Output = {}
ns.Output = Output

local ICON = {
    [true]  = "|cff00ff00[OK]|r",
    [false] = "|cffff3333[X]|r",
    unknown = "|cffffff00[?]|r",
}

local function icon(state)
    if state == nil then return ICON.unknown end
    return ICON[state]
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

--- Árbol de misiones previas. Para no inundar el chat:
---  - una misión completada no se despliega (su cadena ya no importa)
---  - una misión que ya salió antes en el árbol se marca "(ver arriba)" y no se repite su rama
local function chainLines(node, lines, indent, shown)
    for _, group in ipairs(node.groups or {}) do
        local label = group.mode == "all" and L["REQ_PRE_ALL"] or L["REQ_PRE_ANY"]
        lines[#lines + 1] = ("%s%s %s"):format(indent, icon(group.ok), label)
        for _, child in ipairs(group.children) do
            local suffix = ""
            local expand = false
            if child.cycle then suffix = " " .. L["CHAIN_CYCLE"]
            elseif child.truncated then suffix = " " .. L["CHAIN_TRUNCATED"]
            elseif child.missing then suffix = " " .. L["CHAIN_NO_DATA"]
            elseif shown[child.id] and child.groups[1] then suffix = " " .. L["CHAIN_SEEN"]
            elseif child.completed ~= true then expand = true end
            lines[#lines + 1] = ("%s    %s %s [%d]%s"):format(indent, icon(child.completed), child.name, child.id, suffix)
            if expand then
                shown[child.id] = true
                chainLines(child, lines, indent .. "        ", shown)
            end
        end
    end
end

function Output.ToLines(result)
    local q = result.quest
    local lines = {}
    lines[#lines + 1] = L["HEADER"]:format(("|cffffd100%s|r [%d] (%s)"):format(q.name or "?", q.id, v(q.level)))

    if result.alreadyDone then
        lines[#lines + 1] = "  " .. ICON[true] .. " " .. L["ALREADY_DONE"]
    elseif result.inLog then
        lines[#lines + 1] = "  " .. ICON[true] .. " " .. L["IN_LOG"]
    end

    for _, c in ipairs(result.checks) do
        -- las misiones previas se muestran en el árbol completo de abajo
        if c.kind ~= "preAll" and c.kind ~= "preAny" then
            lines[#lines + 1] = ("  %s %s"):format(icon(c.ok), describeCheck(c))
            if c.quests then
                for _, item in ipairs(c.quests) do
                    lines[#lines + 1] = ("      %s %s [%d]"):format(icon(item.ok), item.name, item.id)
                end
            end
        end
    end

    if result.chain then chainLines(result.chain, lines, "  ", {}) end

    if result.breadcrumbOf then
        lines[#lines + 1] = "  " .. L["REQ_BREADCRUMB"]:format(result.breadcrumbOf.name)
    end

    if result.inLog and not result.alreadyDone then
        -- El juego ya dejó aceptarla: un [X] aquí es un dato incorrecto, no un requisito real.
        if result.status == false then
            lines[#lines + 1] = "|cffffff00" .. L["IN_LOG_DATA_WARNING"] .. "|r"
        end
    elseif result.status == true then
        lines[#lines + 1] = "|cff00ff00" .. L["CAN_ACCEPT"] .. "|r"
    elseif result.status == false then
        lines[#lines + 1] = "|cffff3333" .. L["CANNOT_ACCEPT"] .. "|r"
    else
        lines[#lines + 1] = "|cffffff00" .. L["UNKNOWN_RESULT"] .. "|r"
    end
    return lines
end

function Output.ToChat(result)
    for _, line in ipairs(Output.ToLines(result)) do
        DEFAULT_CHAT_FRAME:AddMessage(line)
    end
end
