local _, namespace = ...
local ItemMarket = {}
namespace.ItemMarket = ItemMarket

local Resources = namespace.Resources
local Auctions = namespace.Auctions
local quantity = Resources.isQuantity
local maxInteger = Resources.maxInteger

local function nonempty(value)
    return type(value) == "string" and value ~= ""
end

local function optionalQuantity(value)
    return value == nil or quantity(value)
end

local function positive(value)
    return quantity(value) and value > 0
end

local function validTiers(tiers)
    if tiers == nil then return true end
    if type(tiers) ~= "table" then return false end
    local count = 0
    for index, tier in pairs(tiers) do
        if not positive(index) or type(tier) ~= "table" then return false end
        if tier.kind == "commodity" then
            if not quantity(tier.unitPrice) or not positive(tier.quantity) then return false end
        elseif tier.kind == "lot" then
            if not quantity(tier.lotPrice) or not positive(tier.lotQuantity)
                or not positive(tier.lots) then return false end
        else
            return false
        end
        count = count + 1
    end
    for index = 1, count do
        if tiers[index] == nil then return false end
    end
    return true
end

-- Call with an observation for the requested exact market and item identity.
-- Optional history and turnover are unavailable when their fields are absent.
function ItemMarket.current(observation, market, item, now, maxAge)
    assert(nonempty(market) and nonempty(item), "Expected market and item identities")
    assert(quantity(now) and quantity(maxAge), "Expected timestamps in whole seconds")
    local result = { market = market, item = item, status = "missing" }
    if observation ~= nil and type(observation) ~= "table" then return nil, "invalid_observation" end
    if not observation or observation.market ~= market or observation.item ~= item then
        return result
    end
    if not nonempty(observation.source) or not quantity(observation.observedAt)
        or (observation.coverage ~= "complete" and observation.coverage ~= "partial"
            and observation.coverage ~= "unknown")
        or (observation.consistency ~= nil and observation.consistency ~= "unknown"
            and observation.consistency ~= "verified")
        or not optionalQuantity(observation.indicativePrice)
        or not optionalQuantity(observation.observedQuantity)
        or not validTiers(observation.tiers) then
        return nil, "invalid_observation"
    end
    result.source = observation.source
    result.observedAt = observation.observedAt
    result.coverage = observation.coverage
    result.consistency = observation.consistency or "unknown"
    result.age = now - observation.observedAt
    if result.age < 0 or result.age > maxAge then
        result.status = "stale"
        return result
    end
    result.status = "current"
    result.indicativePrice = observation.indicativePrice
    result.observedQuantity = observation.observedQuantity
    result.tiers = observation.tiers
    return result
end

-- Length prefixes preserve all observed venue components without collisions.
local function marketKey(scope)
    local parts = {}
    for _, key in ipairs({ "character", "venue", "auctioneer", "zone", "location" }) do
        local value = scope[key]
        parts[#parts + 1] = #value .. ":" .. value
    end
    return "local-auction:" .. table.concat(parts)
end

local function localQuote(offers, scan, scope, variant, now, maxAge)
    local market = marketKey(scope)
    local observation = {
        market = market, item = variant, source = scan.source,
        observedAt = scan.observedAt, coverage = scan.coverage, consistency = scan.consistency,
    }
    if offers then
        local byItem, reason = Auctions.tiers(offers)
        if not byItem then return nil, reason end
        local tiers, observedQuantity, indicativePrice = {}, nil, nil
        for _, tier in pairs(byItem[variant] or {}) do
            tiers[#tiers + 1] = tier
        end
        table.sort(tiers, function(left, right)
            if left.kind ~= right.kind then return left.kind < right.kind end
            if left.kind == "commodity" then return left.unitPrice < right.unitPrice end
            if left.lotPrice ~= right.lotPrice then return left.lotPrice < right.lotPrice end
            return left.lotQuantity < right.lotQuantity
        end)
        for _, tier in ipairs(tiers) do
            local units, price = tier.quantity, tier.unitPrice
            if tier.kind == "lot" then
                units = tier.lotQuantity * tier.lots
                -- Subtract the remainder before dividing to retain whole copper.
                price = (tier.lotPrice - tier.lotPrice % tier.lotQuantity) / tier.lotQuantity
            end
            if units > maxInteger - (observedQuantity or 0) then
                return nil, "quantity_overflow"
            end
            observedQuantity = (observedQuantity or 0) + units
            indicativePrice = math.min(indicativePrice or price, price)
        end
        observation.tiers = tiers
        observation.observedQuantity = observedQuantity
        observation.indicativePrice = indicativePrice
    end
    return ItemMarket.current(observation, market, variant, now, maxAge)
end

-- Use the validated M4 history reader with an explicit venue and clock.
function ItemMarket.localAuction(history, scope, variant, now, maxAge)
    local offers, status, scan = Auctions.observations(history, scope, variant, now, maxAge)
    if not offers and status ~= "stale" then return nil, status end
    return localQuote(offers, scan, scope, variant, now, maxAge)
end

function ItemMarket.localBatch(history, scope, variants, now, maxAge)
    local current, status, scan = Auctions.selectScan(history, scope, now, maxAge)
    if not current and status ~= "stale" then return {}, status end
    local offers, result = {}, {}
    if current then
        for variant in pairs(variants) do offers[variant] = {} end
        for index, listing in pairs(current.lots) do
            local rows = offers[listing.variant]
            if rows and listing.buyout > 0 then rows[index] = listing end
        end
    end
    for variant in pairs(variants) do
        result[variant] = localQuote(offers[variant], scan, scope, variant, now, maxAge)
    end
    return result, status
end

-- A deterministic indicative basket, using cheapest observed unit rates first.
-- Whole lots may overshoot the requested quantity. This is a feasible basket
-- within observed tiers, without a minimum-cost or live availability guarantee.
function ItemMarket.acquisition(quote, required)
    if not quote or quote.status ~= "current" or not positive(required) then return nil end
    local tiers = {}
    for _, tier in ipairs(quote.tiers or {}) do
        local size = tier.lotQuantity or 1
        local cost = tier.lotPrice or tier.unitPrice
        tiers[#tiers + 1] = { size = size, cost = cost, count = tier.lots or tier.quantity }
    end
    table.sort(tiers, function(a, b)
        local left, right = a.cost / a.size, b.cost / b.size
        if left ~= right then return left < right end
        return a.size < b.size
    end)
    local remaining, cash, units = required, 0, 0
    for _, tier in ipairs(tiers) do
        local remainder = remaining % tier.size
        local count = math.min(tier.count,
            (remaining - remainder) / tier.size + (remainder > 0 and 1 or 0))
        local cost, bought = count * tier.cost, count * tier.size
        if cost > maxInteger - cash or bought > maxInteger - units then return nil end
        cash, units = cash + cost, units + bought
        remaining = remaining - bought
        if remaining <= 0 then
            return { cost = cash, units = units, indicative = true, source = quote.source }
        end
    end
end
