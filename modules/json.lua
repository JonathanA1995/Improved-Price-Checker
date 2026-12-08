-- Minimal JSON decoder (decode-only; nothing in this plugin needs encode).

local Json = {}

local function skipWhitespace(s, i)
    local _, stop = s:find("^%s*", i)
    return stop + 1
end

local decodeValue

local ESCAPES = {
    ["\""] = "\"", ["\\"] = "\\", ["/"] = "/",
    b = "\b", f = "\f", n = "\n", r = "\r", t = "\t",
}

local function decodeString(s, i)
    local parts = {}
    i = i + 1
    local start = i
    while true do
        local c = s:sub(i, i)
        if c == "" then
            error("unterminated string at position " .. start)
        elseif c == "\"" then
            parts[#parts + 1] = s:sub(start, i - 1)
            return table.concat(parts), i + 1
        elseif c == "\\" then
            parts[#parts + 1] = s:sub(start, i - 1)
            local escape = s:sub(i + 1, i + 1)
            if escape == "u" then
                local hex = s:sub(i + 2, i + 5)
                local codepoint = tonumber(hex, 16) or 0
                parts[#parts + 1] = codepoint < 128 and string.char(codepoint) or "?"
                i = i + 6
            else
                parts[#parts + 1] = ESCAPES[escape] or escape
                i = i + 2
            end
            start = i
        else
            i = i + 1
        end
    end
end

local function decodeNumber(s, i)
    local match = s:match("^-?%d+%.?%d*[eE]?[+-]?%d*", i)
    return tonumber(match), i + #match
end

local function decodeArray(s, i)
    local result = {}
    i = skipWhitespace(s, i + 1)
    if s:sub(i, i) == "]" then
        return result, i + 1
    end
    while true do
        local value
        value, i = decodeValue(s, i)
        result[#result + 1] = value
        i = skipWhitespace(s, i)
        local c = s:sub(i, i)
        if c == "," then
            i = skipWhitespace(s, i + 1)
        elseif c == "]" then
            return result, i + 1
        else
            error("expected ',' or ']' at position " .. i)
        end
    end
end

local function decodeObject(s, i)
    local result = {}
    i = skipWhitespace(s, i + 1)
    if s:sub(i, i) == "}" then
        return result, i + 1
    end
    while true do
        if s:sub(i, i) ~= "\"" then
            error("expected string key at position " .. i)
        end
        local key
        key, i = decodeString(s, i)
        i = skipWhitespace(s, i)
        if s:sub(i, i) ~= ":" then
            error("expected ':' at position " .. i)
        end
        i = skipWhitespace(s, i + 1)
        local value
        value, i = decodeValue(s, i)
        result[key] = value
        i = skipWhitespace(s, i)
        local c = s:sub(i, i)
        if c == "," then
            i = skipWhitespace(s, i + 1)
        elseif c == "}" then
            return result, i + 1
        else
            error("expected ',' or '}' at position " .. i)
        end
    end
end

decodeValue = function(s, i)
    local c = s:sub(i, i)
    if c == "\"" then
        return decodeString(s, i)
    elseif c == "{" then
        return decodeObject(s, i)
    elseif c == "[" then
        return decodeArray(s, i)
    elseif c == "t" and s:sub(i, i + 3) == "true" then
        return true, i + 4
    elseif c == "f" and s:sub(i, i + 4) == "false" then
        return false, i + 5
    elseif c == "n" and s:sub(i, i + 3) == "null" then
        return nil, i + 4
    elseif c == "-" or c:match("%d") then
        return decodeNumber(s, i)
    end
    error("unexpected character at position " .. i)
end

function Json.decode(s)
    local i = skipWhitespace(s, 1)
    local value = decodeValue(s, i)
    return value
end

return Json
