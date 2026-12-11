IPC = IPC or {}

local MAX_COMPONENT_DEPTH = 16

local state = {
    originalContent = nil,
    lastWrittenContent = nil,
    interfaceOpen = nil,
    openHookComponent = nil,
    totalComponent = nil,
    titleComponent = nil,
    originalTitle = nil,
    lastWrittenTitle = nil,
    itemLabels = {},
    ticksSinceScan = 0,
}

local function try(fn)
    local ok, value = pcall(fn)
    if ok then
        return value
    end
    return nil
end

local function priceCheckerInterfaceID()
    return try(function() return id.Interface.TRADE_PRICECHECKER end)
end

local function isPriceCheckerOpen()
    local interfaceID = priceCheckerInterfaceID()
    if interfaceID == nil then
        return false
    end
    return try(function() return ui.Interfaces:GetInterface(interfaceID) ~= nil end) or false
end

local function formatCoins(value)
    value = math.floor(value + 0.5)
    local sign = value < 0 and "-" or ""
    value = math.abs(value)
    local reversed = tostring(value):reverse():gsub("(%d%d%d)", "%1,")
    return sign .. reversed:reverse():gsub("^,", "")
end

local function parseDisplayedQuantity(text)
    if type(text) ~= "string" or text == "" then
        return nil
    end
    if text:find("<[bB][rR][^>]*>") == nil then
        return 1, "single-text"
    end

    local firstLine = text:gsub("<[bB][rR][^>]*>", "\n", 1):match("^([^\n]*)")
    firstLine = firstLine:gsub("<.->", ""):match("^%s*(.-)%s*$")
    local amount = firstLine:match("^([%d,]+)%s*[xX×]")
    if amount == nil then
        return nil
    end
    return tonumber((amount:gsub(",", ""))), "multi-text"
end

local function getNativeItemLabel(component)
    local content = try(function() return component.content end)
    if type(content) ~= "string" then
        return nil
    end
    local saved = state.itemLabels[component]
    if saved == nil then
        saved = { original = content, lastWritten = nil }
        state.itemLabels[component] = saved
    elseif content ~= saved.lastWritten then
        saved.original = content
        saved.lastWritten = nil
    end
    return saved.original
end

local function restoreItemLabels()
    for component, saved in pairs(state.itemLabels) do
        local current = try(function() return component.content end)
        if saved.lastWritten ~= nil and current == saved.lastWritten then
            pcall(function() component.content = saved.original end)
        end
    end
    state.itemLabels = {}
end

local function getPriceCheckerMode()
    local modeVar = try(function() return var.VarPlayer.OPTION_PRICECHECKER end)
    if modeVar == nil then
        local modeVarID = try(function() return id.VarPlayer.OPTION_PRICECHECKER end)
        if modeVarID ~= nil then
            modeVar = try(function() return var.VarPlayer.FromID(modeVarID) end)
        end
    end
    if modeVar == nil then
        return nil
    end

    local value = try(function() return modeVar.value end)
    if type(value) ~= "number" then
        return nil
    end
    if value == 0 then
        return "ge"
    elseif value == 1 then
        return "alch"
    end
    return nil
end

