local loadAddon = dofile("tests/load_addon.lua")
local frames, requests, reads = {}, 0, 0
local now, clock, count = 1000, 0, 102
local badIndex
local hook
local venue, commodity, ready = "Auctioneer A", false, true
local variant = "item:123:0"
local legacy = { version = 1, scans = { "older observations" } }
local function client(saved)
    local namespace, environment = loadAddon({
        ForeverProfitAuctionHistoryV2 = saved,
        ForeverProfitAuctionHistory = legacy,
        SlashCmdList = {},
        CreateFrame = function()
            local frame = {
                RegisterEvent = function() end,
                SetScript = function(self, name, handler) self[name] = handler end,
            }
            frames[#frames + 1] = frame
            return frame
        end,
        C_AuctionHouse = {
            ReplicateItems = function() requests = requests + 1; hook() end,
            GetNumReplicateItems = function() return count end,
            GetReplicateItemInfo = function(index)
                assert(index >= 0 and index < count)
                reads = reads + 1
                local buyout = commodity and 200 or 105
                if index == badIndex then buyout = nil end
                return nil, nil, 20, nil, nil, nil, nil, 60, nil, buyout, 0,
                    nil, nil, nil, nil, 0, 123, true
            end,
            GetReplicateItemLink = function() return "|H" .. variant .. "|h[Item]|h" end,
            MakeItemKey = function(itemID) return itemID end,
            GetItemKeyInfo = function() return { isCommodity = commodity } end,
            IsThrottledMessageSystemReady = function() return ready end,
        },
        hooksecurefunc = function(_, name, callback)
            assert(name == "ReplicateItems")
            hook = callback
        end,
        GetBuildInfo = function() return "1.60.1", "71139" end,
        UnitName = function(unit) assert(unit == "npc"); return venue end,
        GetZoneText = function() return "Test zone" end,
        UnitGUID = function(unit)
            if unit == "player" then return "Player-Test" end
            if unit == "npc" and venue then return "NPC-" .. venue end
        end,
        GetMinimapZoneText = function() return "Test location" end,

        GetServerTime = function() return now end,
        GetTime = function() return clock end,
        print = function() end,
    })
    local frame = frames[#frames]
    frame:OnEvent("ADDON_LOADED", "ForeverProfit")
    return namespace, environment, frame
end

local addon, environment, frame = client()
local auction = addon.Auctions
local function event(name) frame:OnEvent(name) end
addon.scanAuctions()
assert(requests == 0)
event("AUCTION_HOUSE_SHOW")
environment.SlashCmdList.FOREVERPROFIT("auction scan")
addon.scanAuctions()
assert(requests == 1)
now = 1001
event("REPLICATE_ITEM_LIST_UPDATE")
assert(reads == 0)
frame:OnUpdate()
assert(reads == 100 and environment.ForeverProfitAuctionHistoryV2 == nil)
event("REPLICATE_ITEM_LIST_UPDATE")
frame:OnUpdate()
local history = environment.ForeverProfitAuctionHistoryV2
local offers, status, scan = addon.auctionObservations(variant, 60)
assert(status == "complete" and scan.observedAt == 1001 and scan.requestedAt == 1000)
assert(scan.scope.venue == "Auctioneer A" and scan.consistency == "unknown" and scan.build == "71139")
assert(offers[0].quantity == 20 and offers[0].buyout == 105)
assert(auction.tiers(offers)[variant]["lot:105:20"].lots == 102)
event("REPLICATE_ITEM_LIST_UPDATE")
assert(#environment.ForeverProfitAuctionHistoryV2.scans == 1)
assert(auction.record(history, scan) == history)
assert(environment.ForeverProfitAuctionHistory == legacy)
local other = { character = "Other", auctioneer = "NPC-" .. venue,
    venue = venue, zone = "Test zone", location = "Test location" }
assert(select(2, auction.observations(history, other, variant, now, 60)) == "unknown")
assert(select(2, auction.observations(history, scan.scope, variant, 1000, 60)) == "stale")
assert(select(2, auction.observations(history, scan.scope, variant, 1062, 60)) == "stale")
assert(not auction.normalizeListing({ itemID = 1, variant = "item:1:0", quantity = 1, buyout = 2^53, minBid = 0, bid = 0, kind = "lot" }))

addon, environment, frame = client(history)
event("AUCTION_HOUSE_SHOW")
addon.scanAuctions()
assert(requests == 1)
now, count, badIndex = 1900, 2, 1
addon.scanAuctions()
event("REPLICATE_ITEM_LIST_UPDATE")
frame:OnUpdate()
assert(environment.ForeverProfitAuctionHistoryV2 == history)
clock = clock + 2
frame:OnUpdate()
offers, status, scan = addon.auctionObservations(variant, 60)
assert(status == "partial" and scan.skipped == 1 and offers[0] and not offers[1])
assert(scan.rejections[1] == "invalid_buyout")
assert(auction.rejectionCounts(scan.rejections).invalid_buyout == 1)
assert(#history.scans == 1)
now, count = 2800, 102
addon.scanAuctions()
event("REPLICATE_ITEM_LIST_UPDATE")
frame:OnUpdate()
event("AUCTION_HOUSE_CLOSED")
assert(environment.ForeverProfitAuctionHistoryV2.scans[3].reason == "house_closed")
assert(not frame.OnUpdate)

now = 3700
event("AUCTION_HOUSE_SHOW")
addon.scanAuctions()
clock = clock + 31
frame:OnUpdate()
assert(environment.ForeverProfitAuctionHistoryV2.scans[4].reason == "response_timeout")
offers, status, scan = addon.auctionObservations(variant, 60)
assert(status == "unknown" and offers == nil and scan.observedAt == nil)
now, count = 4600, 0
addon.scanAuctions()
event("REPLICATE_ITEM_LIST_UPDATE")
frame:OnUpdate()
offers, status, scan = addon.auctionObservations(variant, 60)
assert(status == "complete" and next(offers) == nil and scan.id == 5)
assert(#environment.ForeverProfitAuctionHistoryV2.scans == 4)
assert(environment.ForeverProfitAuctionHistoryV2.scans[1].id == 2)

now, count, badIndex = 5500, 2, 1
addon.scanAuctions()
event("REPLICATE_ITEM_LIST_UPDATE")
frame:OnUpdate()
badIndex = nil
clock = clock + 2
event("REPLICATE_ITEM_LIST_UPDATE")
frame:OnUpdate()
offers, status, scan = addon.auctionObservations(variant, 60)
assert(status == "complete" and scan.skipped == 0 and offers[1])
assert(next(scan.rejections) == nil)

now = 6400
addon.scanAuctions()
hook()
assert(not frame.OnUpdate and environment.ForeverProfitAuctionHistoryV2.scans[4].reason == "other_replication_request")
assert(select(2, addon.auctionObservations(variant, 60)) == "invalidated")

local future = { version = 3, scans = {} }
addon, environment, frame = client(future)
event("AUCTION_HOUSE_SHOW")
addon.scanAuctions()
assert(requests == 7 and environment.ForeverProfitAuctionHistoryV2 == future)

venue, commodity, ready = "Auctioneer B", true, false
addon, environment, frame = client()
event("AUCTION_HOUSE_SHOW")
addon.scanAuctions()
assert(requests == 7 and not frame.OnUpdate)
ready = true
addon.scanAuctions()
event("REPLICATE_ITEM_LIST_UPDATE")
frame:OnUpdate()
offers, status, scan = addon.auctionObservations(variant, 60)
assert(status == "complete" and scan.scope.venue == "Auctioneer B")
assert(offers[0].kind == "commodity" and offers[0].buyout == 200)
local tier = auction.tiers(offers)[variant]["commodity:10"]
assert(tier.kind == "commodity" and tier.unitPrice == 10 and tier.quantity == 40)
assert(not auction.normalizeListing({ itemID = 1, variant = "item:1:0", quantity = 2, buyout = 13,
    minBid = 0, bid = 0, kind = "commodity" }))
local _, overflow = auction.tiers({
    { kind = "commodity", itemID = 1, variant = "item:1:0", quantity = 9007199254740991,
        buyout = 9007199254740991, minBid = 0, bid = 0 },
    { kind = "commodity", itemID = 1, variant = "item:1:0", quantity = 1,
        buyout = 1, minBid = 0, bid = 0 },
})
assert(overflow == "quantity_overflow")

local function listing(id, payload, kind)
    return assert(auction.normalizeListing({
        itemID = id, variant = payload, kind = kind, quantity = 20,
        buyout = 200, minBid = 0, bid = 0,
    }))
end

for _, kind in ipairs({ "lot", "commodity" }) do
    local mixed = {
        listing(123, variant, kind),
        listing(123, "item:123:5", kind),
        listing(456, "item:456:0", kind),
    }
    local priceTiers = assert(auction.tiers(mixed))
    local key = kind == "lot" and "lot:200:20" or "commodity:10"
    for _, lot in ipairs(mixed) do
        local entry = assert(priceTiers[lot.variant][key])
        assert(entry.lots == 1 or entry.quantity == 20)
    end
end
assert(next((addon.auctionObservations("item:123:5", 60))) == nil)
assert(select(2, addon.auctionObservations(123, 60)) == "unknown_identity")

local scopeB = scan.scope
event("AUCTION_HOUSE_CLOSED")
assert(select(2, addon.auctionObservations(variant, 60)) == "unknown_scope")
assert(select(2, addon.auctionObservations(variant, 60, scopeB)) == "complete")
venue, now = "Auctioneer A", now + 900
event("AUCTION_HOUSE_SHOW")
assert(select(2, addon.auctionObservations(variant, 2000)) == "unknown")
addon.scanAuctions()
event("REPLICATE_ITEM_LIST_UPDATE")
frame:OnUpdate()
local _, _, venueA = addon.auctionObservations(variant, 60)
assert(venueA.scope.character == scopeB.character and venueA.scope.venue ~= scopeB.venue)
assert(select(3, addon.auctionObservations(variant, 2000, scopeB)).scope.venue == "Auctioneer B")
local differentNpc = { character = scopeB.character, venue = scopeB.venue, zone = scopeB.zone,
    location = scopeB.location, auctioneer = "A second NPC with the same name" }
assert(select(2, addon.auctionObservations(variant, 2000, differentNpc)) == "unknown")

history = environment.ForeverProfitAuctionHistoryV2
assert(auction.openHistory(history) == history)
local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, element in pairs(value) do result[key] = copy(element) end
    return result
end
local corruptions = {
    function(saved) saved.scans[3], saved.scans[2] = saved.scans[2], nil end,
    function(saved) saved.scans.extra = true end,
    function(saved) saved.nextScanID = 100 end,
    function(_, row) row.lots[0] = nil end,
    function(_, row) row.lots[2], row.lots[0] = row.lots[0], nil end,
    function(_, row) row.lots[0].variant = "item:124:0" end,
    function(_, row) row.lots[0].minBid = nil end,
    function(_, row) row.lots[0].buyout = "200" end,
    function(_, row) row.lots[0].quantity = 13 end,
    function(_, row) row.accepted = 1 end,
    function(_, row) row.skipped = 1 end,
    function(_, row) row.expected = 3 end,
    function(_, row) row.expected = nil end,
    function(_, row) row.observedAt = row.requestedAt - 1 end,
    function(_, row) row.rejections[0] = "missing_item_link" end,
    function(_, row)
        row.lots[0], row.rejections[0] = nil, "made_up_reason"
        row.accepted, row.skipped, row.coverage, row.reason = 1, 1, "partial", "rejected_rows"
    end,
    function(_, row) row.coverage = "partial" end,
    function(_, row) row.consistency = "verified" end,
    function(_, row) row.scope.venue = "" end,
}
for i, corrupt in ipairs(corruptions) do
    local saved = copy(history)
    corrupt(saved, saved.scans[2])
    assert(auction.openHistory(saved) == nil, "accepted corrupt snapshot " .. i)
end

now, count = now + 900, 102
addon.scanAuctions()
event("REPLICATE_ITEM_LIST_UPDATE")
frame:OnUpdate()
count = 103
event("REPLICATE_ITEM_LIST_UPDATE")
local blocked, result, invalid = addon.auctionObservations(variant, 60)
assert(blocked == nil and result == "invalidated" and invalid.accepted == 100)
assert(invalid.coverage == "partial" and invalid.reason == "results_replaced")
assert(auction.openHistory(environment.ForeverProfitAuctionHistoryV2))

now, count = now + 900, 102
addon.scanAuctions()
event("REPLICATE_ITEM_LIST_UPDATE")
frame:OnUpdate()
variant = "item:123:9"
event("REPLICATE_ITEM_LIST_UPDATE")
frame:OnUpdate()
local changed, full, unverified = addon.auctionObservations(variant, 60)
assert(full == "complete" and unverified.consistency == "unknown")
assert(unverified.lots[0].variant == "item:123:0" and changed[100] and not changed[0])

-- A saved scan remains available to the Opportunities provider outside the
-- auction window and with no merchant open. Keep exact variants separate.
event("AUCTION_HOUSE_CLOSED")
local wanted = { ["item:123:0"] = true, ["item:123:9"] = true, ["item:123:99"] = true }
local quotes, label, coverage = addon.opportunityMarket(wanted, 60)
assert(label == "Auctioneer A / Test location" and coverage == "complete")
assert(quotes["item:123:0"].observedQuantity == 2000)
assert(quotes["item:123:9"].observedQuantity == 40)
assert(quotes["item:123:99"].observedQuantity == nil and quotes["item:123:99"].indicativePrice == nil)
assert(quotes["item:123:0"].consistency == "unknown")
local basket = assert(addon.ItemMarket.acquisition(quotes["item:123:9"], 23))
assert(basket.cost == 230 and basket.units == 23 and basket.indicative)
now = now + 61
local refreshed, _, quoteStatus = addon.opportunityMarket(wanted, 60)
assert(quoteStatus == "stale" and refreshed["item:123:0"].status == "stale")
assert(addon.ItemMarket.acquisition(refreshed["item:123:0"], 1) == nil)

now, count, venue = now + 900, 0, nil
event("AUCTION_HOUSE_SHOW")
addon.scanAuctions()
event("REPLICATE_ITEM_LIST_UPDATE")
frame:OnUpdate()
local noVenue = environment.ForeverProfitAuctionHistoryV2.scans[4]
assert(noVenue.scope == nil and noVenue.coverage == "complete" and noVenue.consistency == "unknown")
assert(select(2, addon.auctionObservations(variant, 60)) == "unknown_scope")
print("auction tests passed")
