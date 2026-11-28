local _, namespace = ...
local Resources = assert(namespace.Resources, "Load Resources before Plans")
local Plans = {}
namespace.Plans = Plans

local function isId(value)
    return type(value) == "string" and value ~= ""
end

function Plans.action(definition)
    assert(type(definition) == "table", "Expected an action definition")
    assert(isId(definition.id), "Invalid action ID")
    assert(Resources.isQuantity(definition.limit), "Invalid action limit")
    assert(Resources.isQuantity(definition.duration), "Invalid action duration in milliseconds")
    assert(definition.sharedCapacity == nil or isId(definition.sharedCapacity),
        "Invalid shared capacity ID")
    return {
        id = definition.id,
        input = Resources.vector(definition.input),
        output = Resources.vector(definition.output),
        limit = definition.limit,
        duration = definition.duration,
        sharedCapacity = definition.sharedCapacity,
    }
end

function Plans.state(catalog, inventory, sharedRemaining)
    local actions = {}
    local shared = {}
    for id, count in pairs(sharedRemaining) do
        assert(isId(id) and Resources.isQuantity(count), "Invalid shared capacity")
        shared[id] = count
    end
    for id, action in pairs(catalog) do
        assert(id == action.id, "Catalog key must match the action ID")
        assert(action.sharedCapacity == nil or shared[action.sharedCapacity] ~= nil,
            "Missing shared capacity")
        actions[id] = action.limit
    end
    return {
        inventory = Resources.vector(inventory),
        actionRemaining = actions,
        sharedRemaining = shared,
        elapsed = 0,
    }
end

function Plans.identity()
    return {}
end

local function planLength(plan)
    assert(type(plan) == "table", "Expected a plan")
    local length = #plan
    local count = 0
    for index, id in pairs(plan) do
        assert(Resources.isQuantity(index) and index >= 1 and index <= length
            and isId(id), "Expected a dense sequence of action IDs")
        count = count + 1
    end
    assert(count == length, "Expected a dense sequence of action IDs")
    return length
end

Plans["then"] = function(first, second)
    local firstLength = planLength(first)
    local secondLength = planLength(second)
    local result = {}
    for index = 1, firstLength do
        result[index] = first[index]
    end
    for index = 1, secondLength do
        result[firstLength + index] = second[index]
    end
    return result
end

Plans["repeat"] = function(plan, times)
    local length = planLength(plan)
    assert(Resources.isQuantity(times), "Invalid repetition count")
    local result = {}
    if length > 0 then
        assert(Resources.isQuantity(length * times), "Plan length overflow")
        for repetition = 1, times do
            for index = 1, length do
                result[#result + 1] = plan[index]
            end
        end
    end
    return result
end

local function copy(values)
    local result = {}
    for key, value in pairs(values) do
        result[key] = value
    end
    return result
end

function Plans.evaluate(catalog, state, plan, timeBudget)
    assert(timeBudget == nil or Resources.isQuantity(timeBudget),
        "Invalid time budget in milliseconds")
    local elapsed = state.elapsed
    assert(Resources.isQuantity(elapsed), "Invalid elapsed time in milliseconds")
    if timeBudget and elapsed > timeBudget then
        return nil, "time_limit"
    end
    local length = planLength(plan)
    local inventory = state.inventory
    local actions = copy(state.actionRemaining)
    local shared = copy(state.sharedRemaining)

    for index = 1, length do
        local id = plan[index]
        local action = catalog[id]
        if not action or actions[id] == nil then
            return nil, "unknown_action", index
        end
        if actions[id] == 0 then
            return nil, "action_limit", index
        end
        local capacity = action.sharedCapacity
        if capacity and shared[capacity] == 0 then
            return nil, "shared_capacity", index
        end

        local nextInventory, reason = Resources.subtract(inventory, action.input)
        if not nextInventory then
            return nil, reason, index
        end
        if timeBudget and action.duration > timeBudget - elapsed then
            return nil, "time_limit", index
        end
        if action.duration > Resources.maxInteger - elapsed then
            return nil, "duration_overflow", index
        end
        elapsed = elapsed + action.duration
        inventory, reason = Resources.add(nextInventory, action.output)
        if not inventory then
            return nil, reason, index
        end
        actions[id] = actions[id] - 1
        if capacity then
            shared[capacity] = shared[capacity] - 1
        end
    end

    return {
        inventory = inventory,
        actionRemaining = actions,
        sharedRemaining = shared,
        elapsed = elapsed,
    }
end
