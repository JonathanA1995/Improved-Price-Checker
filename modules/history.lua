IPC = IPC or {}

local LOOKBACK = "24h"

-- itemId -> { status = "loading" | "ready" | "error", points = {...} }
local cache = {}

local function onSuccess(itemId, result)
    local points = type(result) == "table" and result.data or nil
    if type(points) ~= "table" then
        cache[itemId] = { status = "error" }
        return
    end
    cache[itemId] = { status = "ready", points = points }
end

local function onError(itemId)
    cache[itemId] = { status = "error" }
end

-- geprices.getTimeseries shares a single in-flight fetch across all
-- callers of the library, so it errors ("already in progress") rather
-- than queuing - caught here same as any other failure.
local function requestTimeseries(itemId)
    cache[itemId] = { status = "loading" }

    local ok = pcall(function()
        geprices.getTimeseries(itemId, LOOKBACK,
            function(result) onSuccess(itemId, result) end,
            function() onError(itemId) end)
    end)
    if not ok then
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
