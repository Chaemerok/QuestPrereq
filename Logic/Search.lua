local _, ns = ...

--[[
Búsqueda de misiones por nombre. Lua puro (testeable).
- Insensible a mayúsculas y acentos (UTF-8)
- Ignora puntuación
- Puntuación: exacta > empieza por > contiene la frase > contiene todas las palabras
- También por nombre en inglés (alias), por zona/mazmorra/banda/clase, por el PNJ que la da o la recoge y por objeto
  (recompensa, objeto que pide o que la empieza)
  (ver categoryTags)
]]

local Search = {}
ns.Search = Search

local ACCENTS = {
    ["á"] = "a", ["à"] = "a", ["ä"] = "a", ["â"] = "a", ["Á"] = "a", ["À"] = "a", ["Ä"] = "a", ["Â"] = "a",
    ["é"] = "e", ["è"] = "e", ["ë"] = "e", ["ê"] = "e", ["É"] = "e", ["È"] = "e", ["Ë"] = "e", ["Ê"] = "e",
    ["í"] = "i", ["ì"] = "i", ["ï"] = "i", ["î"] = "i", ["Í"] = "i", ["Ì"] = "i", ["Ï"] = "i", ["Î"] = "i",
    ["ó"] = "o", ["ò"] = "o", ["ö"] = "o", ["ô"] = "o", ["Ó"] = "o", ["Ò"] = "o", ["Ö"] = "o", ["Ô"] = "o",
    ["ú"] = "u", ["ù"] = "u", ["ü"] = "u", ["û"] = "u", ["Ú"] = "u", ["Ù"] = "u", ["Ü"] = "u", ["Û"] = "u",
    ["ã"] = "a", ["Ã"] = "a", ["å"] = "a", ["Å"] = "a", ["õ"] = "o", ["Õ"] = "o", ["ø"] = "o", ["Ø"] = "o",
    ["ý"] = "y", ["ÿ"] = "y", ["Ý"] = "y",
    ["æ"] = "ae", ["Æ"] = "ae", ["œ"] = "oe", ["Œ"] = "oe",
    ["ñ"] = "n", ["Ñ"] = "n", ["ç"] = "c", ["Ç"] = "c", ["ß"] = "ss",
    ["¡"] = "", ["¿"] = "", ["«"] = "", ["»"] = "",
}

-- Apóstrofos: se quitan sin dejar hueco, para que "Hogger's" y "hoggers" coincidan.
local APOSTROPHE_ASCII = "['`]"
local APOSTROPHE_UTF8 = "\226\128[\152\153]"   -- ‘ ’ (U+2018, U+2019)
local GENERAL_PUNCT = "\226\128[\128-\191]"     -- U+2000–U+203F: “ ” – — … espacios tipográficos

function Search.Normalize(s)
    if not s then return "" end
    s = s:gsub(APOSTROPHE_UTF8, ""):gsub(APOSTROPHE_ASCII, "")
    s = s:gsub(GENERAL_PUNCT, " ")
    s = s:gsub("[\192-\223][\128-\191]", ACCENTS) -- caracteres UTF-8 de 2 bytes
    s = s:lower()
    s = s:gsub("[%p]", " ")
    s = s:gsub("%s+", " ")
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local index, byId = nil, nil
local itemIndex = nil

function Search.InvalidateIndex()
    index, byId, itemIndex = nil, nil, nil
end

-- Una misión que admite más de estas clases se considera "para todos", no "de clase".
local MAX_CLASSES_FOR_CLASS_QUEST = 4

--- ¿Está activo el bit n (1-based) de mask? (sin librería bit; máscaras de QuestieDB: bit classId - 1)
local function hasBit(mask, n)
    return math.floor(mask / 2 ^ (n - 1)) % 2 == 1
end

