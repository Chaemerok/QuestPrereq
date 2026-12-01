local _, ns = ...

--[[
Tooltip: al ver el tooltip de una misión (p.ej. un enlace de misión en el chat), añade un resumen
de requisitos (Output.ToTooltipLines).

API verificada en warcraft.wiki.gg (12.x):
  - TooltipDataProcessor.AddTooltipPostCall(tooltipType, func), func(tooltip, data)
  - Enum.TooltipDataType.Quest = 23
  - GameTooltip:AddLine(text, r, g, b, wrap) + tooltip:Show() para recalcular el tamaño
]]

local Tooltip = {}
ns.Tooltip = Tooltip

local installed = false

-- TODO(verificar-api): la wiki no documenta los campos de `data`; se asume que el ID de la misión
-- llega en data.id (como en el resto de tipos). Comprobar en el juego con /qp debug y un enlace de misión.
local function questIdFrom(data)
    local id = data and data.id
    if type(id) == "number" and id > 0 then return id end
    return nil
end

--- Añade el resumen de requisitos de la misión `id` al tooltip.
local function addSummary(tooltip, id)
    if not (ns.db and ns.db.tooltip) then return ns:Debug("Tooltip de misión: resumen desactivado (/qp tooltip)") end
    -- En combate no se hace trabajo (y los datos pueden ser "secret values").
    if InCombatLockdown() then return end
    if not id then return ns:Debug("Tooltip de misión: sin id") end
    local result, err = ns:Evaluate(id)
    if not result then return ns:Debug("Tooltip de misión %d: sin resultado (%s)", id, tostring(err)) end
    local lines = ns.Output.ToTooltipLines(result)
    for _, line in ipairs(lines) do
        tooltip:AddLine(line.text, line.r, line.g, line.b, true)
    end
    tooltip:Show()
    ns:Debug("Tooltip de misión %d: %d líneas añadidas a %s", id, #lines,
        tostring(tooltip.GetName and tooltip:GetName()))
end

function Tooltip.OnQuestTooltip(tooltip, data)
    -- ItemRefTooltip (clic en enlace del chat) lo gestiona OnSetItemRef: así no se añade dos veces.
    if tooltip == ItemRefTooltip then return end
    addSummary(tooltip, questIdFrom(data))
end

--- ID de misión de un enlace. Acepta el enlace completo (|H...|h[...]|h) o solo el fragmento.
---   "quest:<id>:<nivel>:..."  formato de Blizzard (verificado en warcraft.wiki.gg/wiki/Hyperlinks)
---   "questie:<id>:..."        Questie sustituye los enlaces de misión del chat por los suyos
---                             TODO(verificar): formato exacto; comprobar con /qp debug al pinchar uno
function Tooltip.QuestIdFromLink(link)
    if type(link) ~= "string" then return nil end
    local id = tonumber(link:match("quest:(%d+)") or link:match("questie:(%d+)"))
    if id and id > 0 then return id end
    return nil
end

--[[
Clic en un enlace del chat. En Forever 1.60.1, Questie gestiona los enlaces "quest"/"questie" con
LinkUtil.RegisterLinkHandler y devuelve Handled, así que el juego corta el clic: no pasa por
TooltipDataProcessor, ni por ItemRefTooltip:SetHyperlink, ni dispara EventRegistry "SetItemRef"
(las tres cosas comprobadas en el juego 2026-12-01; ver Questie/Modules/QuestLinks/Link.lua).
Lo que sí llega siempre es OnHyperlinkClick de la ventana de chat (es lo que usa la propia Questie):
se hace post-hook con HookScript y se añade el resumen en el frame siguiente, cuando ya está pintado.
]]
local summarized = nil -- id de la misión cuyo resumen ya está en ItemRefTooltip (evita duplicados)

function Tooltip.OnChatLinkClick(_, link)
    ns:Debug("Clic en enlace: %s", (tostring(link):gsub("|", "||")))
    local id = Tooltip.QuestIdFromLink(link)
    if not id then return end
    -- Mayús/Ctrl+clic pega el enlace o abre otra cosa: no se toca el tooltip.
    -- TODO(verificar-api): IsModifiedClick es de FrameXML (la usa Questie en Forever); sin página en la wiki.
    if IsModifiedClick and IsModifiedClick() then return end
    C_Timer.After(0, function()
        local tt = ItemRefTooltip
        if not (tt and tt:IsShown()) or summarized == id then return end
        summarized = id
        addSummary(tt, id)
    end)
end

function Tooltip.OnItemRefHide()
    summarized = nil
end

-- Diagnóstico (solo con /qp debug): traza el tipo y el id de CUALQUIER tooltip, sin repetir el último,
-- para comprobar en el juego qué tipo y qué campos usan las misiones en Forever.
local lastTrace
function Tooltip.OnAnyTooltip(_, data)
    if not (ns.db and ns.db.debug) or InCombatLockdown() then return end
    -- Objetos y hechizos inundan el chat al entrar (bolsas, barras, otros addons): no interesan.
    local kind = data and data.type
    if kind == Enum.TooltipDataType.Item or kind == Enum.TooltipDataType.Spell then return end
    local trace = ("Tooltip: tipo=%s id=%s"):format(tostring(data and data.type), tostring(data and data.id))
    if trace == lastTrace then return end
    lastTrace = trace
    ns:Debug(trace)
end

function Tooltip.Install()
    if installed then return end
    installed = true

    -- 1) Clic en enlaces del chat (ver OnChatLinkClick). Comprobado en el juego 2026-12-01 (Forever 1.60.1 + Questie).
    -- HookScript y OnHyperlinkClick(self, link, text, button, ...) verificados en la wiki.
    -- TODO(verificar-api): NUM_CHAT_WINDOWS sin página en la wiki; si no existe se prueban 10 ventanas.
    local hooked = 0
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local chat = _G["ChatFrame" .. i]
        if chat and chat.HookScript then
            chat:HookScript("OnHyperlinkClick", Tooltip.OnChatLinkClick)
            hooked = hooked + 1
        end
    end
    if ItemRefTooltip and ItemRefTooltip.HookScript then
        ItemRefTooltip:HookScript("OnHide", Tooltip.OnItemRefHide)
    end
    ns:Debug("Tooltip: escuchando clics en %d ventanas de chat", hooked)

    -- 2) Tooltips de tipo Quest (otros sitios del juego) + traza de diagnóstico.
    if not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
            and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Quest) then
        return ns:Debug("TooltipDataProcessor no disponible")
    end
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Quest, Tooltip.OnQuestTooltip)
    -- Verificado en la wiki: TooltipDataProcessor.AllTypes (o "ALL") recibe todos los tipos.
    TooltipDataProcessor.AddTooltipPostCall(TooltipDataProcessor.AllTypes or "ALL", Tooltip.OnAnyTooltip)
    ns:Debug("Tooltip de misiones instalado (tipo Quest = %s)", tostring(Enum.TooltipDataType.Quest))
end
