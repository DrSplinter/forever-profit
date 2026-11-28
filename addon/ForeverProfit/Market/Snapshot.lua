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
    result.recipeLimits["craft:" .. id] = {
        reportedCharges = value.reportedCharges,
        reportedCooldown = value.reportedCooldown,
        reportedDaily = value.reportedDaily,
        conservativeSingleCraft = not positive(value.reportedCharges) and value.limit == 1,
        snapshotCapApplied = cap < value.limit,
    }
    return true
end

local converters = { inventory = inventory, buys = buy, sells = sell, recipes = recipe }

local canonicalKey = {
    inventory = function() return "player" end,
    sells = function(value) return item(value.item) end,
}

local function freshness(observation, now, maxAge)
    if not quantity(observation.at) or observation.at > now then return "unknown" end
    if observation.closed or now - observation.at > maxAge then return "stale" end
    return "current"
end

-- Each channel is keyed by stable observation ID. Values are immutable inputs.
function Snapshot.build(observations, now, maxAge, cap)
    assert(quantity(now) and quantity(maxAge) and positive(cap), "Invalid snapshot bounds")
    local result = {
        at = now, executionCap = cap, catalog = {}, sharedRemaining = {},
        prices = {}, observations = {}, recipeLimits = {},
    }
    for channel, convert in pairs(converters) do
        local records = {}
        result.observations[channel] = records
        local rows = observations[channel] or {}
        local identify = canonicalKey[channel]
        local claims = {}
        if identify then
            for _, observation in pairs(rows) do
                if freshness(observation, now, maxAge) == "current" and type(observation.value) == "table" then
                    local key = identify(observation.value)
                    if key then claims[key] = (claims[key] or 0) + 1 end
                end
            end
        end
        for id, observation in pairs(rows) do
            local status = freshness(observation, now, maxAge)
            local reason, value = observation.reason, observation.value
            if status == "current" then
                status = "unknown"
                if type(value) == "table" then
                    local key = identify and identify(value)
                    if key and claims[key] > 1 then
                        reason = "conflicting_observations"
                    elseif identify and key ~= id then
                        reason = "noncanonical_observation_id"
                    elseif not reason and type(id) == "string" and id ~= ""
                        and convert(result, value, id, cap) then
                        status = "known"
                    end
                end
            end
            records[id] = {
                status = status, source = observation.source, at = observation.at,
                value = value, reason = reason,
            }
        end
    end
    return result
end
