IPC = IPC or {}

local ROW_GAP = 7
local ROW_BASE_HEIGHT = 46
local DESCRIPTION_LINE_HEIGHT = 15
local SCROLL_STEP = 42
local ROW_X = 5
local ROW_WIDTH_INSET = 10
local TITLE_X = 5
local TITLE_Y = 5
local DESCRIPTION_X = 5
local DESCRIPTION_Y = 25
local CONTROL_WIDTH = 150
local CONTROL_RIGHT_INSET = 12

local ROW_COLOURS = {
    Vector4.new(46 / 255, 40 / 255, 37 / 255, 1.0),
    Vector4.new(53 / 255, 46 / 255, 42 / 255, 1.0),
}
local TITLE_COLOUR = Vector4.new(180 / 255, 160 / 255, 146 / 255, 1.0)
local DESCRIPTION_COLOUR = Vector4.new(219 / 255, 207 / 255, 199 / 255, 1.0)
local SCROLL_TRACK_COLOUR = Vector4.new(32 / 255, 28 / 255, 26 / 255, 1.0)
local SCROLL_THUMB_COLOUR = Vector4.new(180 / 255, 160 / 255, 146 / 255, 1.0)

local function try(fn)
    local ok, value = pcall(fn)
    if ok then
        return value
    end
    return nil
end

local function currentTypeID()
    for index, name in ipairs(IPC.EXAMINE_TYPES) do
        if name == IPC.examineType then
            return index
        end
    end
    return 1
end

local created = {}
local positions = {}
local scrollParent = nil
local scrollTrack = nil
local scrollThumb = nil
local scrollY = 0
local maxScroll = 0
local viewportHeight = 0
local thumbHeight = 0
local scrollbarX = 0

local function updateScrollThumb()
    if scrollThumb == nil then
        return
    end
    local travel = math.max(0, viewportHeight - thumbHeight)
    local y = maxScroll > 0 and math.floor(scrollY / maxScroll * travel) or 0
    pcall(function() scrollThumb:SetPos(scrollbarX, y) end)
end

local function setScrollPosition(position)
    scrollY = math.max(0, math.min(maxScroll, math.floor(position)))
    for _, component in ipairs(created) do
        local pos = positions[component]
        if pos ~= nil then
            pcall(function() component:SetPos(pos.x, pos.y - scrollY) end)
        end
    end
    updateScrollThumb()
end

local function bindScrollWheel(component)
    pcall(function()
        component:Subscribe(ui.Hook.ONSCROLLWHEEL, "ipc_settings_scroll", function(_, delta)
            setScrollPosition(scrollY + delta * SCROLL_STEP)
            return false
        end)
    end)
end

