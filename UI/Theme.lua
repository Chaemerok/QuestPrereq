local _, ns = ...

--[[
Tema "oscuro moderno" (2026-12-04): superficies lisas casi negras, bordes de 1 px, un único color de acento
(dorado) y colores de estado con icono. Theme.ui = la paleta de la ventana; Theme.status = colores por estado.
Componentes comunes: Theme.FLAT (fondo liso con borde de 1 px), Theme.Button (botón plano: "primary" con el
acento, "secondary" con borde, "ghost" sin borde) y Theme.Input (caja de texto plana con texto de ayuda).
Desde la fase 2 la Ficha y el panel lateral también van en oscuro (sin pergamino): Theme.colors guarda los
tonos de sus textos y de la banda de recompensas, y Theme.FONTS las fuentes del juego que usan (GameFont*).
Si una fuente no existe en el cliente (se comprueba con _G), se usa la de respaldo; si un atlas no existe
(C_Texture.GetAtlasInfo), un color liso.

API verificada en warcraft.wiki.gg (2026-12-02): TextureBase:SetAtlas, TextureBase:SetTexture,
TextureBase:SetColorTexture, FontInstance:GetFont/SetFont/SetTextColor, C_Texture.GetAtlasInfo.
]]

local Theme = {}
ns.Theme = Theme

-- Paleta (r, g, b[, a])
-- Ventana (oscuro moderno). Los nombres antiguos de Theme.colors apuntan a estos tonos.
Theme.ui = {
    window       = { 0.086, 0.094, 0.114, 0.97 },  -- fondo de la ventana
    titleBar     = { 0.106, 0.118, 0.141, 1 },     -- barra de título
    surface      = { 0.067, 0.075, 0.090, 1 },     -- zonas de contenido (filas, árbol)
    input        = { 0.055, 0.063, 0.078, 1 },     -- cajas de texto
    border       = { 0.165, 0.180, 0.216, 1 },     -- bordes y separadores (1 px)
    borderStrong = { 0.235, 0.255, 0.302, 1 },     -- borde de botones y cajas
    text         = { 0.902, 0.910, 0.933 },        -- texto principal
    textDim      = { 0.545, 0.576, 0.639 },        -- texto secundario
    textMuted    = { 0.400, 0.427, 0.490 },        -- pistas y desactivado
    accent       = { 0.851, 0.643, 0.255 },        -- acento (dorado): pestaña activa, botón principal
    accentText   = { 0.165, 0.114, 0.024 },        -- texto sobre el acento
    hover        = { 1, 1, 1, 0.06 },              -- resaltado al pasar el ratón
    buttonBg     = { 1, 1, 1, 0.035 },             -- fondo de los botones secundarios
}
local UI = Theme.ui

Theme.colors = {
    -- Ficha, panel lateral y pestañas de texto
    detailBg    = UI.surface,                  -- fondo de la Ficha
    title       = UI.text,                     -- títulos de sección
    text        = { 0.800, 0.816, 0.851 },     -- texto
    note        = UI.textDim,                  -- notas
    band        = UI.titleBar,                 -- banda de recompensas
    bandTitle   = UI.accent,                   -- títulos en la banda y en Requisitos / ¿Qué falta?
    bandText    = UI.text,                     -- texto en la banda y en Requisitos / ¿Qué falta?
    bandNote    = UI.textDim,
    border      = UI.border,
    chainLine   = { UI.accent[1], UI.accent[2], UI.accent[3], 0.55 },   -- líneas acodadas de las cadenas
    -- resto de la ventana (y panel de seguimiento, menú de opciones): oscuro moderno
    panelBg     = UI.window,
    panelBorder = UI.border,
    tabText     = UI.textDim,
    selected    = { 0.96, 0.96, 0.98 },        -- borde de la misión que se está viendo (blanco: no es un estado)
    highlight   = UI.hover,
}

-- Colores por estado (tarjetas, cajas del árbol y etiqueta de la cabecera): fondo, borde y línea que sale de
-- la caja. El fondo es el de la ventana con un 22 % del color del borde.
Theme.status = {
    done    = { bg = { 0.133, 0.225, 0.181, 0.95 }, border = { 0.30, 0.69, 0.42 }, line = { 0.30, 0.69, 0.42, 0.85 } },
    inLog   = { bg = { 0.272, 0.231, 0.153, 0.95 }, border = { 0.93, 0.72, 0.29 }, line = { 0.93, 0.72, 0.29, 0.85 } },
    avail   = { bg = { 0.146, 0.207, 0.296, 0.95 }, border = { 0.36, 0.61, 0.94 }, line = { 0.36, 0.61, 0.94, 0.85 } },
    pending = { bg = { 0.247, 0.157, 0.157, 0.95 }, border = { 0.82, 0.38, 0.31 }, line = { 0.62, 0.62, 0.66, 0.8 } },
    unknown = { bg = { 0.188, 0.201, 0.230, 0.95 }, border = { 0.55, 0.58, 0.64 }, line = { 0.55, 0.58, 0.64, 0.8 } },
    any     = { bg = { 0.208, 0.194, 0.296, 0.95 }, border = { 0.64, 0.55, 0.94 }, line = { 0.64, 0.55, 0.94, 0.8 } },
}

