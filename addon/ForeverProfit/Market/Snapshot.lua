local _, namespace = ...
local Resources, Plans = namespace.Resources, namespace.Plans
local Snapshot = {}
namespace.Snapshot = Snapshot

local quantity = Resources.isQuantity
local function positive(value)
    return quantity(value) and value > 0
end

local function item(id)
    return positive(id) and Resources.item(id) or nil
end

local function ingredients(rows)
    if type(rows) ~= "table" then return nil end
    local vector = {}
    for index, row in pairs(rows) do
        if not positive(index) or index > #rows or type(row) ~= "table" then return nil end
        local key = item(row.item)
        if not key or not positive(row.count) then return nil end
        local previous = vector[key] or 0
        if row.count > Resources.maxInteger - previous then return nil end
        vector[key] = previous + row.count
    end
    for index = 1, #rows do
        if rows[index] == nil then return nil end
    end
    return vector
end

local function addAction(result, id, input, output, limit, duration)
    result.catalog[id] = Plans.action({
        id = id, input = input, output = output, limit = limit, duration = duration,
    })
end

local function inventory(result, value)
    if not quantity(value.money) then return false end
    local vector = ingredients(value.stacks)
    if not vector then return false end
    vector[Resources.money] = value.money
    result.inventory = Resources.vector(vector)
    return true
end

local function buy(result, value, id, cap)
    local key = item(value.item)
    if not key or not positive(value.lot) or not quantity(value.price)
        or (value.stockLots ~= "unlimited" and not quantity(value.stockLots)) then
        return false
    end
    addAction(result, "buy:" .. id, { [Resources.money] = value.price },
        { [key] = value.lot }, value.stockLots == "unlimited" and cap or value.stockLots, 0)
    return true
end

local function sell(result, value, _, cap)
    local key = item(value.item)
    if not key or not quantity(value.price) then return false end
    result.prices[key] = value.price
    if value.price > 0 then
        addAction(result, "sell:" .. key, { [key] = 1 },
            { [Resources.money] = value.price }, cap, 0)
    end
    return true
end

local function recipe(result, value, id, cap)
    local key = item(value.item)
    local input = ingredients(value.reagents)
    if not key or not input or not positive(value.count) or not quantity(value.durationMs)
        or not quantity(value.limit) then
        return false
    end
    addAction(result, "craft:" .. id, input, { [key] = value.count }, math.min(cap, value.limit), value.durationMs)
    return true
end

local converters = { inventory = inventory, buys = buy, sells = sell, recipes = recipe }

-- Each channel is keyed by stable observation ID. Values are immutable inputs.
function Snapshot.build(observations, now, maxAge, cap)
    assert(quantity(now) and quantity(maxAge) and positive(cap), "Invalid snapshot bounds")
    local result = {
        at = now, catalog = {}, sharedRemaining = {}, prices = {}, observations = {},
    }
    for channel, convert in pairs(converters) do
        local records = {}
        result.observations[channel] = records
        for id, observation in pairs(observations[channel] or {}) do
            local status = "unknown"
            local validTime = quantity(observation.at) and observation.at <= now
            if validTime and (observation.closed or now - observation.at > maxAge) then
                status = "stale"
            elseif validTime and not observation.reason and type(observation.value) == "table"
                and convert(result, observation.value, id, cap) then
                status = "known"
            end
            records[id] = {
                status = status, source = observation.source, at = observation.at,
                value = observation.value, reason = observation.reason,
            }
        end
    end
    return result
end
