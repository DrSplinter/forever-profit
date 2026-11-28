local directory = "addon/ForeverProfit/"
local toc = assert(io.open(directory .. "ForeverProfit.toc", "r"))
local output
local namespace = {}

local function smoke()
    SlashCmdList = {}
    GetBuildInfo = function()
        return "test-version", "test-build", "test-date", 12345
    end
    print = function(message)
        output = message
    end
    require = nil

    local interface
    for line in toc:lines() do
        interface = line:match("^## Interface: (%d+)$") or interface
        if line:match("^[^#].*%.lua$") then
            assert(loadfile(directory .. line))("ForeverProfit", namespace)
        end
    end
    assert(interface == "16001", "Unexpected TOC interface")
    assert(SLASH_FOREVERPROFIT1 == "/foreverprofit")
    SlashCmdList.FOREVERPROFIT()
    assert(output == "ForeverProfit loaded | version=test-version | build=test-build"
        .. " | interface=12345 | lua=" .. _VERSION .. " | require=nil", output)
end

local report = print
smoke()
toc:close()
report("ForeverProfit standalone smoke test passed (" .. _VERSION .. ")")
