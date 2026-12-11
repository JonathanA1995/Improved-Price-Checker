IPC = IPC or {}

local ROW_HEIGHT = 25
local MARGIN_X = 8
local ROW_Y_OFFSET = 2
local EXTRA_HEIGHT = 8
local DESCRIPTION_LINE_HEIGHT = 18
local ICON_SIZE = 23
local ICON_X = 8
local TEXT_X_WITH_ICON = 33
local LAST_FRAME_OR_DESCRIPTION_DYNAMIC_ID = 9

local ADVANCED_WIDTH = 230
local EXPERT_WIDTH = 270
local DIVIDER_HEIGHT = 9
local SQUARE_SIZE = 8
local SQUARE_X = MARGIN_X
local ADV_LABEL_X = SQUARE_X + SQUARE_SIZE + 6
local AMBER_HEX = "ffde00"
local RED_HEX = "ff3b3b"
local DIVIDER_COLOUR = Vector4.new(0.55, 0.47, 0.32, 0.6)
local SQUARE_GREEN = Vector4.new(0.25, 0.75, 0.25, 1.0)
local SQUARE_AMBER = Vector4.new(1.0, 0.65, 0.0, 1.0)

local CAPTION_HEIGHT = 16
local CAPTION_COLOUR = Vector4.new(0.75, 0.68, 0.55, 1.0)
local CAPTION_FONT = id.Font.MUSEO_SANS_11PT_REGULAR

local VOLUME_PLOT_HEIGHT = 22
local VOLUME_ROW_HEIGHT = CAPTION_HEIGHT + VOLUME_PLOT_HEIGHT
local VOLUME_TARGET_BUCKETS = 24

local INFOBOX_LAYERS = {
    "TOPLEVEL_V2__INFOBOX_TOP_LAYER",
    "TOPLEVEL_V2__INFOBOX_BOTTOM_LAYER",
}

local layerState = {}
local pendingItem = nil
local drawFrame = 0

local function try(fn)
    local ok, value = pcall(fn)
    if ok then
        return value
    end
    return nil
end

local function isExamineEntry(entry)
    local verb = try(function() return entry.verbText end)
    if type(verb) == "string" and verb:upper() == "EXAMINE" then
        return true
    end
    return try(function() return entry.actionVerbType end) == MiniMenuActionVerbType.EXAMINE
end

local function entryItemConfig(entry)
    local config = try(function() return entry.objData.config end)
    if config == nil then
        config = try(function() return entry.componentData.objConfig end)
    end
    return config
end