local function readPriceCheckerComponents()
    local items = {}
    local namedTotalID = try(function() return id.Component.TRADE_PRICECHECKER__TOTAL end)
    local totalComponent = type(namedTotalID) == "number" and namedTotalID >= 0
        and try(function() return ui.Interfaces:GetComponent(namedTotalID) end)
        or nil

    local itemsComponentID = try(function() return id.Component.TRADE_PRICECHECKER__ITEMS end)
    local itemsComponent = nil
    if type(itemsComponentID) == "number" and itemsComponentID >= 0 then
        itemsComponent = try(function() return ui.Interfaces:GetComponent(itemsComponentID) end)
    end

    if itemsComponent ~= nil then
        local pendingItem = nil
        pcall(function()
            itemsComponent:IterateDynamicComponents(function(child, visible)
                local itemID = try(function() return child.associatedObjectID end)
                if type(itemID) == "number" and itemID >= 0 then
                    local quantity = try(function() return child.associatedObjectQuantity end)
                    if type(quantity) ~= "number" or quantity < 1 then quantity = 1 end
                    items[#items + 1] = {
                        id = itemID,
                        quantity = quantity,
                        quantitySource = "component",
                        labelComponent = nil,
                    }
                    pendingItem = items[#items]
                else
                    local amountText = try(function() return child.content end)
                    if pendingItem ~= nil and type(amountText) == "string" then
                        local nativeLabel = getNativeItemLabel(child)
                        if pendingItem.labelComponent == nil then
                            pendingItem.labelComponent = child
                        end
                        local amount, source = parseDisplayedQuantity(nativeLabel)
                        if amount ~= nil and (pendingItem.quantitySource == "component" or source == "multi-text") then
                            pendingItem.quantity = amount
                            pendingItem.quantitySource = source
                        end
                    end
                end
                return false
            end)
        end)
    end

    return totalComponent, items
end

local function rememberNativeContent(component)
    local content = try(function() return component.content end)
    if type(content) ~= "string" then
        return nil
    end

    if state.lastWrittenContent == nil or content ~= state.lastWrittenContent then
        state.originalContent = content
        state.lastWrittenContent = nil
    end

    return content
end

local function restoreNative(component)
    if component == nil then
        state.originalContent = nil
        state.lastWrittenContent = nil
        return
    end

    local current = try(function() return component.content end)
    if state.lastWrittenContent ~= nil and current == state.lastWrittenContent then
        if state.originalContent ~= nil then
            pcall(function() component.content = state.originalContent end)
        end
    elseif type(current) == "string" then
        state.originalContent = current
    end

    state.lastWrittenContent = nil
end

local function findPriceCheckerTitle()
    local borderID = try(function() return id.Component.TRADE_PRICECHECKER__MAINMODAL_WINDOW_BORDER end)
    local border = type(borderID) == "number" and try(function()
        return ui.Interfaces:GetComponent(borderID)
    end) or nil
    if border == nil then
        return nil
    end

    local found = nil
    local function visit(component, depth)
        if component == nil or depth > MAX_COMPONENT_DEPTH or found ~= nil then
            return
        end
        local content = try(function() return component.content end)
        if type(content) == "string" and content:lower():find("price checker", 1, true) then
            found = component
            return
        end
        pcall(function()
            component:IterateDynamicComponents(function(child)
                visit(child, depth + 1)
                return found ~= nil
            end)
        end)
    end
    visit(border, 0)
    return found
end

local function restorePriceCheckerTitle()
    local component = state.titleComponent
    local current = component ~= nil and try(function() return component.content end) or nil
    if state.lastWrittenTitle ~= nil and current == state.lastWrittenTitle and state.originalTitle ~= nil then
        pcall(function() component.content = state.originalTitle end)
    end
    state.titleComponent = nil
    state.originalTitle = nil
    state.lastWrittenTitle = nil
end

local function updatePriceCheckerTitle(sellTotal, alchTotal)
    local component = findPriceCheckerTitle()
    if component == nil then
        return
    end
    if state.titleComponent ~= component then
        restorePriceCheckerTitle()
        state.titleComponent = component
    end

    local current = try(function() return component.content end)
    if type(current) ~= "string" then
        return
    end
    if state.lastWrittenTitle == nil or current ~= state.lastWrittenTitle then
        state.originalTitle = current
        state.lastWrittenTitle = nil
    end

    local totals = {}
    if sellTotal ~= nil then
        totals[#totals + 1] = "GE: " .. formatCoins(sellTotal)
    end
    if alchTotal ~= nil then
        totals[#totals + 1] = "Alch: " .. formatCoins(alchTotal)
    end
    if #totals == 0 then
        return
    end
    local title = string.format("%s  -  %s", state.originalTitle or current, table.concat(totals, "  "))
    if current ~= title then
        local wrote = pcall(function() component.content = title end)
        if wrote and try(function() return component.content end) == title then
            state.lastWrittenTitle = title
        end
    end
end

local function resolveMarketItemID(itemID)
    local itemConfig = try(function() return config.Obj.FromID(itemID) end)
    local configName = itemConfig ~= nil and try(function() return itemConfig.configName end) or nil
    if type(configName) ~= "string" then
        return itemID, nil
    end

    local baseName = configName:match("^[Cc][Ee][Rr][Tt]_(.+)$")
    if baseName == nil then
        return itemID
    end

    local unnotedConfig = try(function() return config.Obj[baseName] end)
    if unnotedConfig == nil then
        unnotedConfig = try(function() return config.Obj[baseName:upper()] end)
    end
    local unnotedID = unnotedConfig ~= nil and try(function() return unnotedConfig.id end) or nil
    if type(unnotedID) == "number" and unnotedID >= 0 then
        return unnotedID
    end
    return itemID
end

local function computeLiveTotals(items)
    local sellTotal = 0
    local hasUnavailablePrice = false

    for _, item in ipairs(items) do
        local lookupID = resolveMarketItemID(item.id)
        local price = IPC.GetPrice(lookupID)
        if price == nil or price.high == nil or price.low == nil then
            hasUnavailablePrice = true
            item.liveSellPrice = nil
            item.liveSellSubtotal = nil
        else
            local sellSubtotal = price.low * item.quantity
            item.liveSellPrice = price.low
            item.liveSellSubtotal = sellSubtotal
            sellTotal = sellTotal + sellSubtotal
        end
    end

    if hasUnavailablePrice then
        return nil
    end
    return sellTotal
end

local function updateItemLiveLabels(items)
    for _, item in ipairs(items) do
        local component = item.labelComponent
        local saved = component ~= nil and state.itemLabels[component] or nil
        if component ~= nil and saved ~= nil then
            local content = saved.original
            if item.liveSellPrice ~= nil then
                content = item.quantity == 1
                    and formatCoins(item.liveSellPrice)
                    or (formatCoins(item.quantity) .. " x " .. formatCoins(item.liveSellPrice)
                        .. "<br>=<br>" .. formatCoins(item.liveSellSubtotal))
            end
            local current = try(function() return component.content end)
            if current ~= content then
                local wrote = pcall(function() component.content = content end)
                if wrote and try(function() return component.content end) == content then
                    saved.lastWritten = content
                end
            else
                saved.lastWritten = content
            end
        end
    end
end

local function computeAlchTotal(items)
    local total = 0
    for _, item in ipairs(items) do
        local alchItemID = resolveMarketItemID(item.id)
        local itemConfig = try(function() return config.Obj.FromID(alchItemID) end)
        local itemValue = itemConfig ~= nil and try(function() return itemConfig.cost end) or nil
        if type(itemValue) == "number" and itemValue > 0 then
            total = total + math.floor(itemValue * 0.6) * item.quantity
        end
    end
    return total
end

local function buildDisplay(sellTotal)
    return "Total value:<br>" .. formatCoins(sellTotal)
end

local function setDisplay(component, content)
    local writeOK = pcall(function() component.content = content end)
    local readback = try(function() return component.content end)
    if writeOK and readback == content then
        state.lastWrittenContent = content
        return true
    end
    return false, readback
end

local function updateTotal()
    if not IPC.showPriceChecker then
        restoreNative(state.totalComponent)
        state.totalComponent = nil
        restoreItemLabels()
        restorePriceCheckerTitle()
        return
    end

    local interfaceID = priceCheckerInterfaceID()
    local interface = interfaceID ~= nil and try(function()
        return ui.Interfaces:GetInterface(interfaceID)
    end) or nil
    if interface == nil then
        restoreNative(state.totalComponent)
        state.totalComponent = nil
        return
    end

    local totalComponent, uiItems = readPriceCheckerComponents()
    if totalComponent == nil then
        restoreNative(state.totalComponent)
        state.totalComponent = nil
        return
    end
    state.totalComponent = totalComponent

    local originalContent = rememberNativeContent(totalComponent)
    if originalContent == nil then
        return
    end

    local mode = getPriceCheckerMode()
    if mode ~= "ge" then
        restoreNative(totalComponent)
        if mode == "alch" then
            restoreItemLabels()
            updatePriceCheckerTitle(nil, computeAlchTotal(uiItems))
        else
            restoreItemLabels()
            restorePriceCheckerTitle()
        end
        return
    end

    local items = uiItems

    if #items == 0 then
        restoreNative(totalComponent)
        return
    end

    local sellTotal = computeLiveTotals(items)
    updateItemLiveLabels(items)
    local alchTotal = computeAlchTotal(items)
    if sellTotal == nil then
        restoreNative(totalComponent)
        updatePriceCheckerTitle(nil, alchTotal)
        return
    end

    local content = buildDisplay(sellTotal)
    updatePriceCheckerTitle(sellTotal, alchTotal)
    if content ~= try(function() return totalComponent.content end) then
        local wrote = setDisplay(totalComponent, content)
        if not wrote then
            return
        end
    end
end

function IPC_PriceCheckerTotalSettingsChanged()
    if not IPC.showPriceChecker then
        restoreNative(state.totalComponent)
        state.totalComponent = nil
        restoreItemLabels()
        restorePriceCheckerTitle()
        return
    end
    if isPriceCheckerOpen() then
        pcall(updateTotal)
    end
end

Event.Logic.Subscribe("ipc_price_checker_total", function()
    if state.openHookComponent == nil then
        local gameAreaID = try(function() return id.Component.TOPLEVEL_V2__GAME_AREA end)
        local gameArea = gameAreaID ~= nil and try(function()
            return ui.Interfaces:GetComponent(gameAreaID)
        end) or nil
        if gameArea ~= nil then
            local hooked = pcall(function()
                gameArea:Subscribe(ui.Hook.ONSUBCHANGE, "ipc_price_checker_open", function()
                    if isPriceCheckerOpen() then
                        pcall(updateTotal)
                    end
                    return true
                end)
            end)
            if hooked then
                state.openHookComponent = gameArea
            end
        end
    end

    local isOpen = isPriceCheckerOpen()
    if isOpen ~= state.interfaceOpen then
        state.interfaceOpen = isOpen
        if isOpen then
            state.ticksSinceScan = 0
            pcall(updateTotal)
        else
            restoreNative(state.totalComponent)
            restoreItemLabels()
            restorePriceCheckerTitle()
            state.totalComponent = nil
            state.ticksSinceScan = 0
        end
    end
    if isOpen then
        state.ticksSinceScan = state.ticksSinceScan + 1
        if state.ticksSinceScan >= 25 then
            state.ticksSinceScan = 0
            pcall(updateTotal)
        end
    end
end)

function IPC_PriceCheckerTotalShutdown()
    restoreNative(state.totalComponent)
    state.totalComponent = nil
    restoreItemLabels()
    restorePriceCheckerTitle()
    if state.openHookComponent ~= nil then
        pcall(function()
            state.openHookComponent:Unsubscribe(ui.Hook.ONSUBCHANGE, "ipc_price_checker_open")
        end)
        state.openHookComponent = nil
    end
    Event.Logic.Unsubscribe("ipc_price_checker_total")
end
