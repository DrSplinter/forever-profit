local loadAddon = dofile("tests/load_addon.lua")
local namespace = loadAddon({ SlashCmdList = {} })
local Plans, Planner, Resources = namespace.Plans, namespace.Planner, namespace.Resources
local a, b, c = Resources.item(1), Resources.item(2), Resources.item(3)
local money = Resources.money

local function action(id, input, output, limit, duration, shared)
    return Plans.action({
        id = id, input = input, output = output, limit = limit or 1,
        duration = duration or 0, sharedCapacity = shared,
    })
end

local function economy(inventory, actions, shared)
    local catalog = {}
    for _, entry in ipairs(actions) do catalog[entry.id] = entry end
    return { inventory = inventory, catalog = catalog, sharedRemaining = shared or {} }
end

local function solve(model, prices, constraints, limits, work)
    local continuation, result = Planner.start(model, prices, constraints,
        limits or { maxAttempts = 100000, maxDepth = 20 })
    while continuation do
        continuation, result = Planner.advance(continuation, work or 7)
    end
    return result
end

local function check(model, prices, expected, constraints)
    constraints = constraints or {}
    local reference = Planner.reference(model, prices, constraints)
    local actual = solve(model, prices, constraints)
    for _, result in ipairs({ reference, actual }) do
        assert(result.status == "optimal", result.diagnostics.reason)
        assert(result.profit == reference.profit and (expected == nil or result.profit == expected))
        assert(#result.plan == #reference.plan)
        local initial = Plans.state(model.catalog, model.inventory, model.sharedRemaining)
        local final = assert(Plans.evaluate(model.catalog, initial, result.plan, constraints.timeBudget))
        assert(Resources.leq(final.inventory, result.final.inventory))
        assert(Resources.leq(result.final.inventory, final.inventory))
        assert(final.elapsed == result.final.elapsed)
        assert(result.cashChange == (final.inventory.money or 0) - (initial.inventory.money or 0))
    end
    return actual
end

local buy = action("buy", { [money] = 100 }, { [a] = 1 })
local sell = action("sell", { [a] = 1 }, { [money] = 110 })
check(economy({}, { buy, sell }), { [a] = 110 }, 0)
local cycle = check(economy({ money = 100 }, { buy, sell }), {}, 10)
assert(cycle.cashChange == 10 and #cycle.plan == 2 and cycle.plan[1] == "buy")
assert(not cycle.diagnostics.pricesComplete and cycle.diagnostics.missingPrices[1] == a)
local blocked = check(economy({ [a] = 1 }, { sell }), {}, 0)
assert(#blocked.plan == 0 and not blocked.diagnostics.pricesComplete)
local unchanged = check(economy({ [b] = 17 }, { action("gift", {}, { money = 3 }) }), {}, 3)
assert(unchanged.cashChange == 3 and not unchanged.diagnostics.pricesComplete)
local zero = check(economy({ [a] = 1 }, { sell }), { [a] = 0 }, 110)
assert(zero.diagnostics.pricesComplete)

local cheap = action("cheap", { [a] = 1 }, { [b] = 1 }, 2, 2, "station")
local rich = action("rich", { [a] = 1 }, { [c] = 1 }, 2, 3, "station")
local competing = economy({ [a] = 2 }, { cheap, rich }, { station = 1 })
check(competing, { [a] = 8, [b] = 9, [c] = 20 }, 12)
check(competing, { [a] = 8, [b] = 9, [c] = 20 }, 1, { timeBudget = 2 })
check(competing, { [a] = 21, [b] = 9, [c] = 20 }, 0)

-- An unpriced intermediate must reach a priced terminal change, even when
-- the starting state already contains an unchanged amount of that item.
local intermediate = economy({ [a] = 2 }, {
    action("craft", {}, { [a] = 1 }, 1, 2),
    action("finish", { [a] = 3 }, { [a] = 2, [b] = 1 }, 1, 2),
})
local crafted = check(intermediate, { [b] = 9 }, 9)
assert(crafted.plan[1] == "craft" and crafted.plan[2] == "finish")
check(intermediate, { [b] = 9 }, 0, { timeBudget = 3 })

local model = economy({ money = 100 }, { buy, sell })
local depthLimited = solve(model, {}, {}, { maxAttempts = 100, maxDepth = 1 })
assert(depthLimited.status == "feasible" and depthLimited.diagnostics.reason == "depth_limit")
assert(depthLimited.profit == 0 and #depthLimited.plan == 0)
local attemptLimited = solve(model, {}, {}, { maxAttempts = 3, maxDepth = 20 })
assert(attemptLimited.status == "feasible" and attemptLimited.diagnostics.reason == "attempt_limit")
assert(attemptLimited.profit == 10 and #attemptLimited.plan == 2)
assert(solve(economy({}, {}), {}, {}, { maxAttempts = 0, maxDepth = 0 }).status == "optimal")
assert(solve(economy({}, { sell }), {}, {}, { maxAttempts = 1, maxDepth = 0 }).status == "optimal")
local missing = economy(nil, {})
assert(solve(missing, {}, {}).status == "invalid")
assert(Planner.reference(missing, {}, {}).status == "invalid")

local initialSearch = assert(Planner.start(model, {}, {}, { maxAttempts = 30, maxDepth = 20 }))
local function resume(search, size)
    local result
    while search do search, result = Planner.advance(search, size) end
    return result
end
local one, full = resume(initialSearch, 1), resume(initialSearch, 30)
assert(one.profit == full.profit and one.diagnostics.attempts == full.diagnostics.attempts)
assert(initialSearch.attempts == 0 and initialSearch.stack.nextAction == 1)

local max = Resources.maxInteger
check(economy({ [a] = 2 }, { action("replace", { [a] = 1 }, { [b] = 1, money = 1 }) }),
    { [a] = max, [b] = max }, 1)
local overflow = economy({}, { action("overflow", {}, { [a] = 2 }) })
assert(solve(overflow, { [a] = max }, {}).diagnostics.reason == "valuation_overflow")
assert(Planner.reference(overflow, { [a] = max }, {}).status == "feasible")

-- Deterministic small economies with conversion cycles, stock contention,
-- unavailable inputs, known-zero prices and missing prices.
local seed = 4
local function pick(size)
    seed = (seed * 25173 + 13849) % 65536
    return math.floor(seed / 256) % size
end
local keys = { money, a, b, c }
for _ = 1, 120 do
    local inventory, prices, actions = {}, {}, {}
    for index, key in ipairs(keys) do
        inventory[key] = pick(4)
        if index > 1 and pick(3) > 0 then prices[key] = pick(8) end
    end
    for index = 1, 4 do
        local input, output = keys[1 + pick(4)], keys[1 + pick(4)]
        actions[index] = action(tostring(index), { [input] = pick(3) }, { [output] = pick(4) },
            1 + pick(2), pick(3), pick(2) == 0 and "stock" or nil)
    end
    check(economy(inventory, actions, { stock = pick(4) }), prices, nil, { timeBudget = pick(7) })
end

-- Several orders lead to the same counts. Deduplication can certify
-- this economy within a budget too small for sequence enumeration.
local independent = economy({}, {
    action("a", {}, { money = 1 }), action("b", {}, { money = 1 }),
    action("c", {}, { money = 1 }), action("d", {}, { money = 1 }),
})
local deduplicated = solve(independent, {}, {}, { maxAttempts = 64, maxDepth = 4 })
assert(deduplicated.status == "optimal" and deduplicated.profit == 4)

-- Exercise the slash command and scheduler using the same TOC as the client.
local lines, frames = {}, {}
local ui, globals = loadAddon({
    SlashCmdList = {},
    print = function(line) lines[#lines + 1] = line end,
    CreateFrame = function()
        local frame = {
            RegisterEvent = function() end,
            SetScript = function(self, event, handler) self[event] = handler end,
        }
        frames[#frames + 1] = frame
        return frame
    end,
})
local merchant = economy({ money = 100 }, {
    action("buy:merchant:1", { money = 100 }, { [a] = 1 }),
    action("sell:" .. a, { [a] = 1 }, { money = 110 }),
})
merchant.prices, merchant.recipeLimits = {}, {}
ui.captureSnapshot = function() return merchant end
globals.SlashCmdList.FOREVERPROFIT("plan")
assert(#lines == 1 and lines[1]:find("Searching", 1, true))
local timer = frames[2]
assert(timer.OnUpdate)
timer:OnUpdate()
assert(timer.OnUpdate == nil)
assert(lines[2]:find("Optimal among valued plans", 1, true))
assert(lines[2]:find("profit +10 copper | cash +10 copper", 1, true))
assert(lines[3]:find("Unknown item prices 1", 1, true))
assert(lines[4] == "1. Buy 1 x " .. a and lines[5] == "2. Sell 1 x " .. a)

print("ForeverProfit planner tests passed (" .. _VERSION .. ")")