--[[
Etiquetas de categoría de una misión: nombres (normalizados) de su zona/mazmorra/banda y de su clase.
resolver (opcional, lo construye Core con la API del juego y el proveedor):
  resolver.ZoneNames(zoneId)    -> { "Profundidades de Roca Negra", "blackrock depths", ... } | nil
  resolver.ClassNames(classId)  -> { "Chamán", "SHAMAN" } | nil
  resolver.NumClasses           -> nº de classID a recorrer
  resolver.ItemEntries()        -> lista de objetos para buscar por objeto (ver buildItemIndex) | nil si aún no
                                   está (se vuelve a pedir en cada búsqueda hasta que llegue)
  resolver.ItemName(itemId)     -> "Jarra de termitas vacía" | nil (objetos de la propia misión: info.itemIds).
                                   Etiqueta con kind = "item".
  resolver.NpcName(npcId)       -> "Mariscal McBride" | nil (PNJ que da o recoge la misión: info.starterNpcs /
                                   info.enderNpcs). Etiqueta con kind = "starter" | "ender" | "both".
]]
local function categoryTags(info, resolver, cache)
    if not (info and resolver) then return nil end
    local tags = {}
    local function addAll(names)
        for _, n in ipairs(names or {}) do
            local norm = Search.Normalize(n)
            if norm ~= "" then tags[#tags + 1] = { norm = norm, label = n } end
        end
    end
    if info.zoneId and resolver.ZoneNames then
        local key = "z" .. info.zoneId
        if cache[key] == nil then cache[key] = resolver.ZoneNames(info.zoneId) or false end
        addAll(cache[key] or nil)
    end
    if info.classes and resolver.ClassNames then
        local ids = {}
        for classId = 1, resolver.NumClasses or 13 do
            if hasBit(info.classes, classId) then ids[#ids + 1] = classId end
        end
        if #ids <= MAX_CLASSES_FOR_CLASS_QUEST then
            for _, classId in ipairs(ids) do
                local key = "c" .. classId
                if cache[key] == nil then cache[key] = resolver.ClassNames(classId) or false end
                addAll(cache[key] or nil)
            end
        end
    end
    if resolver.NpcName and (info.starterNpcs or info.enderNpcs) then
        local roles, order = {}, {}
        local function addRole(ids, role)
            for _, npcId in ipairs(ids or {}) do
                if not roles[npcId] then order[#order + 1] = npcId; roles[npcId] = role
                elseif roles[npcId] ~= role then roles[npcId] = "both" end
            end
        end
        addRole(info.starterNpcs, "starter")
        addRole(info.enderNpcs, "ender")
        for _, npcId in ipairs(order) do
            local key = "n" .. npcId
            if cache[key] == nil then
                local name = resolver.NpcName(npcId)
                cache[key] = (type(name) == "string" and name ~= "") and { name, Search.Normalize(name) } or false
            end
            local c = cache[key]
            if c and c[2] ~= "" then tags[#tags + 1] = { norm = c[2], label = c[1], kind = roles[npcId] } end
        end
    end
    if resolver.ItemName and info.itemIds then
        for _, itemId in ipairs(info.itemIds) do
            local key = "i" .. itemId
            if cache[key] == nil then
                local name = resolver.ItemName(itemId)
                cache[key] = (type(name) == "string" and name ~= "") and { name, Search.Normalize(name) } or false
            end
            local c = cache[key]
            if c and c[2] ~= "" then tags[#tags + 1] = { norm = c[2], label = c[1], kind = "item" } end
        end
    end
    if tags[1] then return tags end
    return nil
end

local function buildIndex(provider, resolver)
    local list, cache = {}, {}
    provider:ForEachQuest(function(id, name, level, info)
        if name then
            local entry = { id = id, name = name, level = level, norm = Search.Normalize(name) }
            if info and info.altName then
                local alt = Search.Normalize(info.altName)
                if alt ~= "" and alt ~= entry.norm then entry.alt = alt end
            end
            entry.tags = categoryTags(info, resolver, cache)
            if info then entry.races, entry.classes = info.races, info.classes end
            list[#list + 1] = entry
        end
    end)
    return list
end

--- Objetos que tienen que ver con misiones: { {id, name, altName?, rewards?, related?, starts?}, ... }
--- → { {norm, alt, label, quests = { {questId, kind}, ... }}, ... }; kind = "reward" | "item" (lo pide) | "starts".
local function buildItemIndex(list)
    local out = {}
    for _, e in ipairs(list) do
        local quests = {}
        for _, q in ipairs(e.rewards or {}) do quests[#quests + 1] = { q, "reward" } end
        for _, q in ipairs(e.related or {}) do quests[#quests + 1] = { q, "item" } end
        if e.starts then quests[#quests + 1] = { e.starts, "starts" } end
        local norm = Search.Normalize(e.name)
        if norm ~= "" and quests[1] then
            local item = { norm = norm, label = e.name, quests = quests }
            local alt = e.altName and Search.Normalize(e.altName)
            if alt and alt ~= "" and alt ~= norm then item.alt = alt end
            out[#out + 1] = item
        end
    end
    return out
end

--- Puntuación de un texto normalizado: exacta 100 > empieza por 75 > contiene la frase 50 > todas las palabras 25.
local function scoreText(n, query, words)
    if n == query then return 100 end
    if n:sub(1, #query) == query then return 75 end
    if n:find(query, 1, true) then return 50 end
    for _, w in ipairs(words) do
        if not n:find(w, 1, true) then return 0 end
    end
    return 25
end

-- Nombre en el idioma del cliente > alias en inglés (un punto menos) > categoría (zona/clase: 15).
local CATEGORY_SCORE = 15

local function score(entry, query, words)
    local best = scoreText(entry.norm, query, words)
    if entry.alt then
        local s = scoreText(entry.alt, query, words) - 1
        if s > best then best = s end
    end
    if best > 0 then return best end
    for _, tag in ipairs(entry.tags or {}) do
        if scoreText(tag.norm, query, words) > 0 then return CATEGORY_SCORE, tag.label, tag.kind end
    end
    return 0
end

--- ¿Puede hacerla el personaje? filter = { raceId, classId } (cualquiera puede faltar: entonces no filtra).
local function available(entry, filter)
    if filter.raceId and entry.races and not entry.races[filter.raceId] then return false end
    if filter.classId and entry.classes and not hasBit(entry.classes, filter.classId) then return false end
    return true
end

--- @param resolver table|nil  ver categoryTags (zona/clase); sin él solo se busca por nombre
--- @param filter table|nil    { raceId, classId }: oculta las misiones de otra raza o clase (cuenta en .hidden)
--- @return table lista de {id, name, level, score, via, viaKind}; via = zona/clase/PNJ por la que coincidió (si no
---         fue por nombre); viaKind = "starter" | "ender" | "both" si fue por un PNJ que la da o la recoge,
---         "reward" | "item" | "starts" si fue por un objeto (recompensa, lo pide, la empieza);
---         campos .total = nº de coincidencias visibles, .hidden = nº ocultas por el filtro (nil sin filtro)
function Search.Find(provider, text, maxResults, resolver, filter)
    maxResults = maxResults or 10
    local query = Search.Normalize(text)
    if query == "" then return { total = 0 } end

    if not index then
        index, byId = buildIndex(provider, resolver), {}
        for _, entry in ipairs(index) do byId[entry.id] = entry end
    end
    if not itemIndex and resolver and resolver.ItemEntries then
        local list = resolver.ItemEntries()
        if list then itemIndex = buildItemIndex(list) end
    end

    local words = {}
    for w in query:gmatch("%S+") do words[#words + 1] = w end

    local hits, hidden, seen = {}, 0, {}
    local function add(entry, s, via, viaKind)
        seen[entry.id] = true
        if filter and not available(entry, filter) then
            hidden = hidden + 1
        else
            hits[#hits + 1] = { id = entry.id, name = entry.name, level = entry.level, score = s, via = via,
                                viaKind = viaKind }
        end
    end
    for _, entry in ipairs(index) do
        local s, via, viaKind = score(entry, query, words)
        if s > 0 then add(entry, s, via, viaKind) end
    end
    -- por objeto (recompensa, lo pide o la empieza): cada misión una vez, si no coincidió ya por otra cosa
    for _, item in ipairs(itemIndex or {}) do
        if scoreText(item.norm, query, words) > 0 or (item.alt and scoreText(item.alt, query, words) > 0) then
            for _, qk in ipairs(item.quests) do
                local entry = byId[qk[1]]
                if entry and not seen[entry.id] then add(entry, CATEGORY_SCORE, item.label, qk[2]) end
            end
        end
    end

    table.sort(hits, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
        return a.id < b.id
    end)

    -- Si hay una coincidencia exacta, devolver solo las exactas
    if hits[1] and hits[1].score == 100 then
        local exact = {}
        for _, h in ipairs(hits) do
            if h.score == 100 then exact[#exact + 1] = h end
        end
        exact.total = #exact
        if filter then exact.hidden = hidden end
        if #exact == 1 then return exact end
        hits = exact
    end

    local result = { total = #hits }
    if filter then result.hidden = hidden end
    for i = 1, math.min(maxResults, #hits) do result[i] = hits[i] end
    return result
end