-- Iconos del juego para los botones del árbol (si no existen, el botón sigue con texto)
Theme.ICONS = {
    zoomIn = "UI-HUD-Minimap-Zoom-In",
    zoomOut = "UI-HUD-Minimap-Zoom-Out",
    -- engranaje de las opciones: el primer atlas que exista; si no, el icono de Ingeniería (siempre existe)
    gear = { "questlog-icon-setting", "OptionsIcon-Brown" },
    gearFallback = "Interface\\Icons\\Trade_Engineering",
    -- lupa del buscador: atlas de la caja de búsqueda del juego; si no, el icono clásico
    search = "common-search-magnifyingglass",
    searchFallback = "Interface\\Common\\UI-Searchbox-Icon",
}

-- Fuentes de la Ficha y de los títulos de sección (objetos de fuente del juego)
Theme.FONTS = {
    title = "GameFontNormalLarge",
    text = "GameFontHighlight",
    band = "GameFontNormalLarge",
}

local atlasCache = {}
--- ¿Existe el atlas en este cliente?
function Theme.HasAtlas(name)
    if atlasCache[name] == nil then
        atlasCache[name] = (C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name)) ~= nil
    end
    return atlasCache[name]
end

--- Pone el atlas en la textura o, si no existe, un color liso.
function Theme.AtlasOr(tex, atlas, color)
    if Theme.HasAtlas(atlas) then
        tex:SetAtlas(atlas)
    else
        tex:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
    end
end

--- Fuente (ruta, tamaño, flags) de un objeto de fuente del juego, o nil si no existe.
function Theme.FontOf(name)
    local obj = _G[name]
    if type(obj) == "table" and obj.GetFont then
        local path, size, flags = obj:GetFont()
        if path and size then return path, size, flags end
    end
    return nil
end

--- Puntos de letra que el usuario suma o resta (opción "Tamaño de letra", QuestPrereqDB.fontSize).
function Theme.FontDelta()
    if ns.Options and ns.db then return ns.Options.Get("fontSize") end
    return 0
end

--- Aplica la fuente `key` (Theme.FONTS) con `bump` puntos más (y el tamaño de letra elegido); si no existe,
--- deja la que tenga con el bump.
function Theme.SetFont(fs, key, bump, fallbackPath, fallbackSize, fallbackFlags)
    local path, size, flags = Theme.FontOf(Theme.FONTS[key] or key)
    if not path then path, size, flags = fallbackPath, fallbackSize, fallbackFlags end
    if path and size then fs:SetFont(path, size + (bump or 0) + Theme.FontDelta(), flags or "") end
end

function Theme.SetColor(fs, key)
    local c = Theme.colors[key]
    if c then fs:SetTextColor(c[1], c[2], c[3]) end
end

---------------------------------------------------------------------------
-- Componentes del tema oscuro moderno
---------------------------------------------------------------------------
-- Fondo liso con borde de 1 px (textura blanca del juego teñida con SetBackdropColor/BorderColor).
Theme.WHITE = "Interface\\Buttons\\WHITE8X8"
Theme.FLAT = {
    bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

--- Pone el fondo liso a un marco con BackdropTemplate: color de fondo y de borde (tablas {r, g, b[, a]}).
function Theme.Flat(f, bg, border)
    f:SetBackdrop(Theme.FLAT)
    f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    if border then
        f:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
    else
        f:SetBackdropBorderColor(0, 0, 0, 0)
    end
end

local BUTTON_STYLES = {
    primary   = { bg = { UI.accent[1], UI.accent[2], UI.accent[3], 1 }, border = UI.accent, text = UI.accentText },
    secondary = { bg = UI.buttonBg, border = UI.borderStrong, text = UI.text },
    ghost     = { bg = { 0, 0, 0, 0 }, text = UI.textDim },
    -- filtros rápidos del buscador: apagado / elegido
    chip      = { bg = { 1, 1, 1, 0.03 }, border = UI.border, text = UI.textDim },
    chipOn    = { bg = { UI.accent[1], UI.accent[2], UI.accent[3], 0.16 }, border = UI.accent, text = UI.text },
}

--- Cambia el estilo de un botón de Theme.Button ("primary"|"secondary"|"ghost"|"chip"|"chipOn").
function Theme.StyleButton(b, kind)
    local st = BUTTON_STYLES[kind] or BUTTON_STYLES.secondary
    b.kind = kind
    Theme.Flat(b, st.bg, st.border)
    if b.label then b.label:SetTextColor(st.text[1], st.text[2], st.text[3]) end
end

--- Botón plano. kind: "primary"|"secondary" (por defecto)|"ghost". makeText(parent, template) opcional: crea
--- el texto (MainFrame pasa el suyo para que siga la opción de tamaño de letra).
--- Button:SetFontString y Button:Enable/Disable verificados en warcraft.wiki.gg; OnEnable/OnDisable figuran como
--- scripts de Frame en la página de ScriptRegion:HookScript (sin página propia). WHITE8X8: textura del juego usada en
--- los ejemplos de la wiki (BackdropTemplate, "Making resizable frames").
--- Desactivado: medio transparente (el texto del botón es propio y no cambia de color solo).
function Theme.Button(parent, text, width, kind, makeText)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width, 22)
    local label
    if makeText then
        label = makeText(b, "GameFontHighlightSmall")
    else
        label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    end
    label:SetPoint("CENTER")
    label:SetShadowOffset(0, 0)
    b:SetFontString(label)
    b.label = label
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(UI.hover[1], UI.hover[2], UI.hover[3], UI.hover[4])
    b:SetScript("OnDisable", function(self) self:SetAlpha(0.4) end)
    b:SetScript("OnEnable", function(self) self:SetAlpha(1) end)
    Theme.StyleButton(b, kind)
    b:SetText(text or "")
    return b
