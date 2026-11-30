local namespace = dofile("tests/load_addon.lua")({ SlashCmdList = {} })
local evaluate = namespace.Opportunity.evaluate
local vest, leather = "item:100", "item:101"
local input = {
    product = vest, outputCount = 1, reagents = { [leather] = 2 },
    inventory = { money = 1000, [leather] = 50 },
    materials = { [leather] = { liquidation = 20, acquire = { [2] = 55 } } },
    listPrice = 100, feeRate = 500, depositPerUnit = 5, cap = 20, craftLimit = 20,
}

-- A hypothetical Moonglow Vest with a margin and no demand evidence.
local quote = evaluate(input)
assert(quote.profit == 55 and quote.fee == 5 and quote.deposit == 5)
assert(quote.cost == 40 and quote.directLiquidation == 40 and quote.cash == 0)
assert(quote.breakEven == 43 and quote.suggestedCrafts == 1)
assert(input.inventory[leather] == 50 and input.inventory[vest] == nil)
input.inventory[vest] = 1
assert(evaluate(input).suggestedCrafts == 0)
input.ownListings, input.ownSales = 1, 4
assert(evaluate(input).suggestedCrafts == 2)
input.ownListings = nil
assert(evaluate(input).suggestedCrafts == 1)
input.ownSales, input.inventory[vest] = nil, nil
input.listPrice = 43
assert(evaluate(input).profit == 0 and evaluate(input).suggestedCrafts == 0)
input.listPrice = 40
assert(evaluate(input).profit < 0 and evaluate(input).suggestedCrafts == 0)
input.listPrice = nil
assert(evaluate(input).profit == nil and evaluate(input).suggestedCrafts == 0)
input.listPrice = 100
input.inventory[leather] = nil
quote = evaluate(input)
assert(quote.cash == 55 and quote.directLiquidation == 0 and quote.profit == 40)
input.inventory.money = 59
assert(evaluate(input).suggestedCrafts == 0)
input.inventory.money = 60
assert(evaluate(input).suggestedCrafts == 1)
input.materials[leather].acquire = nil
assert(evaluate(input).profit == nil and evaluate(input).suggestedCrafts == 0)
input.inventory[leather] = 2
input.materials[leather].liquidation = 0
assert(evaluate(input).profit == 95 and evaluate(input).roi == nil)
input.depositPerUnit = nil
assert(evaluate(input).profit == 95 and evaluate(input).suggestedCrafts == 0)
input.inventory = nil
assert(evaluate(input).reason == "stock_unknown")

print("opportunity tests passed")
