local _, namespace = ...
local Opportunity = {}
namespace.Opportunity = Opportunity

local Resources = namespace.Resources
local quantity = Resources.isQuantity
local maximum = Resources.maxInteger

local function product(a, b)
    if not quantity(a) or not quantity(b) then return nil end
    local value = a * b
    if value <= maximum then return value end
end

local function sum(a, b)
    if a ~= nil and b ~= nil and b <= maximum - a then return a + b end
end

local function fee(gross, rate)
    if not quantity(rate) or rate >= 10000 then return nil end
    local scaled = product(gross, rate)
    if scaled then
        local remainder = scaled % 10000
        return (scaled - remainder) / 10000 + (remainder > 0 and 1 or 0)
    end
end

local function breakEven(cost, rate)
    local scaled = product(cost, 10000)
    if scaled and quantity(rate) and rate < 10000 then
        local divisor = 10000 - rate
        local remainder = scaled % divisor
        return (scaled - remainder) / divisor + (remainder > 0 and 1 or 0)
    end
end

-- Price each execution count independently. Acquire contains explicit total
-- cash for a required missing quantity, including any surplus in whole lots.
local function costs(input, crafts)
    local materials, cash, ownedValue = {}, 0, 0
    for item, amount in pairs(input.reagents) do
        local required = product(amount, crafts)
        local observation = input.materials[item] or {}
        local owned, missing, used, purchase
        if input.inventory and required then
            owned = input.inventory[item] or 0
            used = math.min(required, owned)
            missing = required - used
            if missing == 0 then
                purchase = 0
            elseif observation.acquire and quantity(observation.acquire[missing]) then
                purchase = observation.acquire[missing]
            end
        end
        materials[item] = {
            required = required, owned = owned, missing = missing,
            purchase = purchase, market = observation.market,
        }
        cash = sum(cash, purchase)
        ownedValue = sum(ownedValue, used == 0 and 0 or product(used, observation.liquidation))
    end
    return materials, cash, ownedValue
end

local function evaluate(input, crafts)
    local materials, cash, ownedValue = costs(input, crafts)
    local total = sum(cash, ownedValue)
    local output = product(input.outputCount, crafts)
    local gross = product(output, input.listPrice)
    local charge = fee(gross, input.feeRate)
    local deposit = product(output, input.depositPerUnit)
    local capital = sum(cash, deposit)
    local profit
    if charge and total then profit = gross - charge - total end
    local minimumGross = breakEven(total, input.feeRate)
    return {
        materials = materials, cash = cash, directLiquidation = ownedValue, cost = total,
        output = output, gross = gross, fee = charge, deposit = deposit, capital = capital,
        profit = profit, profitPerUnit = profit and profit / output,
        roi = profit and total > 0 and profit / total or nil,
        breakEven = minimumGross and output and math.ceil(minimumGross / output),
    }
end

-- Inputs are normalized at the observation boundary. Listing price, fee rate
-- in basis points and refundable deposit per output unit are explicit assumptions.
function Opportunity.evaluate(input)
    assert(quantity(input.outputCount) and input.outputCount > 0, "Invalid recipe output")
    assert(quantity(input.cap) and input.cap <= 100 and quantity(input.craftLimit),
        "Invalid craft limits")
    local result = evaluate(input, 1)
    result.suggestedCrafts = 0
    result.ownedFinished = input.inventory and (input.inventory[input.product] or 0)
    result.ownListings = input.ownListings
    result.ownSales = input.ownSales
    local sales = quantity(input.ownSales) and input.ownSales or 0
    local cap = math.min(input.cap, input.craftLimit)
    local target = math.min(product(input.outputCount, cap) or maximum,
        math.max(input.outputCount, sales))
    local stock = sum(result.ownedFinished, input.ownListings or 0)
    if not stock then
        result.reason = "stock_unknown"
    elseif stock >= target or (sales < input.outputCount and stock > 0) then
        result.reason = cap == 0 and "craft_unavailable" or "already_stocked"
    elseif not result.profit or not result.capital or not result.output then
        result.reason = "data_unavailable"
    elseif result.profit <= 0 then
        result.reason = "unprofitable"
    else
        local budget = input.inventory[Resources.money] or 0
        local limit = math.floor((target - stock) / input.outputCount)
        -- Unknown active listings allow at most one test execution.
        if input.ownListings == nil then limit = math.min(limit, 1) end
        for count = limit, 1, -1 do
            local candidate = count == 1 and result or evaluate(input, count)
            if candidate.capital and candidate.capital <= budget and candidate.profit
                and candidate.profit > 0 then
                result.suggestedCrafts = count
                break
            end
        end
        result.reason = result.suggestedCrafts > 0 and "supported" or "insufficient_cash_or_supply"
    end
    return result
end

function Opportunity.forQuantity(input, crafts)
    if not quantity(crafts) or crafts < 1 or crafts > 100 then return nil end
    return evaluate(input, crafts)
end
