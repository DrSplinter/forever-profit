local _, namespace = ...
local Opportunity, Resources = namespace.Opportunity, namespace.Resources

local function itemInfo(key)
    local id = tonumber(key:match("^item:(%d+)$"))
    local getInfo = C_Item and C_Item.GetItemInfo
    local name, link
    if getInfo then name, link = getInfo(id) end
    local variant = type(link) == "string" and link:match("|H(item:[%d:%-]+)|h")
    if variant then
        local canonical = variant:match("^(item:%d+)")
        if canonical ~= key then variant = nil end
    end
    return name or key, variant
end

local function merchantCosts(action, amount, owned)
    local prices = {}
    if not action or owned == nil then return prices end
    local _, lot = next(action.output)
    local price = action.input[Resources.money] or 0
    for crafts = 1, 100 do
        local required = amount * crafts
        if required > Resources.maxInteger then break end
        local missing = required - owned
        if missing > 0 then
            local remainder = missing % lot
            local lots = (missing - remainder) / lot + (remainder > 0 and 1 or 0)
            local cost = lots * price
            if lots > action.limit or cost > Resources.maxInteger then break end
            prices[missing] = { cost = cost, source = "merchant", units = lots * lot }
        end
    end
    return prices
end

function namespace.captureOpportunities(feeRate, deposit, selectedPrice)
    local snapshot = namespace.captureSnapshot()
    local recipes, merchants, items, variants = {}, {}, {}, {}
    local function collect(key)
        if items[key] then return end
        local name, variant = itemInfo(key)
        items[key] = { name = name, variant = variant }
        if variant then variants[variant] = true end
    end
    for id, action in pairs(snapshot.catalog) do
        if snapshot.recipeLimits[id] then
            recipes[#recipes + 1] = action
            collect(next(action.output))
            for key in pairs(action.input) do collect(key) end
        elseif id:match("^buy:") then
            merchants[next(action.output)] = action
        end
    end
    local quotes, venue, status = namespace.opportunityMarket(variants, 1800)
    local _, marketQuote = next(quotes)
    local market = marketQuote and marketQuote.market
    local rows = {}
    for _, action in ipairs(recipes) do
        local product, count = next(action.output)
        local quote = quotes[items[product].variant]
        local materials = {}
        for key, amount in pairs(action.input) do
            local raw = quotes[items[key].variant]
            local net = raw and Opportunity.netSale(raw.indicativePrice, feeRate)
            materials[key] = {
                vendor = snapshot.prices[key],
                market = raw,
                auctionSale = net and { status = raw.status, market = raw.market,
                    source = raw.source, age = raw.age, unitNet = net },
                acquire = merchantCosts(merchants[key], amount,
                    snapshot.inventory and (snapshot.inventory[key] or 0)),
            }
        end
        local input = {
            product = product, outputCount = count, reagents = action.input,
            inventory = snapshot.inventory, materials = materials, craftLimit = action.limit,
            market = market,
            listPrice = selectedPrice and selectedPrice[action.id] or (quote and quote.indicativePrice),
            feeRate = feeRate, depositPerUnit = deposit, cap = 5,
        }
        rows[#rows + 1] = {
            id = action.id, name = items[product].name, market = quote, input = input,
            result = Opportunity.evaluate(input),
        }
    end
    return rows, items, venue, status
end