local function track(component)
    if component ~= nil then
        created[#created + 1] = component
        bindScrollWheel(component)
    end
    return component
end

local function setTrackedPosition(component, x, y)
    positions[component] = { x = x, y = y }
    component:SetPos(x, y - scrollY)
end

local function destroyCreated()
    if scrollParent ~= nil then
        pcall(function() scrollParent:Unsubscribe(ui.Hook.ONSCROLLWHEEL, "ipc_settings_scroll") end)
        scrollParent = nil
    end
    if scrollTrack ~= nil then
        pcall(function() scrollTrack:Destroy() end)
        scrollTrack = nil
    end
    if scrollThumb ~= nil then
        pcall(function() scrollThumb:Destroy() end)
        scrollThumb = nil
    end
    for index = #created, 1, -1 do
        pcall(function() created[index]:Destroy() end)
    end
    created = {}
    positions = {}
    scrollY = 0
    maxScroll = 0
    viewportHeight = 0
    thumbHeight = 0
    scrollbarX = 0
end

local function addText(parent, content, x, y, width, height, font, colour)
    local label = track(ui.Text.new(parent))
    setTrackedPosition(label, x, y)
    label:SetSize(width, height)
    label.font = font
    label.colour = colour
    label.isShadowed = true
    label.content = content
    return label
end

local function descriptionLineCount(description, textWidth)
    local charactersPerLine = math.max(24, math.floor(textWidth / 5.5))
    local lineCount = 1
    local lineLength = 0
    for word in description:gmatch("%S+") do
        local wordLength = #word
        if lineLength > 0 and lineLength + 1 + wordLength > charactersPerLine then
            lineCount = lineCount + 1
            lineLength = wordLength
        else
            lineLength = lineLength + (lineLength > 0 and 1 or 0) + wordLength
        end
    end
    return lineCount
end

local function addRowBackground(parent, index, y, width, height)
    local background = track(ui.Rectangle.new(parent))
    setTrackedPosition(background, ROW_X, y)
    background:SetSize(width, height)
    background.colour = ROW_COLOURS[(index - 1) % #ROW_COLOURS + 1]
    background.fill = true
end

local function addSettingLabels(parent, index, y, width, title, description)
    local textWidth = width - CONTROL_WIDTH - CONTROL_RIGHT_INSET - 16
    local descriptionLines = descriptionLineCount(description, textWidth)
    local rowHeight = ROW_BASE_HEIGHT + (descriptionLines - 1) * DESCRIPTION_LINE_HEIGHT
    addRowBackground(parent, index, y, width, rowHeight)

    addText(
        parent, title, ROW_X + TITLE_X, y + TITLE_Y, textWidth, 20,
        config.Font.MUSEO_SANS_13PT_REGULAR.id, TITLE_COLOUR
    )
    addText(
        parent, description, ROW_X + DESCRIPTION_X, y + DESCRIPTION_Y, textWidth,
        descriptionLines * DESCRIPTION_LINE_HEIGHT,
        config.Font.MUSEO_SANS_11PT_REGULAR.id, DESCRIPTION_COLOUR
    )
    return rowHeight
end

local function addCheckbox(parent, index, y, width, label, description, value, hookID, onChange)
    local rowHeight = addSettingLabels(parent, index, y, width, label, description)

    local check = track(ui.Check.new(parent))
    setTrackedPosition(check, ROW_X - 5, y)
    check:SetSize(width, rowHeight)
    check.stylesheetID = id.StyleSheet.CHECKBOX_DEFAULT_RIGHT_ALIGNED
    check.alignment = ui.CheckAlignMode.RIGHT
    check.buttonSize = 20
    check.value = value
    check:Subscribe(ui.Hook.ONBUTTONPRESSED, hookID, function(_, ticked)
        onChange(ticked == true or ticked == 1)
    end)
    return rowHeight
end

local function onSettingsLayerReady(event)
    destroyCreated()

    local parent = event.component
    local parentWidth = try(function() return parent.width end) or 420
    viewportHeight = try(function() return parent.height end) or 300
    local contentParent = parent
    local rowWidth = parentWidth - ROW_WIDTH_INSET - 8
    local typeY = 6
    local typeRowHeight = addSettingLabels(
        contentParent, 1, typeY, rowWidth,
        "Item Examine Type",
        "Choose how much price and trading detail appears in the tooltip."
    )
    local dropdown = track(ui.List.new(contentParent))
    dropdown.stylesheetID = id.StyleSheet.DEFAULT
    setTrackedPosition(dropdown,
        ROW_X + rowWidth - CONTROL_WIDTH - CONTROL_RIGHT_INSET,
        typeY + math.floor((typeRowHeight - 32) / 2)
    )
    dropdown:SetSize(CONTROL_WIDTH, 32)
    dropdown.dropdownMaxVisibleEntries = #IPC.EXAMINE_TYPES
    dropdown.entryHeight = 24

    local entries = {}
    for index, name in ipairs(IPC.EXAMINE_TYPES) do
        entries[name] = index
    end
    dropdown:SetEntries(entries, currentTypeID())
    dropdown:Subscribe(ui.Hook.ONSELECTIONCHANGED, "ipc_settings_examine_type", function(_, entryID, selectionType)
        if selectionType ~= ui.SelectionChangeEvent.SELECTED then
            return
        end
        local name = IPC.EXAMINE_TYPES[entryID]
        if name ~= nil then
            IPC.SetExamineType(name)
        end
    end)

    local y = typeY + typeRowHeight + ROW_GAP
    local settings = {
        {
            "Show item examine text",
            "Keep the game's item description above the price details.",
            IPC.showHeader, "ipc_settings_show_header", IPC.SetShowHeader,
        },
        {
            "Show graphs",
            "Show buy and sell volume bars in Expert tooltips.",
            IPC.showGraphs, "ipc_settings_show_graphs", IPC.SetShowGraphs,
        },
        {
            "Show bank total",
            "Show GE and alchemy totals in the bank title.",
            IPC.showBankTotal, "ipc_settings_show_bank_total", IPC.SetShowBankTotal,
        },
        {
            "Show Price Checker values",
            "Show live GE sell values and the alchemy total in the Price Checker.",
            IPC.showPriceChecker, "ipc_settings_show_price_checker", IPC.SetShowPriceChecker,
        },
    }
    for index, setting in ipairs(settings) do
        local rowHeight = addCheckbox(
            contentParent, index + 1, y, rowWidth,
            setting[1], setting[2], setting[3], setting[4], setting[5]
        )
        y = y + rowHeight + ROW_GAP
    end

    maxScroll = math.max(0, y - viewportHeight)
    scrollParent = parent
    pcall(function()
        scrollParent:Subscribe(ui.Hook.ONSCROLLWHEEL, "ipc_settings_scroll", function(_, delta)
            setScrollPosition(scrollY + delta * SCROLL_STEP)
            return false
        end)
    end)

    if maxScroll > 0 then
        local trackWidth = 5
        scrollbarX = parentWidth - trackWidth - 2
        scrollTrack = ui.Rectangle.new(parent)
        scrollTrack:SetPos(scrollbarX, 0)
        scrollTrack:SetSize(trackWidth, viewportHeight)
        scrollTrack.colour = SCROLL_TRACK_COLOUR
        scrollTrack.fill = true
        scrollTrack:Subscribe(ui.Hook.ONCLICK, "ipc_settings_scroll_track", function(_, xPosition, yPosition)
            setScrollPosition(maxScroll * math.max(0, math.min(viewportHeight, yPosition)) / viewportHeight)
            return false
        end)
        scrollTrack:Subscribe(ui.Hook.ONSCROLLWHEEL, "ipc_settings_scroll", function(_, delta)
            setScrollPosition(scrollY + delta * SCROLL_STEP)
            return false
        end)

        thumbHeight = math.max(24, math.floor(viewportHeight * viewportHeight / y))
        scrollThumb = ui.Rectangle.new(parent)
        scrollThumb:SetPos(scrollbarX, 0)
        scrollThumb:SetSize(trackWidth, thumbHeight)
        scrollThumb.colour = SCROLL_THUMB_COLOUR
        scrollThumb.fill = true
        scrollThumb:Subscribe(ui.Hook.ONSCROLLWHEEL, "ipc_settings_scroll", function(_, delta)
            setScrollPosition(scrollY + delta * SCROLL_STEP)
            return false
        end)
        updateScrollThumb()
    end
end

Event.SettingsLayerReady.Subscribe("ipc_settings_ui", onSettingsLayerReady)

function IPC_SettingsUiShutdown()
    Event.SettingsLayerReady.Unsubscribe("ipc_settings_ui")
    destroyCreated()
end
