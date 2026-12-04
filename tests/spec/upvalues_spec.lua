-- El juego usa Lua 5.1: una función no puede tener más de 60 upvalues ("function at line N has more than 60
-- upvalues" y el fichero no carga). Los tests locales corren en un Lua más nuevo (límite 255), así que no lo
-- notan al cargar el addon: aquí se compila cada fichero del .toc con `luac -l -l` y se cuentan.
-- En Lua 5.2+ la cuenta incluye _ENV, así que el límite queda un poco más estricto que en el juego.
local LIMIT = 60

local function tocFiles()
    local files = {}
    for raw in io.lines("QuestPrereq.toc") do
        local line = raw:gsub("\r", "")
        if line:match("%.lua$") and not line:match("^#") then
            files[#files + 1] = line:gsub("\\", "/")
        end
    end
    return files
end

local function luacAvailable()
    local p = io.popen("luac -v 2>&1")
    if not p then return false end
    local out = p:read("*a") or ""
    p:close()
    return out:match("Lua") ~= nil
end

describe("Límite de upvalues de Lua 5.1", function()
    if not luacAvailable() then
        pending("luac no está disponible")
        return
    end

    it("ninguna función del addon pasa de " .. LIMIT .. " upvalues", function()
        local over = {}
        for _, file in ipairs(tocFiles()) do
            local p = assert(io.popen('luac -p -l -l "' .. file .. '" 2>&1'))
            local out = p:read("*a")
            p:close()
            local where
            for line in out:gmatch("[^\n]+") do
                where = line:match("^%s*%a*%s*function <([^>]+)>") or where
                local n = tonumber(line:match("(%d+) upvalues?"))
                if n and n > LIMIT then over[#over + 1] = (where or file) .. ": " .. n end
            end
        end
        assert.are.same({}, over)
    end)
end)
