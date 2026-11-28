local _, namespace = ...
local Resources, Plans = namespace.Resources, namespace.Plans
local Planner = {}
namespace.Planner = Planner

local money = Resources.money
local quantity = Resources.isQuantity

local function price(prices, key)
    if key == money then return 1 end
    return prices[key]
end

-- Cancel opposite terms before summing so an intermediate sum cannot
-- overflow when every term and the final result fit in the exact range.
local function profit(initial, final, prices)
    local positive, negative = {}, {}
    local function term(key, delta)
        if delta == 0 then return end
        local unit = price(prices, key)
        if unit == nil then return "unknown_price" end
        local magnitude = math.abs(delta) * unit
        if not quantity(magnitude) then return "valuation_overflow" end
        local terms = delta > 0 and positive or negative
        if magnitude > 0 then terms[#terms + 1] = magnitude end
    end
    local reason
    for key, before in pairs(initial) do
        local failure = term(key, (final[key] or 0) - before)
        if failure == "unknown_price" then return nil, failure end
        reason = failure or reason
    end
    for key, after in pairs(final) do
        if initial[key] == nil then
            local failure = term(key, after)
            if failure == "unknown_price" then return nil, failure end
            reason = failure or reason
        end
    end
    if reason then return nil, reason end

    while #positive > 0 and #negative > 0 do
        local difference = positive[#positive] - negative[#negative]
        positive[#positive], negative[#negative] = nil, nil
        if difference > 0 then positive[#positive + 1] = difference end
        if difference < 0 then negative[#negative + 1] = -difference end
    end
    local terms = #positive > 0 and positive or negative
    local total = 0
    for _, value in ipairs(terms) do
        if value > Resources.maxInteger - total then return nil, "valuation_overflow" end
        total = total + value
    end
    return terms == positive and total or -total
end

local function initialize(economy, prices, constraints)
    assert(constraints.timeBudget == nil or quantity(constraints.timeBudget), "Invalid time budget")
    Resources.vector(prices) -- Validate without dropping explicit zero prices.
    assert(prices[money] == nil or prices[money] == 1, "Copper must have face value")
    if economy.inventory == nil then return nil end

    local initial = Plans.state(economy.catalog, economy.inventory, economy.sharedRemaining)
    local ids, steps, missing = {}, {}, {}
    local function check(vector)
        for key in pairs(vector) do
            if price(prices, key) == nil then missing[key] = true end
        end
    end
    check(initial.inventory)
    for id, action in pairs(economy.catalog) do
        if action.limit > 0 then
            ids[#ids + 1] = id
            steps[id] = { id }
            check(action.input)
            check(action.output)
        end
    end
    table.sort(ids)
    local missingPrices = {}
    for key in pairs(missing) do missingPrices[#missingPrices + 1] = key end
    table.sort(missingPrices)
    return {
        catalog = economy.catalog, initial = initial, prices = prices,
        timeBudget = constraints.timeBudget, ids = ids, steps = steps,
        missingPrices = missingPrices,
    }
end

local function extend(problem, state, id)
    return Plans.evaluate(problem.catalog, state, problem.steps[id], problem.timeBudget)
end

local function orderedPlan(best)
    local plan = {}
    for index = best.depth, 1, -1 do
        plan[index] = best.id
        best = best.parent
    end
    return plan
end

local function finish(problem, best, reason, attempts)
    return {
        status = reason and "feasible" or "optimal",
        plan = orderedPlan(best),
        final = best.state,
        profit = best.profit,
        cashChange = best.cashChange,
        diagnostics = {
            reason = reason,
            attempts = attempts,
            missingPrices = problem.missingPrices,
            pricesComplete = #problem.missingPrices == 0,
        },
    }
end

local function root(problem)
    return { state = problem.initial, depth = 0, profit = 0, cashChange = 0 }
end

local function child(problem, parent, id, state)
    local value, reason = profit(problem.initial.inventory, state.inventory, problem.prices)
    return {
        state = state, parent = parent, id = id, depth = parent.depth + 1, profit = value,
        cashChange = (state.inventory[money] or 0) - (problem.initial.inventory[money] or 0),
    }, reason
end

local function better(candidate, best)
    return candidate.profit ~= nil and candidate.profit > 0
        and (candidate.profit > best.profit
            or (candidate.profit == best.profit and (candidate.cashChange > best.cashChange
                or (candidate.cashChange == best.cashChange and candidate.depth < best.depth))))
end

-- Unknown-valued prefixes may enable a profitable continuation.
local function branchClass(candidate)
    if candidate.profit == nil then return 2 end
    return candidate.profit > 0 and 3 or 1
end

local function promisingFirst(a, b)
    local left, right = branchClass(a), branchClass(b)
    if left ~= right then return left > right end
    if a.profit ~= b.profit then return a.profit > b.profit end
    if a.cashChange ~= b.cashChange then return a.cashChange > b.cashChange end
    return a.id < b.id
end

local function scheduleChildren(frame)
    local stack = frame.previous
    local children = {}
    local entry = frame.children
    while entry do
        children[#children + 1] = entry.node
        entry = entry.previous
    end
    table.sort(children, promisingFirst)
    for index = #children, 1, -1 do
        stack = { node = children[index], nextAction = 1, previous = stack }
    end
    return stack
end

local function missingInventory()
    return { status = "invalid", diagnostics = { reason = "missing_inventory" } }
end

-- Exhaustive sequence enumeration for small economies.
function Planner.reference(economy, prices, constraints)
    local problem = initialize(economy, prices, constraints)
    if not problem then return missingInventory() end
    local best, overflow = root(problem), false
    local function visit(node)
        for _, id in ipairs(problem.ids) do
            local state = extend(problem, node.state, id)
            if state then
                local candidate, reason = child(problem, node, id, state)
                overflow = overflow or reason == "valuation_overflow"
                if better(candidate, best) then best = candidate end
                visit(candidate)
            end
        end
    end
    visit(best)
    return finish(problem, best, overflow and "valuation_overflow" or nil)
end

-- Remaining action counts determine inventory, elapsed time, shared stock
-- and depth for every feasible prefix of this fixed initial state.
local function stateKey(problem, state)
    local counts = {}
    for index, id in ipairs(problem.ids) do
        counts[index] = string.format("%.0f", state.actionRemaining[id])
    end
    return table.concat(counts, ",")
end

function Planner.start(economy, prices, constraints, limits)
    assert(quantity(limits.maxAttempts) and quantity(limits.maxDepth), "Invalid search limits")
    local problem = initialize(economy, prices, constraints)
    if not problem then return nil, missingInventory() end
    local best = root(problem)
    return {
        problem = problem, best = best, limits = limits, attempts = 0,
        stack = { node = best, nextAction = 1 },
    }
end

-- Process at most work action attempts. Stack frames and completed memo
-- batches can be shared by continuations without mutating an earlier input.
function Planner.advance(search, work)
    assert(quantity(work) and work > 0, "Invalid slice size")
    local problem, limits = search.problem, search.limits
    local stack, best = search.stack, search.best
    local attempts, reason = search.attempts, search.reason
    local batch = {}
    local function seen(key)
        if batch[key] then return true end
        local memo = search.memo
        while memo do
            if memo.keys[key] then return true end
            memo = memo.previous
        end
    end

    while stack do
        local id = problem.ids[stack.nextAction]
        if not id then
            stack = scheduleChildren(stack)
        elseif attempts == limits.maxAttempts then
            return nil, finish(problem, best, "attempt_limit", attempts)
        elseif work == 0 then
            return {
                problem = problem, limits = limits, stack = stack, best = best,
                attempts = attempts, reason = reason,
                memo = next(batch) and { keys = batch, previous = search.memo } or search.memo,
            }
        else
            local node = stack.node
            stack = {
                node = node, nextAction = stack.nextAction + 1,
                previous = stack.previous, children = stack.children,
            }
            attempts, work = attempts + 1, work - 1
            local state = extend(problem, node.state, id)
            if state then
                if node.depth == limits.maxDepth then
                    reason = reason or "depth_limit"
                else
                    local key = stateKey(problem, state)
                    if not seen(key) then
                        batch[key] = true
                        local candidate, failure = child(problem, node, id, state)
                        if failure == "valuation_overflow" then reason = reason or failure end
                        if better(candidate, best) then best = candidate end
                        stack.children = { node = candidate, previous = stack.children }
                    end
                end
            end
        end
    end
    return nil, finish(problem, best, reason, attempts)
end
