local directory = "addon/ForeverProfit/"

return function(globals)
    local environment = {
        _VERSION = _VERSION,
        assert = assert,
        ipairs = ipairs,
        math = math,
        next = next,
        pairs = pairs,
        select = select,
        string = string,
        table = table,
        tonumber = tonumber,
        tostring = tostring,
        type = type,
    }
    for key, value in pairs(globals or {}) do
        environment[key] = value
    end

    local files = {}
    local interface
    for line in io.lines(directory .. "ForeverProfit.toc") do
        interface = line:match("^## Interface: (%d+)$") or interface
        if line:match("^[^#].*%.lua$") then
            files[#files + 1] = (line:gsub("\\", "/"))
        end
    end

    local namespace = {}
    for _, file in ipairs(files) do
        local chunk = assert(loadfile(directory .. file))
        setfenv(chunk, environment)("ForeverProfit", namespace)
    end
    return namespace, environment, interface
end
