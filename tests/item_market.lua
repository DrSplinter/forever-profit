local loadAddon = dofile("tests/load_addon.lua")
local namespace = loadAddon({ SlashCmdList = {} })
local market = namespace.ItemMarket
local item = "item:123:0"
local observation = {
    market = "test", item = item, source = "fixture", coverage = "complete",
    observedAt = 100, indicativePrice = 0, observedQuantity = 0,
}

local current = assert(market.current(observation, "test", item, 110, 10))
assert(current.status == "current" and current.age == 10)
assert(current.coverage == "complete" and current.consistency == "unknown")
assert(current.indicativePrice == 0 and current.observedQuantity == 0)
assert(current.history == nil and current.turnover == nil)
for _, now in ipairs({ 99, 111 }) do
    local stale = assert(market.current(observation, "test", item, now, 10))
    assert(stale.status == "stale" and stale.source == "fixture" and stale.observedAt == 100)
    assert(stale.indicativePrice == nil and stale.observedQuantity == nil and stale.tiers == nil)
end
assert(market.current(nil, "test", item, 110, 10).status == "missing")
assert(market.current(observation, "other", item, 110, 10).status == "missing")
assert(market.current(observation, "test", "item:123", 110, 10).status == "missing")
assert(market.current(5, "test", item, 110, 10) == nil)
observation.tiers = { [2] = { kind = "commodity", quantity = 2, unitPrice = 1 } }
local invalid, reason = market.current(observation, "test", item, 110, 10)
assert(invalid == nil and reason == "invalid_observation")

local scope = { character = "p", venue = "v", auctioneer = "a", zone = "z", location = "l" }
local function listing(variant, kind, quantity, buyout)
    return assert(namespace.Auctions.normalizeListing({
        itemID = 123, variant = variant, kind = kind, quantity = quantity,
        buyout = buyout, minBid = 0, bid = 0,
    }))
end
local rows = {
    [0] = listing(item, "lot", 3, 11),
    [1] = listing(item, "lot", 3, 11),
    [2] = listing(item, "commodity", 5, 20),
    [3] = listing(item, "lot", 3, 0),
    [4] = listing("item:123:1", "lot", 1, 1),
}
local scan = {
    id = 1, build = "71139", source = "auction_replication",
    scope = scope, location = scope.location, requestedAt = 99, observedAt = 100,
    read = 5, accepted = 5, skipped = 0, expected = 6,
    reason = "house_closed", coverage = "partial", consistency = "unknown",
    lots = rows, rejections = {},
}
local history = assert(namespace.Auctions.openHistory({ version = 2, scans = { scan }, nextScanID = 2 }))
local result = assert(market.localAuction(history, scope, item, 110, 10))
assert(result.status == "current" and result.coverage == "partial")
assert(result.indicativePrice == 3 and result.observedQuantity == 11)
assert(result.tiers[1].unitPrice == 4 and result.tiers[2].lotPrice == 11)
assert(result.tiers[2].lotQuantity == 3 and result.tiers[2].lots == 2)
local expired = assert(market.localAuction(history, scope, item, 111, 10))
assert(expired.status == "stale" and expired.tiers == nil and expired.market == result.market)
local empty = assert(market.localAuction(history, scope, "item:123:2", 110, 10))
assert(empty.observedQuantity == nil and empty.indicativePrice == nil and #empty.tiers == 0)
local batch, coverage = market.localBatch(history, scope, { [item] = true, ["item:123:2"] = true }, 110, 10)
assert(coverage == "partial" and batch[item].observedQuantity == result.observedQuantity)
assert(batch[item].market == result.market and batch["item:123:2"].observedQuantity == nil)
local purchase = assert(market.acquisition(result, 2))
assert(purchase.cost == 11 and purchase.units == 3 and purchase.indicative)
local mixed = assert(market.acquisition(result, 7))
assert(mixed.cost == 26 and mixed.units == 7)
assert(market.acquisition(result, 12) == nil)
assert(market.acquisition(expired, 1) == nil)

rows[0] = listing(item, "lot", namespace.Resources.maxInteger, 1)
rows[1] = listing(item, "lot", namespace.Resources.maxInteger, 1)
local overflow, overflowReason = market.localAuction(history, scope, item, 110, 10)
assert(overflow == nil and overflowReason == "quantity_overflow")

scan.consistency = "invalidated"
local unusable, unusableReason = market.localAuction(history, scope, item, 110, 10)
assert(unusable == nil and unusableReason == "invalidated")
assert(select(2, market.localAuction(history, {}, item, 110, 10)) == "unknown_scope")

print("item market tests passed")
