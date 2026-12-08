IPC = IPC or {}

local LABEL_X = 8
local LABEL_WIDTH = 150
local DROPDOWN_X = LABEL_X + LABEL_WIDTH + 16
local DROPDOWN_WIDTH = 150
local ROW_Y = 8
local ROW_HEIGHT = 32

local function currentTypeID()
    for index, name in ipairs(IPC.EXAMINE_TYPES) do
        if name == IPC.examineType then
            return index
        end
    end
    return 1
end

-- The settings layer gets rebuilt from scratch each time it's opened
-- (plugin reload, or reopening the panel), but nothing ever destroyed
-- our previous controls - so they piled up, and whichever stale
-- dropdown/checkbox happened to render on top could visually disagree
-- with the setting actually in effect.
local created = {}

local function destroyCreated()
    for _, component in ipairs(created) do
        pcall(function() component:Destroy() end)
    end
    created = {}
end

local function onSettingsLayerReady(event)
    destroyCreated()

    local parent = event.component

    local labelOk, labelErr = pcall(function()
        local label = ui.Text.new(parent)
        label:SetPos(LABEL_X, ROW_Y + (ROW_HEIGHT - 22) / 2)
        label:SetSize(LABEL_WIDTH, 22)
        -- ui.Check has no settable font (throws), so this is the
        -- closest match we can tune to the checkbox labels below it.
        label.font = id.Font.MUSEO_SANS_11PT_REGULAR
        label.content = "Item Examine Type:"
        created[#created + 1] = label
    end)
    if not labelOk then
        print(string.format("[IPC settings] label failed: %s", tostring(labelErr)))
    end

    local dropdownOk, dropdownErr = pcall(function()
        local dropdown = ui.List.new(parent)
        created[#created + 1] = dropdown
        dropdown.stylesheetID = id.StyleSheet.DEFAULT
        dropdown:SetPos(DROPDOWN_X, ROW_Y)
        dropdown:SetSize(DROPDOWN_WIDTH, ROW_HEIGHT)
        dropdown.dropdownMaxVisibleEntries = #IPC.EXAMINE_TYPES
        dropdown.entryHeight = 24

        -- IDs must be integers, not the type names themselves - a
        -- string-keyed/valued entries table renders with no options.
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
    end)
    if not dropdownOk then
        print(string.format("[IPC settings] dropdown failed: %s", tostring(dropdownErr)))
    end

    local checkOk, checkErr = pcall(function()
        local check = ui.Check.new(parent)
        created[#created + 1] = check
        check.stylesheetID = id.StyleSheet.DEFAULT
        check:SetPos(LABEL_X, ROW_Y + ROW_HEIGHT + 12)
        check:SetSize(195, 32)
        check.label = "Show item examine text"
        check.value = IPC.showHeader
        check:Subscribe(ui.Hook.ONBUTTONPRESSED, "ipc_settings_show_header", function(_, value)
            IPC.SetShowHeader(value == true or value == 1)
        end)
    end)
    if not checkOk then
        print(string.format("[IPC settings] header checkbox failed: %s", tostring(checkErr)))
    end

    local graphsCheckOk, graphsCheckErr = pcall(function()
        local check = ui.Check.new(parent)
        created[#created + 1] = check
        check.stylesheetID = id.StyleSheet.DEFAULT
        check:SetPos(LABEL_X, ROW_Y + ROW_HEIGHT + 12 + 32)
        check:SetSize(195, 32)
        check.label = "Show graphs"
        check.value = IPC.showGraphs
        check:Subscribe(ui.Hook.ONBUTTONPRESSED, "ipc_settings_show_graphs", function(_, value)
            IPC.SetShowGraphs(value == true or value == 1)
        end)
    end)
    if not graphsCheckOk then
        print(string.format("[IPC settings] graphs checkbox failed: %s", tostring(graphsCheckErr)))
    end

    local bankTotalCheckOk, bankTotalCheckErr = pcall(function()
        local check = ui.Check.new(parent)
        created[#created + 1] = check
        check.stylesheetID = id.StyleSheet.DEFAULT
        check:SetPos(LABEL_X, ROW_Y + ROW_HEIGHT + 12 + 32 + 32)
        check:SetSize(195, 32)
        check.label = "Show bank total"
        check.value = IPC.showBankTotal
        check:Subscribe(ui.Hook.ONBUTTONPRESSED, "ipc_settings_show_bank_total", function(_, value)
            IPC.SetShowBankTotal(value == true or value == 1)
        end)
    end)
    if not bankTotalCheckOk then
        print(string.format("[IPC settings] bank total checkbox failed: %s", tostring(bankTotalCheckErr)))
    end
end

Event.SettingsLayerReady.Subscribe("ipc_settings_ui", onSettingsLayerReady)

function IPC_SettingsUiShutdown()
    Event.SettingsLayerReady.Unsubscribe("ipc_settings_ui")
    destroyCreated()
end
