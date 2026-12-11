IPC = IPC or {}

-- https://runescape.wiki/w/Grand_Exchange#Trade_tariff
IPC.GE_TAX_RATE = 0.02
IPC.GE_TAX_EXEMPT_BELOW = 50

IPC.EXAMINE_TYPES = { "Basic", "Advanced", "Expert" }
IPC.examineType = PersistentDB:GetString("examineType") or "Basic"
IPC.showHeader = PersistentDB:GetBool("showHeader") ~= false
IPC.showGraphs = PersistentDB:GetBool("showGraphs") == true
IPC.showBankTotal = PersistentDB:GetBool("showBankTotal") ~= false
IPC.showPriceChecker = PersistentDB:GetBool("showPriceChecker") ~= false

function IPC.SetExamineType(value)
    IPC.examineType = value
    PersistentDB:SetString("examineType", value)
end

function IPC.SetShowHeader(value)
    IPC.showHeader = value
    PersistentDB:SetBool("showHeader", value)
end

function IPC.SetShowGraphs(value)
    IPC.showGraphs = value
    PersistentDB:SetBool("showGraphs", value)
end

function IPC.SetShowBankTotal(value)
    IPC.showBankTotal = value
    PersistentDB:SetBool("showBankTotal", value)
end

function IPC.SetShowPriceChecker(value)
    IPC.showPriceChecker = value == true
    PersistentDB:SetBool("showPriceChecker", IPC.showPriceChecker)
    if IPC_PriceCheckerTotalSettingsChanged ~= nil then
        pcall(IPC_PriceCheckerTotalSettingsChanged)
    end
end

function IPC.SaveSettings()
    PersistentDB:SetString("examineType", IPC.examineType)
    PersistentDB:SetBool("showHeader", IPC.showHeader)
    PersistentDB:SetBool("showGraphs", IPC.showGraphs)
    PersistentDB:SetBool("showBankTotal", IPC.showBankTotal)
    PersistentDB:SetBool("showPriceChecker", IPC.showPriceChecker)
end
