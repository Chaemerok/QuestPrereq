local _, ns = ...

--[[
Búsqueda de misiones por nombre. Lua puro (testeable).
- Insensible a mayúsculas y acentos (UTF-8)
- Ignora puntuación
- Puntuación: exacta > empieza por > contiene la frase > contiene todas las palabras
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

local index = nil

function Search.InvalidateIndex()
    index = nil
end

local function buildIndex(provider)
    local list = {}
    provider:ForEachQuest(function(id, name, level)
        if name then
            list[#list + 1] = { id = id, name = name, level = level, norm = Search.Normalize(name) }
        end
    end)
    return list
end

local function score(entry, query, words)
    local n = entry.norm
    if n == query then return 100 end
    if n:sub(1, #query) == query then return 75 end
    if n:find(query, 1, true) then return 50 end
    for _, w in ipairs(words) do
        if not n:find(w, 1, true) then return 0 end
    end
    return 25
end

--- @return table lista de {id, name, level, score}; campo .total = nº total de coincidencias
function Search.Find(provider, text, maxResults)
    maxResults = maxResults or 10
    local query = Search.Normalize(text)
    if query == "" then return { total = 0 } end

    if not index then index = buildIndex(provider) end

    local words = {}
    for w in query:gmatch("%S+") do words[#words + 1] = w end

    local hits = {}
    for _, entry in ipairs(index) do
        local s = score(entry, query, words)
        if s > 0 then
            hits[#hits + 1] = { id = entry.id, name = entry.name, level = entry.level, score = s }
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
        if #exact == 1 then return exact end
        hits = exact
    end

    local result = { total = #hits }
    for i = 1, math.min(maxResults, #hits) do result[i] = hits[i] end
    return result
end
