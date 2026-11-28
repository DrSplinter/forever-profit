local loadAddon = dofile("tests/load_addon.lua")
local frames, requests, reads = {}, 0, 0
local now, clock, count = 1000, 0, 102
local badIndex
local hook
local realm, commodity, ready = "Test", false, true
local function client(saved)
    local namespace, environment = loadAddon({
        ForeverProfitAuctionHistory = saved,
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
            GetReplicateItemLink = function() return "|Hitem:123:0|h[Item]|h" end,
            MakeItemKey = function(itemID) return itemID end,
            GetItemKeyInfo = function() return { isCommodity = commodity } end,
            IsThrottledMessageSystemReady = function() return ready end,
        },
        hooksecurefunc = function(_, name, callback)
            assert(name == "ReplicateItems")
            hook = callback
        end,
        GetBuildInfo = function() return "1.60.1", "71139" end,
        GetRealmName = function() return realm end,
        UnitGUID = function() return "Player-Test" end,
        GetMinimapZoneText = function() return "Test location" end,
        UnitFactionGroup = function() return "Alliance" end,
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
assert(reads == 100 and environment.ForeverProfitAuctionHistory == nil)
event("REPLICATE_ITEM_LIST_UPDATE")
frame:OnUpdate()
local history = environment.ForeverProfitAuctionHistory
local offers, status, scan = addon.auctionOffers(123, 60)
assert(status == "complete" and scan.observedAt == 1001 and scan.requestedAt == 1000)
assert(scan.market == "Test/Alliance" and scan.build == "71139")
assert(offers[0].quantity == 20 and offers[0].buyout == 105)
assert(auction.tiers(offers)["lot:105:20"].lots == 102)
event("REPLICATE_ITEM_LIST_UPDATE")
assert(#environment.ForeverProfitAuctionHistory.scans == 1)
assert(auction.record(history, scan) == history)
assert(select(2, auction.offers(history, "Other", 123, now, 60)) == "unknown")
assert(select(2, auction.offers(history, scan.market, 123, 1000, 60)) == "stale")
assert(select(2, auction.offers(history, scan.market, 123, 1062, 60)) == "stale")
assert(not auction.normalizeListing({ itemID = 1, quantity = 1, buyout = 2^53, minBid = 0, bid = 0, kind = "lot" }))

addon, environment, frame = client(history)
event("AUCTION_HOUSE_SHOW")
addon.scanAuctions()
assert(requests == 1)
now, count, badIndex = 1900, 2, 1
addon.scanAuctions()
event("REPLICATE_ITEM_LIST_UPDATE")
frame:OnUpdate()
assert(environment.ForeverProfitAuctionHistory == history)
clock = clock + 2
frame:OnUpdate()
offers, status, scan = addon.auctionOffers(123, 60)
assert(status == "partial" and scan.skipped == 1 and offers[0] and not offers[1])
assert(#history.scans == 1)
now, count = 2800, 102
addon.scanAuctions()
event("REPLICATE_ITEM_LIST_UPDATE")
frame:OnUpdate()
event("AUCTION_HOUSE_CLOSED")
assert(environment.ForeverProfitAuctionHistory.scans[3].reason == "house_closed")
assert(not frame.OnUpdate)

now = 3700
event("AUCTION_HOUSE_SHOW")
addon.scanAuctions()
clock = clock + 31
frame:OnUpdate()
assert(environment.ForeverProfitAuctionHistory.scans[4].reason == "response_timeout")
offers, status, scan = addon.auctionOffers(123, 60)
assert(status == "partial" and offers == nil and scan.observedAt == nil)
now, count = 4600, 0
addon.scanAuctions()
event("REPLICATE_ITEM_LIST_UPDATE")
frame:OnUpdate()
offers, status, scan = addon.auctionOffers(123, 60)
assert(status == "complete" and next(offers) == nil and scan.id == 5)
assert(#environment.ForeverProfitAuctionHistory.scans == 4)
assert(environment.ForeverProfitAuctionHistory.scans[1].id == 2)

now, count, badIndex = 5500, 2, 1
addon.scanAuctions()
event("REPLICATE_ITEM_LIST_UPDATE")
frame:OnUpdate()
badIndex = nil
clock = clock + 2
event("REPLICATE_ITEM_LIST_UPDATE")
frame:OnUpdate()
offers, status, scan = addon.auctionOffers(123, 60)
assert(status == "complete" and scan.skipped == 0 and offers[1])

now = 6400
addon.scanAuctions()
hook()
assert(not frame.OnUpdate and environment.ForeverProfitAuctionHistory.scans[4].reason == "other_replication_request")

local future = { version = 2, scans = {} }
addon, environment, frame = client(future)
event("AUCTION_HOUSE_SHOW")
addon.scanAuctions()
assert(requests == 7 and environment.ForeverProfitAuctionHistory == future)

realm, commodity, ready = "", true, false
addon, environment, frame = client()
event("AUCTION_HOUSE_SHOW")
addon.scanAuctions()
assert(requests == 7 and not frame.OnUpdate)
ready = true
addon.scanAuctions()
event("REPLICATE_ITEM_LIST_UPDATE")
frame:OnUpdate()
offers, status, scan = addon.auctionOffers(123, 60)
assert(status == "complete" and scan.market == "character/Player-Test")
assert(offers[0].kind == "commodity" and offers[0].buyout == 200)
local tier = auction.tiers(offers)["commodity:10"]
assert(tier.kind == "commodity" and tier.unitPrice == 10 and tier.quantity == 40)
assert(not auction.normalizeListing({ itemID = 1, quantity = 2, buyout = 13,
    minBid = 0, bid = 0, kind = "commodity" }))
local _, overflow = auction.tiers({
    { kind = "commodity", quantity = 9007199254740991, buyout = 9007199254740991 },
    { kind = "commodity", quantity = 1, buyout = 1 },
})
assert(overflow == "quantity_overflow")
print("auction tests passed")