end

--- Caja de texto plana (EditBox con BackdropTemplate): fondo oscuro, borde que se ilumina con el foco y texto de
--- ayuda (`placeholder`) mientras está vacía. leftInset: sitio a la izquierda (p. ej. para una lupa).
--- EditBox:SetTextInsets, SetFontObject y los scripts OnEditFocusGained/Lost verificados en warcraft.wiki.gg.
function Theme.Input(parent, placeholder, leftInset, makeText)
    local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    box:SetHeight(24)
    box:SetFontObject("GameFontHighlight")
    box:SetTextInsets(leftInset or 8, 22, 0, 0)
    box:SetAutoFocus(false)
    Theme.Flat(box, UI.input, UI.borderStrong)
    local hint
    if makeText then
        hint = makeText(box, "GameFontDisable")
    else
        hint = box:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    end
    hint:SetPoint("LEFT", leftInset or 8, 0)
    hint:SetPoint("RIGHT", -22, 0)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(false)
    hint:SetTextColor(UI.textMuted[1], UI.textMuted[2], UI.textMuted[3])
    hint:SetText(placeholder or "")
    box.placeholder = hint
    function box:RefreshPlaceholder()
        local empty = (self:GetText() or "") == ""
        self.placeholder:SetShown(empty and not self:HasFocus())
    end
    box:HookScript("OnEditFocusGained", function(self)
        self:SetBackdropBorderColor(UI.accent[1], UI.accent[2], UI.accent[3], 0.8)
        self:RefreshPlaceholder()
    end)
    box:HookScript("OnEditFocusLost", function(self)
        self:SetBackdropBorderColor(UI.borderStrong[1], UI.borderStrong[2], UI.borderStrong[3], 1)
        self:RefreshPlaceholder()
    end)
    return box
end

--- Dibuja una marca de verificación con dos líneas dentro de `parent` (casillas de Requisitos, pasos hechos).
function Theme.DrawCheck(parent, size, color, thickness)
    local c = color or UI.text
    local pts = { { -0.42, 0.02 }, { -0.12, -0.30 }, { 0.42, 0.32 } }
    local lines = {}
    for i = 1, 2 do
        local line = parent:CreateLine(nil, "OVERLAY")
        line:SetThickness(thickness or 2)
        line:SetColorTexture(c[1], c[2], c[3], 1)
        line:SetStartPoint("CENTER", parent, pts[i][1] * size, pts[i][2] * size)
        line:SetEndPoint("CENTER", parent, pts[i + 1][1] * size, pts[i + 1][2] * size)
        lines[i] = line
    end
    return lines
end

--- Cambia el color de las líneas de DrawCheck / DrawCross y las muestra u oculta.
function Theme.PaintLines(lines, color, shown)
    for _, line in ipairs(lines) do
        line:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
        if shown then line:Show() else line:Hide() end
    end
end

--- Dibuja una "X" con dos líneas dentro de `parent` (botones de cerrar y de borrar). Frame:CreateLine verificada.
function Theme.DrawCross(parent, size, color, thickness)
    local lines = {}
    local c = color or UI.textDim
    local h = size / 2
    for i, sign in ipairs({ 1, -1 }) do
        local line = parent:CreateLine(nil, "OVERLAY")
        line:SetThickness(thickness or 1.5)
        line:SetColorTexture(c[1], c[2], c[3], 1)
        line:SetStartPoint("CENTER", parent, -h, -h * sign)
        line:SetEndPoint("CENTER", parent, h, h * sign)
        lines[i] = line
    end
    return lines
end
