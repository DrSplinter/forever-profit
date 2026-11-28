local addonName, namespace = ...
assert(addonName == "ForeverProfit" and type(namespace) == "table",
    "ForeverProfit expected an addon name and namespace from the TOC loader")
assert(namespace.Resources and namespace.Plans, "ForeverProfit core modules did not load")

SLASH_FOREVERPROFIT1 = "/foreverprofit"
SlashCmdList.FOREVERPROFIT = function()
    local version, build, _, interface = GetBuildInfo()
    print(string.format(
        "%s loaded | version=%s | build=%s | interface=%s | lua=%s | require=%s | core=loaded",
        addonName, tostring(version), tostring(build), tostring(interface),
        tostring(_VERSION), type(require)))
end
