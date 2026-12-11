require("modules/settings")
require("modules/prices")
require("modules/history")
require("modules/tooltip")
require("modules/settings_ui")
require("modules/bank_total")
require("modules/price_checker_total")

print("[IPC] plugin loaded")

function PluginShutdown()
    IPC_TooltipShutdown()
    IPC_SettingsUiShutdown()
    IPC_BankTotalShutdown()
    IPC_PriceCheckerTotalShutdown()
    IPC.SaveSettings()
end
