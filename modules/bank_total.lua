IPC = IPC or {}

local function try(fn)
    local ok, value = pcall(fn)
    if ok then
        return value
    end
    return nil
end

local function formatCoins(n)
    n = math.floor(n + 0.5)
    local sign = n < 0 and "-" or ""
    n = math.abs(n)
    local reversed = tostring(n):reverse():gsub("(%d%d%d)", "%1,")
    return sign .. reversed:reverse():gsub("^,", "")
end

-- The plain native title text, captured the first time we see it (never
-- overwritten once set, so we always know what to rebuild from).
local baseTitle = nil
-- Our own last-written title, so a redraw sees "this is ours" and is
-- still safe to replace, rather than only ever matching baseTitle once.
local lastSetTitle = nil
local dirty = true

local function markDirty()
    dirty = true
end

pcall(function() Event.InventoryUpdated.Subscribe("ipc_bank_total", markDirty) end)
pcall(function() Event.InventoryAdded.Subscribe("ipc_bank_total", markDirty) end)
pcall(function() Event.InventoryRemoved.Subscribe("ipc_bank_total", markDirty) end)

local function getTitleComponent()
    local borderLayer = try(function() return ui.Interfaces:GetComponent(id.Component.BANK__BORDER_LAYER) end)
    if borderLayer == nil then
        return nil
    end
    return try(function() return borderLayer:GetChild(0, 14) end)
end

-- The game redraws the plain "Bank of Gielinor" title on its own from time
-- to time without firing an inventory event, so polling on inventory
-- changes alone isn't enough to notice it clobbered our text. Check on a
-- tick interval (cheap) rather than every Draw (every frame).
local RECHECK_TICK_INTERVAL = 2
local ticksSinceRecheck = 0

Event.Logic.Subscribe("ipc_bank_total_tick", function()
    ticksSinceRecheck = ticksSinceRecheck + 1
    if ticksSinceRecheck < RECHECK_TICK_INTERVAL then
        return
    end
    ticksSinceRecheck = 0

    if not IPC.showBankTotal or baseTitle == nil then
        return
    end

    local titleComponent = getTitleComponent()
    if titleComponent == nil then
        return
    end

    local content = try(function() return titleComponent.content end)
    if content == baseTitle then
        dirty = true
    end
end)

local function computeTotals()
    local inv = try(function() return Inventory.Find(config.Inv.BANK) end)
    local isValid = inv ~= nil and (try(function() return inv.isValid end) or false)
    if not isValid then
        return nil
    end

    local slots = try(function() return inv:GetSlots() end) or {}
    local totalGE, totalAlch = 0, 0
    for _, slot in ipairs(slots) do
        local count = slot ~= nil and try(function() return slot.count end) or nil
        local obj = slot ~= nil and try(function() return slot.obj end) or nil
        if count ~= nil and count > 0 and obj ~= nil then
            local itemId = try(function() return obj.id end)
            local cost = try(function() return obj.cost end)
            if itemId ~= nil then
                local margin = IPC.GetMargin(itemId)
                if margin ~= nil then
                    local gePrice = math.floor((margin.buy + margin.sell) / 2 + 0.5)
                    totalGE = totalGE + gePrice * count
                end
            end
            if cost ~= nil and cost > 0 then
                totalAlch = totalAlch + math.floor(cost * 0.6) * count
            end
        end
    end
    return totalGE, totalAlch
end

local function updateTitle()
    local borderLayer = try(function() return ui.Interfaces:GetComponent(id.Component.BANK__BORDER_LAYER) end)
    if borderLayer == nil then
        baseTitle = nil
        lastSetTitle = nil
        return
    end

    local titleComponent = try(function() return borderLayer:GetChild(0, 14) end)
    if titleComponent == nil then
        return
    end

    local content = try(function() return titleComponent.content end)
    if type(content) ~= "string" or content == "" then
        return
    end

    if baseTitle == nil and content ~= lastSetTitle then
        baseTitle = content
    end

    if not IPC.showBankTotal then
        if lastSetTitle ~= nil and content == lastSetTitle and baseTitle ~= nil then
            pcall(function() titleComponent.content = baseTitle end)
            lastSetTitle = nil
        end
        return
    end

    if not dirty then
        return
    end

    -- Something else changed the title since we last touched it - leave
    -- it alone rather than clobbering unknown state.
    if content ~= baseTitle and content ~= lastSetTitle then
        return
    end

    local totalGE, totalAlch = computeTotals()
    if totalGE == nil then
        return
    end
    dirty = false

    local newTitle = string.format("%s  -  GE: %s  Alch: %s", baseTitle, formatCoins(totalGE), formatCoins(totalAlch))
    pcall(function() titleComponent.content = newTitle end)
    lastSetTitle = newTitle
end

Event.Draw.Subscribe("ipc_bank_total", updateTitle)

function IPC_BankTotalShutdown()
    Event.Draw.Unsubscribe("ipc_bank_total")
    Event.Logic.Unsubscribe("ipc_bank_total_tick")
    pcall(function() Event.InventoryUpdated.Unsubscribe("ipc_bank_total") end)
    pcall(function() Event.InventoryAdded.Unsubscribe("ipc_bank_total") end)
    pcall(function() Event.InventoryRemoved.Unsubscribe("ipc_bank_total") end)
end
