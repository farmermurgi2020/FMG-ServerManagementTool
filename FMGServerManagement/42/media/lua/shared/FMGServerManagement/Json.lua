-- FMG Server Management Tool: small JSON writer and reader for the mod's own files (state, outbox, board).
-- Tables with keys 1..n (and nothing else) are written as arrays, other tables as objects with sorted keys,
-- so the same data always gives the same text (the board file is rewritten only when its text changes).
require "FMGServerManagement/Core"
local SM = FMGServerManagement
local J = {}
SM.Json = J

local ESC = { ['"'] = '\\"', ['\\'] = '\\\\', ['\b'] = '\\b', ['\f'] = '\\f', ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t' }

local function encStr(s)
    return '"' .. s:gsub('[%c"\\]', function(c)
        return ESC[c] or string.format("\\u%04x", c:byte())
    end) .. '"'
end

local function isArray(t)
    local n = 0
    for k in pairs(t) do
        if type(k) ~= "number" or k < 1 or k ~= math.floor(k) then return false end
        n = n + 1
    end
    for i = 1, n do if t[i] == nil then return false end end
    return true, n
end

local function enc(v, out, depth)
    if depth > 40 then error("json: too deep") end
    local t = type(v)
    if t == "nil" then out[#out + 1] = "null"
    elseif t == "boolean" then out[#out + 1] = v and "true" or "false"
    elseif t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then out[#out + 1] = "null"
        elseif v == math.floor(v) and math.abs(v) < 1e15 then out[#out + 1] = string.format("%.0f", v)
        else out[#out + 1] = string.format("%.6g", v) end
    elseif t == "string" then out[#out + 1] = encStr(v)
    elseif t == "table" then
        local arr, n = isArray(v)
        if arr and n > 0 then
            out[#out + 1] = "["
            for i = 1, n do
                if i > 1 then out[#out + 1] = "," end
                enc(v[i], out, depth + 1)
            end
            out[#out + 1] = "]"
        else
            local keys = {}
            for k in pairs(v) do keys[#keys + 1] = tostring(k) end
            table.sort(keys)
            out[#out + 1] = "{"
            for i, k in ipairs(keys) do
                local val = v[k]
                if val == nil then val = v[tonumber(k)] end
                if i > 1 then out[#out + 1] = "," end
                out[#out + 1] = encStr(k)
                out[#out + 1] = ":"
                enc(val, out, depth + 1)
            end
            out[#out + 1] = "}"
        end
    else
        out[#out + 1] = "null"
    end
end

function J.encode(v)
    local out = {}
    enc(v, out, 0)
    return table.concat(out)
end

-- reader --------------------------------------------------------------------------------------------------------
local function skip(s, i)
    while true do
        local c = s:sub(i, i)
        if c == " " or c == "\n" or c == "\r" or c == "\t" then i = i + 1 else return i end
    end
end

local dec
local function decStr(s, i)
    local out, j = {}, i + 1
    while true do
        local c = s:sub(j, j)
        if c == "" then error("json: unfinished string") end
        if c == '"' then return table.concat(out), j + 1 end
        if c == "\\" then
            local e = s:sub(j + 1, j + 1)
            if e == "u" then
                local code = tonumber(s:sub(j + 2, j + 5), 16)
                if not code then error("json: bad \\u escape") end
                out[#out + 1] = code < 128 and string.char(code) or "?"
                j = j + 6
            else
                local map = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }
                out[#out + 1] = map[e] or e
                j = j + 2
            end
        else
            out[#out + 1] = c
            j = j + 1
        end
    end
end

dec = function(s, i)
    i = skip(s, i)
    local c = s:sub(i, i)
    if c == "{" then
        local obj = {}
        i = skip(s, i + 1)
        if s:sub(i, i) == "}" then return obj, i + 1 end
        while true do
            if s:sub(i, i) ~= '"' then error("json: key expected at " .. i) end
            local k
            k, i = decStr(s, i)
            i = skip(s, i)
            if s:sub(i, i) ~= ":" then error("json: ':' expected at " .. i) end
            local v
            v, i = dec(s, i + 1)
            obj[k] = v
            i = skip(s, i)
            local d = s:sub(i, i)
            if d == "}" then return obj, i + 1 end
            if d ~= "," then error("json: ',' or '}' expected at " .. i) end
            i = skip(s, i + 1)
        end
    elseif c == "[" then
        local arr = {}
        i = skip(s, i + 1)
        if s:sub(i, i) == "]" then return arr, i + 1 end
        while true do
            local v
            v, i = dec(s, i)
            arr[#arr + 1] = v
            i = skip(s, i)
            local d = s:sub(i, i)
            if d == "]" then return arr, i + 1 end
            if d ~= "," then error("json: ',' or ']' expected at " .. i) end
            i = i + 1
        end
    elseif c == '"' then
        return decStr(s, i)
    elseif s:sub(i, i + 3) == "true" then return true, i + 4
    elseif s:sub(i, i + 4) == "false" then return false, i + 5
    elseif s:sub(i, i + 3) == "null" then return nil, i + 4
    else
        local num = s:match("^-?%d+%.?%d*[eE]?[-+]?%d*", i)
        if not num or num == "" then error("json: unexpected '" .. c .. "' at " .. i) end
        return tonumber(num), i + #num
    end
end

-- returns the value, or nil and the reason
function J.decode(s)
    if type(s) ~= "string" or s == "" then return nil, "empty" end
    local ok, v, i = pcall(dec, s, 1)
    if not ok then return nil, tostring(v) end
    if skip(s, i) <= #s then return nil, "json: trailing text" end
    return v
end

-- files: the whole text in one write; nil and the reason on failure
function J.writeFile(name, value)
    local ok, err = pcall(function()
        local text = J.encode(value)
        local w = getFileWriter(name, true, false)
        if not w then error("no writer") end
        w:write(text)
        w:close()
    end)
    if not ok then return nil, tostring(err) end
    return true
end

function J.readFile(name)
    local text
    local ok, err = pcall(function()
        local r = getFileReader(name, false)
        if not r then return end
        local lines = {}
        while true do
            local line = r:readLine()
            if line == nil then break end
            lines[#lines + 1] = line
        end
        r:close()
        text = table.concat(lines, "\n")
    end)
    if not ok then return nil, tostring(err) end
    if not text then return nil, "missing" end
    return J.decode(text)
end
