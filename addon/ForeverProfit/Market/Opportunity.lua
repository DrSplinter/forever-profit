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

function Opportunity.netSale(gross, rate)
    local charge = fee(gross, rate)
    if charge then return gross - charge end
end

-- Price each execution count independently. Acquire contains explicit total
-- cash for a required missing quantity, including any surplus in whole lots.
local function valueOf(used, price)
    if used == 0 then return 0 end
    return product(used, price)
end

local function costs(input, crafts)
    local materials, cash, vendorValue, auctionValue, ownedValue = {}, 0, 0, 0, 0
    local indicative = false
    for item, amount in pairs(input.reagents) do
        local required = product(amount, crafts)
        local observation = input.materials[item] or {}
        local owned, missing, used, purchase, offer
        if input.inventory and required then
            owned = input.inventory[item] or 0
            used = math.min(required, owned)
            missing = required - used
            if missing == 0 then
                purchase = 0
            else
                offer = observation.acquire and observation.acquire[missing]
                local quote = observation.market
                local basket = quote and input.market ~= nil and quote.market == input.market
                    and namespace.ItemMarket.acquisition(quote, missing)
                if basket and (not offer or basket.cost < offer.cost) then offer = basket end
                if type(offer) == "table" and quantity(offer.cost) then
                    purchase = offer.cost
                    indicative = indicative or offer.indicative == true
                end
            end
        end
        local auction = observation.auctionSale
        local net = auction and auction.status == "current" and auction.market == input.market
            and input.market ~= nil and type(auction.source) == "string"
            and quantity(auction.age) and quantity(auction.unitNet) and auction.unitNet or nil
        local vendor = quantity(observation.vendor) and observation.vendor or nil
        materials[item] = {
            required = required, owned = owned, missing = missing,
            purchase = purchase, market = observation.market,
            purchaseOffer = offer,
            vendorUnit = vendor, auctionUnitNet = net, auctionSale = auction,
        }
        cash = sum(cash, purchase)
        vendorValue = sum(vendorValue, valueOf(used, vendor))
        auctionValue = sum(auctionValue, valueOf(used, net))
        ownedValue = sum(ownedValue, valueOf(used, vendor and net and math.max(vendor, net)))
    end
    return materials, cash, ownedValue, vendorValue, auctionValue, indicative
end

local function evaluate(input, crafts)
    local materials, cash, ownedValue, vendorValue, auctionValue, indicative = costs(input, crafts)
    local total = sum(cash, ownedValue)
    local output = product(input.outputCount, crafts)
    local gross = product(output, input.listPrice)
    local charge = fee(gross, input.feeRate)
    local deposit = product(output, input.depositPerUnit)
    local capital = sum(cash, deposit)
    local profit
    if charge and total then profit = gross - charge - total end
    local vendorCost = sum(cash, vendorValue)
    local budget = input.inventory and (input.inventory[Resources.money] or 0)
    local minimumGross = breakEven(total, input.feeRate)
    return {
        materials = materials, cash = cash, directVendor = vendorValue, directAuction = auctionValue,
        vendorProfit = charge and vendorCost and (gross - charge - vendorCost), cost = total,
        output = output, gross = gross, fee = charge, deposit = deposit, capital = capital,
        profit = profit, profitPerUnit = profit and profit / output,
        roi = profit and total > 0 and profit / total or nil,
        breakEven = minimumGross and output and math.ceil(minimumGross / output),
        indicativeAcquisition = indicative, crafts = crafts,
        hypothetical = crafts > input.craftLimit or budget == nil or capital == nil or capital > budget,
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
    local stock = sum(result.ownedFinished, input.ownListings or 0)
    if input.cap == 0 or input.craftLimit == 0 then
        result.reason = "craft_unavailable"
    elseif not stock then
        result.reason = "stock_unknown"
    elseif stock > 0 then
        result.reason = "already_stocked"
    elseif not result.profit or not result.capital or not result.output then
        result.reason = "data_unavailable"
    elseif result.profit <= 0 then
        result.reason = "unprofitable"
    else
        if not result.hypothetical then result.suggestedCrafts = 1 end
        result.reason = result.suggestedCrafts > 0 and "supported" or "insufficient_cash_or_supply"
    end
    result.suggestedOutput = result.suggestedCrafts * input.outputCount
    return result
end

function Opportunity.forQuantity(input, crafts)
    if not quantity(crafts) or crafts < 1 or crafts > 100 then return nil end
    return evaluate(input, crafts)
end