local function entryItemQuantity(entry)
    local componentData = try(function() return entry.componentData end)
    local objData = try(function() return entry.objData end)
    local sourceComponent = componentData ~= nil and try(function() return componentData.component end) or nil
    local candidates = {}
    if componentData ~= nil then
        candidates[#candidates + 1] = try(function() return componentData.associatedObjectQuantity end)
        candidates[#candidates + 1] = try(function() return componentData.quantity end)
        candidates[#candidates + 1] = try(function() return componentData.objCount end)
    end
    if sourceComponent ~= nil then
        candidates[#candidates + 1] = try(function() return sourceComponent.associatedObjectQuantity end)
    end
    if objData ~= nil then
        candidates[#candidates + 1] = try(function() return objData.associatedObjectQuantity end)
        candidates[#candidates + 1] = try(function() return objData.quantity end)
        candidates[#candidates + 1] = try(function() return objData.objCount end)
    end
    for _, quantity in ipairs(candidates) do
        if type(quantity) == "number" and quantity >= 1 then
            return math.floor(quantity)
        end
    end
    return 1
end

local function captureItem(entry)
    if not isExamineEntry(entry) then
        return false
    end

    local itemConfig = entryItemConfig(entry)
    local itemID = itemConfig ~= nil and try(function() return itemConfig.id end) or nil
    if itemID == nil then
        pendingItem = nil
        return false
    end

    local priceLookupID, isNoted = IPC.ResolveMarketItemID(itemID)
    local marketConfig = try(function() return config.Obj.FromID(priceLookupID) end) or itemConfig

    local previousTooltipTexts = {}
    for name, state in pairs(layerState) do
        if type(state.text) == "string" and state.text ~= "" then
            previousTooltipTexts[name] = state.text
        end
    end
    pendingItem = {
        id = itemID,
        priceLookupID = priceLookupID,
        isNoted = isNoted,
        quantity = entryItemQuantity(entry),
        cost = try(function() return marketConfig.cost end),
        buyLimit = try(function() return marketConfig.stockmarketBuyLimit end),
        isStockmarket = try(function() return marketConfig.isStockmarket end) or false,
        expiresAtFrame = drawFrame + 120,
        previousTooltipTexts = previousTooltipTexts,
        transitionedLayers = {},
    }
    return true
end

local function detectSelectedItem(event)
    local entry = try(function() return event.entry end)
    if entry ~= nil then
        if isExamineEntry(entry) then
            captureItem(entry)
        else
            pendingItem = nil
        end
    end
end

local function formatNumber(n)
    n = math.floor(n + 0.5)
    local sign = n < 0 and "-" or ""
    n = math.abs(n)
    local reversed = tostring(n):reverse():gsub("(%d%d%d)", "%1,")
    return sign .. reversed:reverse():gsub("^,", "")
end

local function colourTag(value, text)
    return string.format("<col=%s>%s</col>", value < 0 and RED_HEX or AMBER_HEX, text)
end

local function buildRows(item, margin)
    if item == nil or not item.isStockmarket then
        return {}
    end

    if margin == nil then
        return { "No live GE price available" }
    end

    local gePrice = math.floor((margin.buy + margin.sell) / 2 + 0.5)
    local rows = {
        "~" .. formatNumber(gePrice) .. " coins",
    }

    if item.isNoted and item.quantity > 1 then
        rows[#rows + 1] = "Sell: " .. formatNumber(margin.sell) .. " ("
            .. formatNumber(margin.sell * item.quantity) .. ") coins"
    end

    if item.cost and item.cost > 0 then
        local highAlch = math.floor(item.cost * 0.6)
        rows[#rows + 1] = "=" .. formatNumber(highAlch) .. " coins"
    end

    return rows
end

local function buildPriceRow(item, label, value, square)
    local row = { kind = "price", label = label, value = value, square = square }
    if item.isNoted and item.quantity > 1 then
        row.stackTotal = value * item.quantity
    end
    return row
end

local function buildAdvancedRows(item, margin)
    if margin == nil then
        return { { kind = "text", label = "No live GE price available" } }
    end

    local rows = {
        buildPriceRow(item, "Buy price", margin.buy, SQUARE_GREEN),
        buildPriceRow(item, "Sell price", margin.sell, SQUARE_AMBER),
        { kind = "divider" },
        { kind = "stat", label = "Margin", value = margin.margin },
        { kind = "stat", label = "ROI", value = margin.sell ~= 0 and (margin.margin / margin.sell * 100) or 0, isPercent = true },
    }

    if item.cost and item.cost > 0 then
        local highAlch = math.floor(item.cost * 0.6)
        rows[#rows + 1] = { kind = "divider" }
        rows[#rows + 1] = { kind = "alch", label = "High alch", value = highAlch, diff = highAlch - margin.sell }
    end

    if item.buyLimit and item.buyLimit > 0 then
        rows[#rows + 1] = { kind = "stat", label = "Buy limit", value = item.buyLimit }
    end

    return rows
end

local function sumVolumes(points)
    local total = 0
    for _, point in ipairs(points) do
        total = total + (point.lowPriceVolume or 0) + (point.highPriceVolume or 0)
    end
    return total
end

local function buildExpertRows(item, margin, history)
    if margin == nil then
        return { { kind = "text", label = "No live GE price available" } }
    end

    local dailyVolume = history ~= nil and sumVolumes(history) or nil

    local rows = {
        buildPriceRow(item, "Buy price", margin.buy, SQUARE_GREEN),
        buildPriceRow(item, "Sell price", margin.sell, SQUARE_AMBER),
    }

    if IPC.showGraphs ~= false and history ~= nil then
        rows[#rows + 1] = { kind = "volumegraph", points = history }
    end

    rows[#rows + 1] = { kind = "divider" }
    rows[#rows + 1] = { kind = "stat", label = "Margin", value = margin.margin }

    if item.buyLimit and item.buyLimit > 0 then
        rows[#rows + 1] = { kind = "stat", label = "Potential profit", value = margin.margin * item.buyLimit }
    end

    if dailyVolume ~= nil then
        rows[#rows + 1] = { kind = "stat", label = "Margin x volume", value = margin.margin * dailyVolume }
    end

    rows[#rows + 1] = { kind = "stat", label = "ROI", value = margin.sell ~= 0 and (margin.margin / margin.sell * 100) or 0, isPercent = true }

    if item.cost and item.cost > 0 then
        local lowAlch = math.floor(item.cost * 0.4)
        local highAlch = math.floor(item.cost * 0.6)
        rows[#rows + 1] = { kind = "divider" }
        rows[#rows + 1] = { kind = "alch", label = "Low alch", value = lowAlch, diff = lowAlch - margin.sell }
        rows[#rows + 1] = { kind = "alch", label = "High alch", value = highAlch, diff = highAlch - margin.sell }
    end

    rows[#rows + 1] = { kind = "divider" }

    if item.buyLimit and item.buyLimit > 0 then
        rows[#rows + 1] = { kind = "stat", label = "Buy limit", value = item.buyLimit }
    end

    if dailyVolume ~= nil then
        rows[#rows + 1] = { kind = "stat", label = "Daily volume", value = dailyVolume }
    end

    return rows
end

local ROW_HEIGHTS_BY_KIND = {
    divider = DIVIDER_HEIGHT,
    volumegraph = VOLUME_ROW_HEIGHT,
}

local function advancedRowsHeight(rows)
    local total = 0
    for _, row in ipairs(rows) do
        total = total + (ROW_HEIGHTS_BY_KIND[row.kind] or ROW_HEIGHT)
    end
    return total
end

local function resizeKeepingBottom(layer, width, newHeight)
    local x = try(function() return layer.x end)
    local y = try(function() return layer.y end)
    local oldHeight = try(function() return layer.height end)
    if x ~= nil and y ~= nil and oldHeight ~= nil then
        pcall(function() layer:SetPos(x, y + (oldHeight - newHeight)) end)
    end
    pcall(function() layer:SetSize(width, newHeight) end)
end

local function keepTooltipInsideModal(layer)
    local modalID = try(function() return id.Component.TOPLEVEL_V2__MOVEABLE_MODAL_WINDOWS end)
    if type(modalID) ~= "number" or modalID < 0 then
        return
    end

    local modal = try(function() return ui.Interfaces:GetComponent(modalID) end)
    local modalPosition = modal ~= nil and try(function() return modal.xyGlobal end) or nil
    local layerPosition = try(function() return layer.xyGlobal end)
    local modalWidth = modal ~= nil and try(function() return modal.width end) or nil
    local modalHeight = modal ~= nil and try(function() return modal.height end) or nil
    local layerWidth = try(function() return layer.width end)
    local layerHeight = try(function() return layer.height end)
    local x = try(function() return layer.x end)
    local y = try(function() return layer.y end)
    if modalPosition == nil or layerPosition == nil or type(modalWidth) ~= "number"
        or type(modalHeight) ~= "number" or type(layerWidth) ~= "number"
        or type(layerHeight) ~= "number" or x == nil or y == nil then
        return
    end

    local modalLeft = try(function() return modalPosition.x end)
    local layerLeft = try(function() return layerPosition.x end)
    local modalTop = try(function() return modalPosition.y end)
    local layerTop = try(function() return layerPosition.y end)
    if type(modalLeft) ~= "number" or type(layerLeft) ~= "number"
        or type(modalTop) ~= "number" or type(layerTop) ~= "number" then
        return
    end

    local modalRight = modalLeft + modalWidth
    local modalBottom = modalTop + modalHeight
    local layerRight = layerLeft + layerWidth
    local layerBottom = layerTop + layerHeight
    local adjustedLeft = layerLeft
    local adjustedTop = layerTop
    if layerWidth >= modalWidth then
        adjustedLeft = modalLeft
    elseif layerLeft < modalLeft then
        adjustedLeft = modalLeft
    elseif layerRight > modalRight then
        adjustedLeft = modalRight - layerWidth
    end

    if layerHeight >= modalHeight then
        adjustedTop = modalTop
    elseif layerTop < modalTop then
        adjustedTop = modalTop
    elseif layerBottom > modalBottom then
        adjustedTop = modalBottom - layerHeight
    end

    if adjustedLeft ~= layerLeft or adjustedTop ~= layerTop then
        pcall(function()
            layer:SetPos(x + adjustedLeft - layerLeft, y + adjustedTop - layerTop)
        end)
    end
end

-- Components returned by IterateDynamicComponents can't be compared by
-- identity, so this ceiling (everything native had before we added
-- anything) is how we tell native's rows apart from ours.
local function maxDynamicID(layer)
    local maxID = LAST_FRAME_OR_DESCRIPTION_DYNAMIC_ID
    pcall(function()
        layer:IterateDynamicComponents(function(child)
            local dynamicID = try(function() return child.dynamicID end)
            if dynamicID ~= nil and dynamicID > maxID then
                maxID = dynamicID
            end
            return false
        end)
    end)
    return maxID
end

local function isOptionalRow(child, ceiling, keepIDs)
    local dynamicID = try(function() return child.dynamicID end)
    if dynamicID == nil or dynamicID <= LAST_FRAME_OR_DESCRIPTION_DYNAMIC_ID or dynamicID > ceiling then
        return false
    end
    return keepIDs == nil or not keepIDs[dynamicID]
end

local function hideOptionalRows(layer, ceiling, keepIDs)
    pcall(function()
        layer:IterateDynamicComponents(function(child)
            if isOptionalRow(child, ceiling, keepIDs) then
                child.hidden = true
            end
            return false
        end)
    end)
end

local function findNativeIcon(layer, matches)
    local found = nil
    pcall(function()
        layer:IterateDynamicComponents(function(child)
            local dynamicID = try(function() return child.dynamicID end)
            local content = try(function() return child.content end)
            if dynamicID ~= nil and type(content) == "string" and matches(content) then
                found = try(function() return layer:GetChild(0, dynamicID - 1) end)
            end
            return false
        end)
    end)
    return found
end

local function isGePriceLine(content)
    return content:sub(1, 1) == "~"
end

local function isAlchLine(content)
    return content:sub(1, 1) == "=" and content:find("coins", 1, true) ~= nil
end

local function getDescription(layer)
    return try(function() return layer:GetChild(0, LAST_FRAME_OR_DESCRIPTION_DYNAMIC_ID) end)
end

local function destroyOwnRows(state)
    if state == nil or state.rows == nil then
        return
    end
    for _, row in ipairs(state.rows) do
        pcall(function() row:Destroy() end)
    end
    state.rows = nil
    state.icons = nil
end

local function createOwnRows(layer, state, rows, icons, baseY, width, font)
    local created = {}
    local activeIcons = {}
    local iconDynamicIDs = {}
    for index, text in ipairs(rows) do
        local y = baseY + ROW_Y_OFFSET + (index - 1) * ROW_HEIGHT
        local icon = icons[index]
        local textX = MARGIN_X

        if icon ~= nil then
            pcall(function() icon.hidden = false end)
            pcall(function() icon:SetPos(ICON_X, y) end)
            pcall(function() icon:SetSize(ICON_SIZE, ICON_SIZE) end)
            pcall(function() icon:MoveToFront() end)
            textX = TEXT_X_WITH_ICON
            activeIcons[#activeIcons + 1] = icon
            local dynamicID = try(function() return icon.dynamicID end)
            if dynamicID ~= nil then
                iconDynamicIDs[dynamicID] = true
            end
        end

        local label = try(function() return ui.Text.new(layer) end)
        if label ~= nil then
            pcall(function() label.hidden = false end)
            pcall(function() label.content = text end)
            pcall(function() label.colour = Vector4.new(1.0, 0.87, 0.0, 1.0) end)
            pcall(function() label.alpha = 1.0 end)
            pcall(function() label.maxLines = 1 end)
            pcall(function() label.alignVertical = ui.AlignMode.CENTRE end)
            pcall(function() label.alignHorizontal = ui.AlignMode.TOPLEFT end)
            if font ~= nil then
                pcall(function() label.font = font end)
            end
            pcall(function() label:SetPos(textX, y) end)
            pcall(function() label:SetSize(width - textX - MARGIN_X, ROW_HEIGHT) end)
            pcall(function() label:MoveToFront() end)
            created[#created + 1] = label
        end
    end
    state.rows = created
    state.icons = activeIcons
    state.iconDynamicIDs = iconDynamicIDs
end

local function addAdvancedText(layer, created, x, y, w, content, align, font, height, colour)
    local label = try(function() return ui.Text.new(layer) end)
    if label == nil then
        return
    end
    pcall(function() label.hidden = false end)
    pcall(function() label.content = content end)
    pcall(function() label.colour = colour or Vector4.new(1.0, 1.0, 1.0, 1.0) end)
    pcall(function() label.alpha = 1.0 end)
    pcall(function() label.maxLines = 1 end)
    pcall(function() label.alignVertical = ui.AlignMode.CENTRE end)
    pcall(function() label.alignHorizontal = align end)
    if font ~= nil then
        pcall(function() label.font = font end)
    end
    pcall(function() label:SetPos(x, y) end)
    pcall(function() label:SetSize(w, height or ROW_HEIGHT) end)
    pcall(function() label:MoveToFront() end)
    created[#created + 1] = label
end

local function addBar(layer, created, x, y, w, h, colour)
    if h < 0.5 then
        return
    end
    local bar = try(function() return ui.Rectangle.new(layer) end)
    if bar == nil then
        return
    end
    pcall(function() bar.hidden = false end)
    pcall(function() bar.fill = true end)
    pcall(function() bar.colour = colour end)
    pcall(function() bar:SetSize(w, h) end)
    pcall(function() bar:SetPos(x, y) end)
    pcall(function() bar:MoveToFront() end)
    created[#created + 1] = bar
end

local function downsampleVolumeBuckets(points, targetCount)
    local count = #points
    local buckets = math.min(targetCount, count)
    if buckets < 1 then
        return {}
    end

    local bucketSize = count / buckets
    local result = {}
    for bucket = 1, buckets do
        local startIndex = math.floor((bucket - 1) * bucketSize) + 1
        local endIndex = math.max(startIndex, math.min(count, math.floor(bucket * bucketSize)))

        local bought, sold = 0, 0
        for i = startIndex, endIndex do
            local point = points[i]
            bought = bought + (point.highPriceVolume or 0)
            sold = sold + (point.lowPriceVolume or 0)
        end
        result[bucket] = { bought = bought, sold = sold }
    end
    return result
end

local function createVolumeGraphRow(layer, created, x, y, w, points)
    addAdvancedText(
        layer, created, x, y, w / 2, "Volume",
        ui.AlignMode.TOPLEFT, CAPTION_FONT, CAPTION_HEIGHT, CAPTION_COLOUR
    )
    addAdvancedText(
        layer, created, x, y, w, "bought / sold",
        ui.AlignMode.BOTTOMRIGHT, CAPTION_FONT, CAPTION_HEIGHT, CAPTION_COLOUR
    )

    local plotY = y + CAPTION_HEIGHT
    local baseline = plotY + VOLUME_PLOT_HEIGHT / 2
    local buckets = downsampleVolumeBuckets(points, VOLUME_TARGET_BUCKETS)

    local maxVolume = 0
    for _, bucket in ipairs(buckets) do
        maxVolume = math.max(maxVolume, bucket.bought, bucket.sold)
    end
    if maxVolume <= 0 then
        return
    end

    local count = #buckets
    local slot = w / count
    local barWidth = math.max(1, slot - 1)
    local halfHeight = VOLUME_PLOT_HEIGHT / 2
    for index, bucket in ipairs(buckets) do
        local barX = x + (index - 1) * slot
        local boughtHeight = bucket.bought / maxVolume * halfHeight
        local soldHeight = bucket.sold / maxVolume * halfHeight
        addBar(layer, created, barX, baseline - boughtHeight, barWidth, boughtHeight, SQUARE_GREEN)
        addBar(layer, created, barX, baseline, barWidth, soldHeight, SQUARE_AMBER)
    end
end

local function rowValueText(row)
    if row.kind == "price" or (row.kind == "stat" and not row.isPercent) then
        local value = formatNumber(row.value)
        if row.stackTotal ~= nil then
            value = value .. " (" .. formatNumber(row.stackTotal) .. ")"
        end
        return colourTag(row.value, value)
    end
    if row.kind == "stat" and row.isPercent then
        return colourTag(row.value, string.format("%.2f%%", row.value))
    end
    if row.kind == "alch" then
        local text = string.format("<col=%s>%s</col>", AMBER_HEX, formatNumber(row.value))
        if row.diff ~= nil then
            text = text .. " " .. colourTag(row.diff, "(" .. formatNumber(row.diff) .. ")")
        end
        return text
    end
    return nil
end

local function createAdvancedRows(layer, state, rows, baseY, width, font)
    local created = {}
    local y = baseY + ROW_Y_OFFSET

    for _, row in ipairs(rows) do
        if row.kind == "divider" then
            local line = try(function() return ui.Rectangle.new(layer) end)
            if line ~= nil then
                pcall(function() line.hidden = false end)
                pcall(function() line.fill = true end)
                pcall(function() line.colour = DIVIDER_COLOUR end)
                pcall(function() line:SetPos(MARGIN_X, y + math.floor(DIVIDER_HEIGHT / 2)) end)
                pcall(function() line:SetSize(width - MARGIN_X * 2, 1) end)
                pcall(function() line:MoveToFront() end)
                created[#created + 1] = line
            end
            y = y + DIVIDER_HEIGHT
        elseif row.kind == "text" then
            addAdvancedText(layer, created, MARGIN_X, y, width - MARGIN_X * 2, row.label, ui.AlignMode.TOPLEFT, font)
            y = y + ROW_HEIGHT
        elseif row.kind == "volumegraph" then
            createVolumeGraphRow(layer, created, MARGIN_X, y, width - MARGIN_X * 2, row.points)
            y = y + VOLUME_ROW_HEIGHT
        else
            if row.square ~= nil then
                local square = try(function() return ui.Rectangle.new(layer) end)
                if square ~= nil then
                    pcall(function() square.hidden = false end)
                    pcall(function() square.fill = true end)
                    pcall(function() square.colour = row.square end)
                    pcall(function() square:SetPos(SQUARE_X, y + math.floor((ROW_HEIGHT - SQUARE_SIZE) / 2)) end)
                    pcall(function() square:SetSize(SQUARE_SIZE, SQUARE_SIZE) end)
                    pcall(function() square:MoveToFront() end)
                    created[#created + 1] = square
                end
            end

            local labelX = row.square ~= nil and ADV_LABEL_X or MARGIN_X
            local rowWidth = width - labelX - MARGIN_X
            addAdvancedText(layer, created, labelX, y, rowWidth, row.label, ui.AlignMode.TOPLEFT, font)
            addAdvancedText(layer, created, labelX, y, rowWidth, rowValueText(row) or "", ui.AlignMode.BOTTOMRIGHT, font)
            y = y + ROW_HEIGHT
        end
    end

    state.rows = created
    state.icons = nil
    state.iconDynamicIDs = nil
end

local function processLayer(name)
    local layer = try(function() return ui.Interfaces:GetComponent(id.Component[name]) end)
    if layer == nil then
        return
    end

    local description = getDescription(layer)
    local text = ""
    if description ~= nil then
        local content = try(function() return description.content end)
        text = type(content) == "string" and content or ""
    end

    if text == "" then
        if pendingItem ~= nil and pendingItem.previousTooltipTexts ~= nil
            and pendingItem.previousTooltipTexts[name] ~= nil then
            pendingItem.transitionedLayers[name] = true
        end
        destroyOwnRows(layerState[name])
        layerState[name] = nil
        return
    end

    local state = layerState[name]
    if state == nil then
        state = {}
        layerState[name] = state
    end

    local liveHeight = try(function() return layer.height end)
    local tier = IPC.examineType or "Basic"
    local showHeader = IPC.showHeader ~= false
    local settingsKey = tier .. "|" .. tostring(showHeader)
    local pendingBaseline = pendingItem ~= nil and pendingItem.previousTooltipTexts ~= nil
        and pendingItem.previousTooltipTexts[name] or nil
    local itemReady = pendingItem ~= nil and (
        pendingBaseline == nil
        or text ~= pendingBaseline
        or pendingItem.transitionedLayers[name] == true
    )
    local itemChanged = itemReady
        and (state.item == nil or state.item.id ~= pendingItem.id
            or state.item.quantity ~= pendingItem.quantity
            or state.item.isNoted ~= pendingItem.isNoted
            or state.item.priceLookupID ~= pendingItem.priceLookupID)

    local priceArrived = false
    if state.pending and state.item ~= nil and state.item.isStockmarket then
        priceArrived = try(function() return IPC.GetMargin(state.item.priceLookupID) end) ~= nil
    end

    local historyArrived = false
    if state.volumePending and state.item ~= nil and state.item.isStockmarket then
        historyArrived = try(function() return IPC.GetPriceHistory(state.item.priceLookupID) end) ~= nil
    end

    local rebuilt = text ~= state.text
        or itemChanged
        or liveHeight == nil or liveHeight ~= state.height
        or priceArrived
        or historyArrived
        or state.settingsKey ~= settingsKey

    if text ~= state.text or itemChanged then
        if pendingItem ~= nil and itemReady then
            state.item = pendingItem
            pendingItem = nil
        elseif text ~= state.text then
            state.item = nil
        end
    end
    state.text = text
    state.settingsKey = settingsKey

    if not rebuilt then
        return
    end

    local currentItem = state.item

    if currentItem == nil or not currentItem.isStockmarket then
        state.height = nil
        state.pending = nil
        state.volumePending = nil
        destroyOwnRows(state)
        pcall(function() description.hidden = false end)
        return
    end

    local margin = try(function() return IPC.GetMargin(currentItem.priceLookupID) end)
    state.pending = margin == nil

    destroyOwnRows(state)

    state.nativeCeiling = maxDynamicID(layer)

    pcall(function() description.hidden = not showHeader end)

    local font = try(function() return description.font end)
    local descY = try(function() return description.y end)
    if descY == nil then
        return
    end

    local lineCount = 0
    if showHeader then
        lineCount = 1
        local wrapWidth = tier == "Advanced" and ADVANCED_WIDTH
            or tier == "Expert" and EXPERT_WIDTH
            or try(function() return layer.width end)
        if type(wrapWidth) == "number" then
            wrapWidth = wrapWidth - MARGIN_X * 2
        end
        if font ~= nil and type(wrapWidth) == "number" and wrapWidth > 0 then
            local fontObj = try(function() return config.Font.FromID(font) end)
            if fontObj ~= nil then
                local count = try(function() return fontObj:GetStringLineCount(text, wrapWidth) end)
                if type(count) == "number" and count > 0 then
                    lineCount = count
                end
            end
        end
    end
    local baseY = descY + lineCount * DESCRIPTION_LINE_HEIGHT

    if tier == "Advanced" then
        local rows = buildAdvancedRows(currentItem, margin)
        if #rows == 0 then
            state.height = nil
            return
        end

        hideOptionalRows(layer, state.nativeCeiling)

        local newHeight = baseY + advancedRowsHeight(rows) + EXTRA_HEIGHT
        resizeKeepingBottom(layer, ADVANCED_WIDTH, newHeight)
        state.height = newHeight

        createAdvancedRows(layer, state, rows, baseY, ADVANCED_WIDTH, font)
        return
    end

    if tier == "Expert" then
        local history = margin ~= nil and try(function() return IPC.GetPriceHistory(currentItem.priceLookupID) end) or nil
        state.volumePending = margin ~= nil and history == nil

        local rows = buildExpertRows(currentItem, margin, history)
        if #rows == 0 then
            state.height = nil
            return
        end

        hideOptionalRows(layer, state.nativeCeiling)

        local newHeight = baseY + advancedRowsHeight(rows) + EXTRA_HEIGHT
        resizeKeepingBottom(layer, EXPERT_WIDTH, newHeight)
        state.height = newHeight

        createAdvancedRows(layer, state, rows, baseY, EXPERT_WIDTH, font)
        return
    end

    local rows = buildRows(currentItem, margin)
    if #rows == 0 then
        state.height = nil
        return
    end

    local icons = {
        findNativeIcon(layer, isGePriceLine),
        findNativeIcon(layer, isAlchLine),
    }

    hideOptionalRows(layer, state.nativeCeiling)

    local width = try(function() return layer.width end)
    if width == nil then
        return
    end

    local newHeight = baseY + ROW_HEIGHT * #rows + EXTRA_HEIGHT
    resizeKeepingBottom(layer, width, newHeight)
    state.height = newHeight

    createOwnRows(layer, state, rows, icons, baseY, width, font)
end

local function checkAllLayers()
    drawFrame = drawFrame + 1
    if pendingItem ~= nil and pendingItem.expiresAtFrame ~= nil and drawFrame > pendingItem.expiresAtFrame then
        pendingItem = nil
    end

    for _, name in ipairs(INFOBOX_LAYERS) do
        processLayer(name)
    end
end

local function syncRowAlpha()
    for name, state in pairs(layerState) do
        if state.rows ~= nil and #state.rows > 0 then
            local layer = try(function() return ui.Interfaces:GetComponent(id.Component[name]) end)
            if layer ~= nil and state.nativeCeiling ~= nil then
                hideOptionalRows(layer, state.nativeCeiling, state.iconDynamicIDs)
                keepTooltipInsideModal(layer)
            end

            local description = layer ~= nil and getDescription(layer) or nil
            local alpha = description ~= nil and try(function() return description.alpha end) or nil
            if alpha ~= nil then
                for _, row in ipairs(state.rows) do
                    pcall(function() row.alpha = alpha end)
                end
                if state.icons ~= nil then
                    for _, icon in ipairs(state.icons) do
                        pcall(function() icon.alpha = alpha end)
                    end
                end
            end
        end
    end
end

local lastPrintedError = nil
local function runSafely(fn)
    local ok, err = pcall(fn)
    if not ok and err ~= lastPrintedError then
        lastPrintedError = err
        print(string.format("[IPC tooltip] error: %s", tostring(err)))
    end
end

Event.MiniMenuEntrySelected.Subscribe("ipc_tooltip_selected", detectSelectedItem)
Event.Draw.Subscribe("ipc_tooltip_tick", function()
    runSafely(checkAllLayers)
    runSafely(syncRowAlpha)
end)

function IPC_TooltipShutdown()
    Event.MiniMenuEntrySelected.Unsubscribe("ipc_tooltip_selected")
    Event.Draw.Unsubscribe("ipc_tooltip_tick")
end
