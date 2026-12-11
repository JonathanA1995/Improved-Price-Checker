require("modules/settings")

local function try(fn)
    local ok, value = pcall(fn)
    if ok then
        return value
    end
    return nil
end

-- https://runescape.wiki/w/Grand_Exchange#Trade_tariff
local function geTaxFor(sellPrice)
    if sellPrice == nil or sellPrice < IPC.GE_TAX_EXEMPT_BELOW then
        return 0
    end
    return math.floor(sellPrice * IPC.GE_TAX_RATE)
end

-- GE Price Library (geprices, plugin 6414886) already maintains its own
-- cache and background refresh - getLatest is a live lookup into that,
-- so there's no staleness to track on our side, just an itemId that may
-- not be ready/found yet (it errors rather than returning nil).
function IPC.GetPrice(itemId)
    local latest = try(function() return geprices.getLatest(itemId) end)
    if latest == nil or latest.low == nil or latest.high == nil then
        return nil
    end
    return { low = latest.low, high = latest.high }
end

function IPC.ResolveMarketItemID(itemID)
    local itemConfig = try(function() return config.Obj.FromID(itemID) end)
    local configName = itemConfig ~= nil and try(function() return itemConfig.configName end) or nil
    if type(configName) ~= "string" then
        return itemID, false
    end

    local baseName = configName:match("^[Cc][Ee][Rr][Tt]_(.+)$")
    if baseName == nil then
        return itemID, false
    end

    local unnotedConfig = try(function() return config.Obj[baseName] end)
    if unnotedConfig == nil then
        unnotedConfig = try(function() return config.Obj[baseName:upper()] end)
    end
    local unnotedID = unnotedConfig ~= nil and try(function() return unnotedConfig.id end) or nil
    if type(unnotedID) == "number" and unnotedID >= 0 then
        return unnotedID, unnotedID ~= itemID
    end
    return itemID, false
end

-- The Wiki's high side is the instant-buy price and low is instant-sell.
-- Margin is high after GE tax minus low.
-- https://runescape.wiki/w/Grand_Exchange#Trade_tariff
function IPC.GetMargin(itemId)
    local latest = IPC.GetPrice(itemId)
    if latest == nil or latest.low == nil or latest.high == nil then
        return nil
    end
    local tax = geTaxFor(latest.high)
    local netSell = latest.high - tax
    return {
        buy = latest.high,
        sell = latest.low,
        tax = tax,
        netSell = netSell,
        margin = netSell - latest.low,
    }
end
