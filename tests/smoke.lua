local loadAddon = dofile("tests/load_addon.lua")
local output

local namespace, environment, interface = loadAddon({
    SlashCmdList = {},
    GetBuildInfo = function()
        return "test-version", "test-build", "test-date", 12345
    end,
    print = function(message)
        output = message
    end,
})

assert(interface == "16001", "Unexpected TOC interface")
assert(namespace.Resources and namespace.Plans, "Missing core modules")
assert(environment.SLASH_FOREVERPROFIT1 == "/foreverprofit")
environment.SlashCmdList.FOREVERPROFIT()
assert(output == "ForeverProfit loaded | version=test-version | build=test-build"
    .. " | interface=12345 | lua=" .. _VERSION .. " | require=nil | core=loaded", output)
print("ForeverProfit standalone smoke test passed (" .. _VERSION .. ")")
