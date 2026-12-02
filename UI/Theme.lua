local _, ns = ...

--[[
Tema "libro de misiones": paleta y tipografía comunes de la ventana, inspiradas en el registro de misiones del
juego (pergamino, títulos con la fuente de misiones, banda oscura de recompensas) pero con aspecto más limpio.

Texturas y fuentes de la interfaz del propio juego, por nombre (no se copia ningún fichero):
  atlas  QuestDetailsBackgrounds        pergamino del detalle del registro de misiones
  atlas  questlog-reward-tile-vertical  fondo de la banda de recompensas
  atlas  questlog-reward-header-top     borde superior de la banda
  file   Interface\QuestFrame\UI-QuestItemNameFrame   marco del nombre de un objeto de recompensa
  fuentes QuestTitleFont (títulos), QuestFont (texto), QuestFont_Huge (cabecera de recompensas)
Nombres sacados de la interfaz de mainline (QuestMapFrame.xml / QuestInfo.xml). Si un atlas o una fuente no
existe en el cliente (se comprueba con C_Texture.GetAtlasInfo / _G), se usa un color o la fuente de respaldo.

API verificada en warcraft.wiki.gg (2026-12-02): TextureBase:SetAtlas, TextureBase:SetTexture,
TextureBase:SetColorTexture, FontInstance:GetFont/SetFont/SetTextColor, C_Texture.GetAtlasInfo.
]]

local Theme = {}
ns.Theme = Theme

-- Paleta (r, g, b[, a])
Theme.colors = {
    parchment   = { 0.87, 0.80, 0.65, 1 },     -- respaldo del pergamino
    title       = { 0.10, 0.06, 0.02 },        -- títulos sobre pergamino (casi negro)
    text        = { 0.20, 0.13, 0.06 },        -- texto sobre pergamino (marrón oscuro)
    note        = { 0.42, 0.32, 0.20 },        -- notas sobre pergamino
    band        = { 0.16, 0.10, 0.06, 0.97 },  -- respaldo de la banda de recompensas
    bandTitle   = { 0.902, 0.788, 0.671 },     -- cabecera de la banda (mismo tono que el juego)
    bandText    = { 0.96, 0.93, 0.88 },        -- texto en la banda
    bandNote    = { 0.75, 0.68, 0.58 },
    border      = { 0.45, 0.33, 0.18 },        -- borde de los paneles de pergamino
    chainLine   = { 0.72, 0.58, 0.36, 0.9 },   -- líneas acodadas de la lista (cadenas)
    -- resto de la ventana: cuero oscuro con bordes de bronce
    panelBg     = { 0.09, 0.065, 0.04, 0.92 },
    panelBorder = { 0.55, 0.42, 0.22 },
    tabBg       = { 0.16, 0.11, 0.07, 0.95 },
    tabBorder   = { 0.40, 0.30, 0.18 },
    tabText     = { 0.90, 0.80, 0.65 },
    tabActiveBg = { 0.80, 0.70, 0.50, 0.97 },  -- pestaña activa en tono pergamino
    tabActiveBorder = { 0.90, 0.70, 0.32 },
    tabActiveText   = { 0.15, 0.09, 0.03 },
    selected    = { 1.00, 0.82, 0.00 },        -- borde de la misión que se está viendo
    highlight   = { 1.00, 0.90, 0.60, 0.08 },  -- resaltado al pasar el ratón
    treeShade   = { 0.06, 0.04, 0.02, 0.62 },  -- velo sobre el pergamino del árbol
}

-- Colores por estado (tarjetas y cajas del árbol): fondo, borde y línea que sale de la caja.
-- Tonos apagados sobre cuero; el rojo de "no cumple" es teja, no rojo puro.
Theme.status = {
    done    = { bg = { 0.12, 0.22, 0.10, 0.92 }, border = { 0.45, 0.75, 0.35 }, line = { 0.45, 0.75, 0.35, 0.9 } },
    inLog   = { bg = { 0.28, 0.21, 0.07, 0.92 }, border = { 0.95, 0.75, 0.25 }, line = { 0.95, 0.75, 0.25, 0.9 } },
    avail   = { bg = { 0.08, 0.16, 0.24, 0.92 }, border = { 0.45, 0.70, 0.95 }, line = { 0.45, 0.70, 0.95, 0.9 } },
    pending = { bg = { 0.22, 0.10, 0.08, 0.92 }, border = { 0.75, 0.38, 0.30 }, line = { 0.70, 0.62, 0.52, 0.8 } },
    unknown = { bg = { 0.15, 0.13, 0.11, 0.92 }, border = { 0.55, 0.50, 0.45 }, line = { 0.55, 0.50, 0.45, 0.8 } },
    any     = { bg = { 0.10, 0.08, 0.06, 0.95 }, border = { 0.75, 0.65, 0.95 }, line = { 0.75, 0.65, 0.95, 0.8 } },
}

-- Iconos del juego para los botones del árbol (si no existen, el botón sigue con texto)
Theme.ICONS = {
    zoomIn = "UI-HUD-Minimap-Zoom-In",
    zoomOut = "UI-HUD-Minimap-Zoom-Out",
    -- engranaje de las opciones: el primer atlas que exista; si no, el icono de Ingeniería (siempre existe)
    gear = { "questlog-icon-setting", "OptionsIcon-Brown" },
    gearFallback = "Interface\\Icons\\Trade_Engineering",
}

Theme.ATLAS = {
    parchment = "QuestDetailsBackgrounds",
    band = "questlog-reward-tile-vertical",
    bandTop = "questlog-reward-header-top",
}
Theme.ITEM_NAME_FRAME = "Interface\\QuestFrame\\UI-QuestItemNameFrame"

Theme.FONTS = {
    title = "QuestTitleFont",
    text = "QuestFont",
    band = "QuestFont_Huge",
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
