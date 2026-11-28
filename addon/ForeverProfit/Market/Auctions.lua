local _, namespace = ...
local Auctions = {}
namespace.Auctions = Auctions

function Auctions.isInteger(value, minimum)
    return type(value) == "number" and value >= minimum and value <= 9007199254740991
        and value == math.floor(value)
end

function Auctions.normalizeListing(row)
    local integer = Auctions.isInteger
    if not integer(row.itemID, 1) or not integer(row.quantity, 1)
        or not integer(row.buyout, 0) or not integer(row.minBid, 0)
        or not integer(row.bid, 0) or (row.kind ~= "lot" and row.kind ~= "commodity")
        or (row.kind == "commodity" and row.buyout % row.quantity ~= 0) then
        return nil
    end
    return {
        itemID = row.itemID, variant = row.variant, quantity = row.quantity,
        buyout = row.buyout, minBid = row.minBid, bid = row.bid, kind = row.kind,
    }
end

function Auctions.openHistory(saved)
    if saved == nil then return { version = 1, scans = {}, nextScanID = 1 } end
    if type(saved) ~= "table" or saved.version ~= 1 or type(saved.scans) ~= "table"
        or not Auctions.isInteger(saved.nextScanID, 1) or #saved.scans > 4 then
        return nil
    end
    for i = 1, #saved.scans do
        local scan = saved.scans[i]
        if type(scan) ~= "table" or type(scan.market) ~= "string" or type(scan.lots) ~= "table"
            or scan.id ~= saved.nextScanID - #saved.scans + i - 1
            or not Auctions.isInteger(scan.requestedAt, 0) or not Auctions.isInteger(scan.accepted, 0)
            or (scan.observedAt ~= nil and not Auctions.isInteger(scan.observedAt, 0))
            or (scan.status ~= "complete" and scan.status ~= "partial") then
            return nil
        end
    end
    return saved
end

function Auctions.record(history, scan)
    if scan.id ~= history.nextScanID or scan.id >= 9007199254740991 then return history end
    local scans = {}
    for i = math.max(1, #history.scans - 2), #history.scans do
        scans[#scans + 1] = history.scans[i]
    end
    scans[#scans + 1] = scan
    return { version = 1, scans = scans, nextScanID = scan.id + 1 }
end

function Auctions.offers(history, market, itemID, now, maxAge)
    for i = #history.scans, 1, -1 do
        local scan = history.scans[i]
        if scan.market == market then
            if scan.observedAt == nil then return nil, scan.status, scan end
            local age = now - scan.observedAt
            if age < 0 or age > maxAge then return nil, "stale", scan end
            local offers = {}
            for index, lot in pairs(scan.lots) do
                if type(lot) == "table" and lot.itemID == itemID and Auctions.isInteger(lot.buyout, 1)
                    and Auctions.isInteger(lot.quantity, 1) and (lot.kind == "lot"
                        or (lot.kind == "commodity" and lot.buyout % lot.quantity == 0)) then
                    offers[index] = lot
                end
            end
            return offers, scan.status, scan
        end
    end
    return nil, "unknown"
end

function Auctions.tiers(offers)
    local tiers = {}
    for _, lot in pairs(offers) do
        if lot.kind == "commodity" then
            local price = lot.buyout / lot.quantity
            local key = string.format("commodity:%.0f", price)
            local tier = tiers[key] or { kind = "commodity", unitPrice = price, quantity = 0 }
            if lot.quantity > 9007199254740991 - tier.quantity then return nil, "quantity_overflow" end
            tier.quantity = tier.quantity + lot.quantity
            tiers[key] = tier
        else
            local key = string.format("lot:%.0f:%.0f", lot.buyout, lot.quantity)
            local tier = tiers[key] or { kind = "lot", lotPrice = lot.buyout, lotQuantity = lot.quantity, lots = 0 }
            tier.lots = tier.lots + 1
            tiers[key] = tier
        end
    end
    return tiers
end
