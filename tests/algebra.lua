local loadAddon = dofile("tests/load_addon.lua")
local addon = loadAddon({ SlashCmdList = {} })
local R, P = addon.Resources, addon.Plans
local money, ore, bar = R.money, R.item(1), R.item(2)
local thenPlan, repeatPlan = P["then"], P["repeat"]

local function equal(actual, expected)
    assert(type(actual) == type(expected), "Different types")
    if type(expected) ~= "table" then
        assert(actual == expected, tostring(actual) .. " ~= " .. tostring(expected))
        return
    end
    for key, value in pairs(expected) do
        equal(actual[key], value)
    end
    for key in pairs(actual) do
        assert(expected[key] ~= nil, "Unexpected key: " .. tostring(key))
    end
end

local function action(id, input, output, limit, duration, sharedCapacity)
    return P.action({
        id = id, input = input, output = output, limit = limit,
        duration = duration, sharedCapacity = sharedCapacity,
    })
end

local function failure(reason, index, result, actualReason, actualIndex)
    equal(result, nil)
    equal(actualReason, reason)
    equal(actualIndex, index)
end

for seed = 0, 63 do
    local a = R.vector({ [money] = seed % 13, [ore] = seed % 3 })
    local b = R.vector({ [money] = (seed * 5) % 11, [bar] = seed % 5 })
    local c = R.vector({ [ore] = (seed * 7) % 19 })
    local sum = assert(R.add(a, b))
    equal(R.add(a, {}), a)
    equal(R.add(b, a), sum)
    equal(R.add(assert(R.add(a, b)), c), R.add(a, assert(R.add(b, c))))
    assert(R.leq(a, a) and R.leq(a, sum) and R.leq(b, sum))
    assert(R.leq(a, assert(R.add(sum, c))))
    equal(R.subtract(sum, b), a)
    equal(R.subtract(a, a), {})

    local x = repeatPlan({ "buy" }, seed % 3)
    local y = repeatPlan({ "craft" }, seed % 5)
    local z = repeatPlan({ "sell" }, seed % 7)
    equal(thenPlan(P.identity(), x), x)
    equal(thenPlan(x, P.identity()), x)
    equal(thenPlan(thenPlan(x, y), z), thenPlan(x, thenPlan(y, z)))
    equal(repeatPlan(x, 0), P.identity())
    equal(repeatPlan(x, seed % 5 + seed % 7),
        thenPlan(repeatPlan(x, seed % 5), repeatPlan(x, seed % 7)))
    equal(#x, seed % 3)
    equal(#y, seed % 5)
    equal(#z, seed % 7)
end

local max = 9007199254740991
equal(R.vector({ [money] = 0, [R.item(max)] = 1 }), { [R.item(max)] = 1 })
equal(R.add({ [money] = max - 1 }, { [money] = 1 }), { [money] = max })
failure("quantity_overflow", nil, R.add({ [money] = max }, { [money] = 1 }))
failure("insufficient_inventory", nil, R.subtract({}, { [money] = 1 }))
for _, invalid in ipairs({ -1, 0.5, max + 1, math.huge, 0/0, "1" }) do
    assert(not pcall(R.vector, { [money] = invalid }))
    assert(not pcall(action, "a", {}, {}, invalid, 0))
    assert(not pcall(P["repeat"], { "a" }, invalid))
end
assert(not pcall(R.vector, { ["item:01"] = 1 }))
assert(not pcall(R.item, 0))
assert(not pcall(action, "", {}, {}, 1, 0))
assert(not pcall(action, "a", {}, {}, 1, -1))
assert(not pcall(action, "a", {}, {}, 1, math.huge))
assert(not pcall(action, "a", {}, {}, 1, 0, false))
assert(not pcall(P["then"], { [2] = "buy" }, {}))
equal(repeatPlan({}, max), P.identity())

local cost = { [money] = 100 }
local goods = { [ore] = 1 }
local catalog = {
    buy = action("buy", cost, goods, 7, 0.5, "vendor"),
    alternate = action("alternate", cost, goods, 7, 0.5, "vendor"),
    craft = action("craft", { [ore] = 1 }, { [bar] = 1 }, 7, 1),
    sell = action("sell", { [ore] = 1 }, { [money] = 110 }, 7, 0.5),
    sellBar = action("sellBar", { [bar] = 1 }, { [money] = 115 }, 7, 0.5),
}
assert(catalog.buy.input ~= cost and catalog.buy.output ~= goods)
assert(not pcall(P.state, catalog, {}, {}))
assert(not pcall(P.state, catalog, {}, { vendor = -1 }))
assert(not pcall(P.state, { wrong = catalog.buy }, {}, { vendor = 1 }))

local inventory, capacity = { [money] = 200 }, { vendor = 1 }
local start = P.state(catalog, inventory, capacity)
local plan = { "buy", "sell" }
equal(P.evaluate(catalog, start, P.identity(), 0), start)
failure("insufficient_inventory", 1,
    P.evaluate(catalog, P.state(catalog, {}, capacity), plan))
failure("shared_capacity", 2, P.evaluate(catalog, start, { "buy", "alternate" }))
failure("time_limit", 2, P.evaluate(catalog, start, plan, 0.5))
failure("unknown_action", 2, P.evaluate(catalog, start, { "buy", "missing" }))
local ended = assert(P.evaluate(catalog, start, plan, 1))
equal(ended, {
    inventory = { [money] = 210 },
    actionRemaining = { buy = 6, alternate = 7, craft = 7, sell = 6, sellBar = 7 },
    sharedRemaining = { vendor = 0 },
    elapsed = 1,
})
equal(start, P.state(catalog, { [money] = 200 }, { vendor = 1 }))
equal(inventory, { [money] = 200 })
equal(capacity, { vendor = 1 })
equal(plan, { "buy", "sell" })
equal(cost, { [money] = 100 })
equal(goods, { [ore] = 1 })
equal(catalog.buy, action("buy", cost, goods, 7, 0.5, "vendor"))

local outputOnly = { grant = action("grant", {}, { [money] = 1 }, 1, 0) }
failure("action_limit", 2, P.evaluate(outputOnly,
    P.state(outputOnly, {}, {}), { "grant", "grant" }))
failure("quantity_overflow", 1, P.evaluate(outputOnly,
    P.state(outputOnly, { [money] = max }, {}), { "grant" }))
local exchange = { keep = action("keep", { [money] = 1 }, { [money] = 1 }, 1, 0) }
equal(assert(P.evaluate(exchange, P.state(exchange, { [money] = max }, {}),
    { "keep" })).inventory, { [money] = max })
local slow = { wait = action("wait", {}, {}, 2, 1e308) }
failure("duration_overflow", 2,
    P.evaluate(slow, P.state(slow, {}, {}), { "wait", "wait" }))
local fractional = {
    first = action("first", {}, {}, 1, 0.1),
    second = action("second", {}, {}, 1, 0.2),
}
local fractionalStart = P.state(fractional, {}, {})
failure("time_limit", 2,
    P.evaluate(fractional, fractionalStart, { "first", "second" }, 0.3))
equal(assert(P.evaluate(fractional, fractionalStart, { "first", "second" },
    0.1 + 0.2)).elapsed, 0.1 + 0.2)

for seed = 0, 63 do
    local lots = seed % 7 + 1
    local copper = 100 + seed
    local extraOre = seed % 3
    local craftLot = { "buy", "craft", "sellBar" }
    local state = P.state(catalog, { [money] = copper, [ore] = extraOre }, { vendor = lots })
    local first = assert(P.evaluate(catalog, state, craftLot, lots * 2))
    local composed = assert(P.evaluate(catalog, first, repeatPlan(craftLot, lots - 1), lots * 2))
    local fullPlan = repeatPlan(craftLot, lots)
    local final = assert(P.evaluate(catalog, state, fullPlan, lots * 2))
    equal(final, composed)
    equal(final.inventory, R.vector({ [money] = copper + 15 * lots, [ore] = extraOre }))
    equal(final.sharedRemaining, { vendor = 0 })
    equal(final.actionRemaining, {
        buy = 7 - lots, alternate = 7, craft = 7 - lots, sell = 7, sellBar = 7 - lots,
    })
    equal(final.elapsed, lots * 2)
    failure("time_limit", #fullPlan, P.evaluate(catalog, state, fullPlan, lots * 2 - 0.25))
end

print("ForeverProfit algebra tests passed (" .. _VERSION .. ")")
