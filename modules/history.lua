IPC = IPC or {}

local Json = require("modules/json")

local function try(fn)
    local ok, value = pcall(fn)
    if ok then
        return value
    end
    return nil
end

local LOOKBACK = "24h"

-- itemId -> { status = "loading" | "ready" | "error", points = {...} }
local cache = {}

local function onResponse(itemId, response)
    if not response.successful then
        cache[itemId] = { status = "error" }
        return
    end

    local ok, decoded = pcall(Json.decode, response.data)
    if not ok or type(decoded) ~= "table" or type(decoded.data) ~= "table" then
        cache[itemId] = { status = "error" }
        return
    end

    cache[itemId] = { status = "ready", points = decoded.data }
end

local function requestTimeseries(itemId)
    local hasPermission = try(function() return Plugin.HasPermission(PluginPermissions.httpAccess) end)
    if not hasPermission then
        cache[itemId] = { status = "error" }
        return
    end

    cache[itemId] = { status = "loading" }

    local ok, request = pcall(function()
        return HTTPRequest.new(Plugin.urls.prices, string.format("/api/v2/rs/timeseries?id=%d&lookback=%s", itemId, LOOKBACK))
    end)
    if not ok or request == nil then
        cache[itemId] = { status = "error" }
        return
    end

    pcall(function() request:AddHeader("User-Agent", "ImprovedPriceChecker/1.0 (RS3 plugin; github.com/JonathanA1995)") end)
    local getOk = pcall(function()
        request:Get(function(response) onResponse(itemId, response) end)
    end)
    if not getOk then
        cache[itemId] = { status = "error" }
    end
end

-- Fetches once per itemId per session; a failed/pending entry never
-- re-triggers a request, since callers may poll this every frame.
function IPC.GetPriceHistory(itemId)
    local entry = cache[itemId]
    if entry == nil then
        requestTimeseries(itemId)
        return nil
    end
    if entry.status == "ready" then
        return entry.points
    end
    return nil
end
