local _, namespace = ...
local Resources = {}
namespace.Resources = Resources

local maxInteger = 9007199254740991
Resources.maxInteger = maxInteger
Resources.money = "money"

function Resources.isQuantity(value)
    return type(value) == "number" and value >= 0
        and value <= maxInteger and value == math.floor(value)
end

function Resources.item(id)
    assert(Resources.isQuantity(id) and id > 0, "Expected a positive integer item ID")
    return "item:" .. string.format("%.0f", id)
end

function Resources.vector(values)
    assert(type(values) == "table", "Expected a resource vector")
    local result = {}
    for key, quantity in pairs(values) do
        if key ~= Resources.money then
            local digits = type(key) == "string" and key:match("^item:([1-9]%d*)$")
            local id = digits and tonumber(digits)
            assert(Resources.isQuantity(id) and Resources.item(id) == key,
                "Invalid resource key")
        end
        assert(Resources.isQuantity(quantity), "Invalid resource quantity")
        if quantity > 0 then
            result[key] = quantity
        end
    end
    return result
end

function Resources.add(left, right)
    local result = Resources.vector(left)
    for key, quantity in pairs(right) do
        local previous = result[key] or 0
        if quantity > maxInteger - previous then
            return nil, "quantity_overflow"
        end
        if quantity > 0 then
            result[key] = previous + quantity
        end
    end
    return result
end

function Resources.leq(left, right)
    for key, quantity in pairs(left) do
        if quantity > (right[key] or 0) then
            return false
        end
    end
    return true
end

function Resources.subtract(left, right)
    if not Resources.leq(right, left) then
        return nil, "insufficient_inventory"
    end
    local result = Resources.vector(left)
    for key, quantity in pairs(right) do
        local remaining = (result[key] or 0) - quantity
        result[key] = remaining > 0 and remaining or nil
    end
    return result
end
