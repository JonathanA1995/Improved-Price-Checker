IPC = IPC or {}

local ROW_HEIGHT = 65
local ROW_GAP = 7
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

local function track(component)
    if component ~= nil then
        created[#created + 1] = component
    end
    return component
end

local function destroyCreated()
    for _, component in ipairs(created) do
        pcall(function() component:Destroy() end)
    end
    created = {}
end

local function addText(parent, content, x, y, width, height, font, colour)
    local label = track(ui.Text.new(parent))
    label:SetPos(x, y)
    label:SetSize(width, height)
    label.font = font
    label.colour = colour
    label.isShadowed = true
    label.content = content
    return label
end

local function addRowBackground(parent, index, y, width)
    local background = track(ui.Rectangle.new(parent))
    background:SetPos(ROW_X, y)
    background:SetSize(width, ROW_HEIGHT)
    background.colour = ROW_COLOURS[(index - 1) % #ROW_COLOURS + 1]
    background.fill = true
end

local function addSettingLabels(parent, index, y, width, title, description)
    addRowBackground(parent, index, y, width)

    local textWidth = width - CONTROL_WIDTH - CONTROL_RIGHT_INSET - 16
    addText(
        parent, title, ROW_X + TITLE_X, y + TITLE_Y, textWidth, 20,
        config.Font.MUSEO_SANS_13PT_REGULAR.id, TITLE_COLOUR
    )
    addText(
        parent, description, ROW_X + DESCRIPTION_X, y + DESCRIPTION_Y, textWidth, 36,
        config.Font.MUSEO_SANS_11PT_REGULAR.id, DESCRIPTION_COLOUR
    )
end

local function addCheckbox(parent, index, y, width, label, description, value, hookID, onChange)
    addSettingLabels(parent, index, y, width, label, description)

    local check = track(ui.Check.new(parent))
    check:SetPos(ROW_X - 5, y)
    check:SetSize(width, ROW_HEIGHT)
    check.stylesheetID = id.StyleSheet.CHECKBOX_DEFAULT_RIGHT_ALIGNED
    check.alignment = ui.CheckAlignMode.RIGHT
    check.buttonSize = 20
    check.value = value
    check:Subscribe(ui.Hook.ONBUTTONPRESSED, hookID, function(_, ticked)
        onChange(ticked == true or ticked == 1)
    end)
end

local function onSettingsLayerReady(event)
    destroyCreated()

    local parent = event.component
    local parentWidth = try(function() return parent.width end) or 420
    local rowWidth = parentWidth - ROW_WIDTH_INSET
    local rowStep = ROW_HEIGHT + ROW_GAP

    local typeY = 6
    addSettingLabels(
        parent, 1, typeY, rowWidth,
        "Item Examine Type",
        "Choose how much price and trading detail appears in the tooltip."
    )
    local dropdown = track(ui.List.new(parent))
    dropdown.stylesheetID = id.StyleSheet.DEFAULT
    dropdown:SetPos(ROW_X + rowWidth - CONTROL_WIDTH - CONTROL_RIGHT_INSET, typeY + 16)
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

    addCheckbox(
        parent, 2, typeY + rowStep, rowWidth,
        "Show item examine text",
        "Keep the game's item description above the price details.",
        IPC.showHeader, "ipc_settings_show_header", IPC.SetShowHeader
    )
    addCheckbox(
        parent, 3, typeY + rowStep * 2, rowWidth,
        "Show graphs",
        "Show buy and sell volume bars in Expert tooltips.",
        IPC.showGraphs, "ipc_settings_show_graphs", IPC.SetShowGraphs
    )
    addCheckbox(
        parent, 4, typeY + rowStep * 3, rowWidth,
        "Show bank total",
        "Show GE and alchemy totals in the bank title.",
        IPC.showBankTotal, "ipc_settings_show_bank_total", IPC.SetShowBankTotal
    )
end

Event.SettingsLayerReady.Subscribe("ipc_settings_ui", onSettingsLayerReady)

function IPC_SettingsUiShutdown()
    Event.SettingsLayerReady.Unsubscribe("ipc_settings_ui")
    destroyCreated()
end
