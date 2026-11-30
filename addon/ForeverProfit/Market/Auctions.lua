local _, namespace = ...
local Auctions = {}
namespace.Auctions = Auctions

local maxInteger = 9007199254740991
local historyLimit, rowLimit = 4, 100000

function Auctions.isInteger(value, minimum)
    return type(value) == "number" and value >= minimum and value <= maxInteger
        and value == math.floor(value)
end

local integer = Auctions.isInteger

local function nonempty(value)
    return type(value) == "string" and value ~= ""
end

local rejectionReasons = {
    missing_status = true, inactive_listing = true, invalid_item_id = true,
    missing_item_link = true, unsupported_item_link = true, item_id_mismatch = true,
    invalid_quantity = true, invalid_buyout = true, invalid_minimum_bid = true,
    invalid_current_bid = true, unknown_purchase_kind = true, fractional_unit_price = true,
}

function Auctions.rejectionCounts(rejections)
    local counts = {}
    for _, reason in pairs(rejections) do counts[reason] = (counts[reason] or 0) + 1 end
    return counts
end

-- Use the complete observed item payload. Its fields can distinguish items
-- with the same base ID, and fungibility across different payloads is unknown.
local function identity(itemID, variant)
    if not integer(itemID, 1) then return nil, "invalid_item_id" end
    if variant == nil or variant == "" then return nil, "missing_item_link" end
    local id, suffix
    if type(variant) == "string" then id, suffix = variant:match("^item:(%d+)([^|%c]*)$") end
    if not id or (suffix ~= "" and not suffix:match("^:[%d:%-]*$")) then
        return nil, "unsupported_item_link"
    end
    if id ~= string.format("%.0f", itemID) then return nil, "item_id_mismatch" end
    return variant
end

local function listingError(row)
    if type(row) ~= "table" then return "invalid_item_id" end
    local key, reason = identity(row.itemID, row.variant)
    if not key then return reason end
    if not integer(row.quantity, 1) then return "invalid_quantity" end
    if not integer(row.buyout, 0) then return "invalid_buyout" end
    if not integer(row.minBid, 0) then return "invalid_minimum_bid" end
    if not integer(row.bid, 0) then return "invalid_current_bid" end
    if row.kind ~= "lot" and row.kind ~= "commodity" then return "unknown_purchase_kind" end
    if row.kind == "commodity" and row.buyout % row.quantity ~= 0 then
        return "fractional_unit_price"
    end
end

function Auctions.normalizeListing(row)
    local reason = listingError(row)
    if reason then return nil, reason end
    return {
        itemID = row.itemID, variant = row.variant, quantity = row.quantity,
        buyout = row.buyout, minBid = row.minBid, bid = row.bid, kind = row.kind,
    }
end

function Auctions.validScope(scope)
    return type(scope) == "table" and nonempty(scope.character) and nonempty(scope.venue)
        and nonempty(scope.auctioneer) and nonempty(scope.zone) and nonempty(scope.location)
end

local function sameScope(left, right)
    return left and left.character == right.character and left.venue == right.venue
        and left.auctioneer == right.auctioneer
        and left.zone == right.zone and left.location == right.location
end

local interrupted = {
    house_closed = true, logout = true, read_timeout = true, response_timeout = true,
    row_limit = true, rejected_rows = true, invalid_result_count = true,
    results_replaced = true, other_replication_request = true, venue_changed = true,
    invalid_response_time = true,
}
local invalidated = {
    invalid_result_count = true, results_replaced = true,
    other_replication_request = true, venue_changed = true, invalid_response_time = true,
}

function Auctions.scanState(scan)
    local coverage = "unknown"
    if scan.expected ~= nil then
        coverage = scan.read == scan.expected and scan.skipped == 0 and "complete" or "partial"
    end
    return coverage, invalidated[scan.reason] and "invalidated" or "unknown"
end

local function validScan(scan, id)
    if not integer(id, 1) or type(scan) ~= "table" or scan.id ~= id
        or scan.source ~= "auction_replication" or not nonempty(scan.build)
        or (scan.scope ~= nil and not Auctions.validScope(scan.scope))
        or (scan.location ~= nil and not nonempty(scan.location))
        or (scan.scope ~= nil and scan.scope.location ~= scan.location)
        or not integer(scan.requestedAt, 0) or not integer(scan.read, 0) or scan.read > rowLimit
        or not integer(scan.accepted, 0) or not integer(scan.skipped, 0)
        or scan.skipped > scan.read or scan.accepted ~= scan.read - scan.skipped
        or type(scan.lots) ~= "table" or type(scan.rejections) ~= "table"
        or (scan.reason ~= nil and not interrupted[scan.reason]) then
        return false
    end
    if scan.expected == nil then
        if scan.observedAt ~= nil or scan.read ~= 0 then return false end
    elseif not integer(scan.expected, 0) or scan.read > scan.expected
        or not integer(scan.observedAt, scan.requestedAt) then
        return false
    end
    local coverage, consistency = Auctions.scanState(scan)
    if scan.coverage ~= coverage or scan.consistency ~= consistency
        or (scan.reason == nil and coverage ~= "complete")
        or (scan.reason == "response_timeout" and scan.expected ~= nil)
        or (scan.reason == "invalid_response_time" and scan.expected ~= nil)
        or (scan.reason == "read_timeout" and scan.expected == nil)
        or (scan.reason == "row_limit" and (not scan.expected or scan.expected <= rowLimit or scan.read ~= rowLimit))
        or (scan.reason == "rejected_rows" and (scan.read ~= scan.expected or scan.skipped == 0)) then
        return false
    end
    local accepted, skipped = 0, 0
    for index, listing in pairs(scan.lots) do
        if not integer(index, 0) or index >= scan.read or listingError(listing) then
            return false
        end
        accepted = accepted + 1
    end
    for index, reason in pairs(scan.rejections) do
        if not integer(index, 0) or index >= scan.read or scan.lots[index]
            or not rejectionReasons[reason] then
            return false
        end
        skipped = skipped + 1
    end
    return accepted == scan.accepted and skipped == scan.skipped
end

function Auctions.openHistory(saved)
    if saved == nil then return { version = 2, scans = {}, nextScanID = 1 } end
    if type(saved) ~= "table" or saved.version ~= 2 or type(saved.scans) ~= "table"
        or not integer(saved.nextScanID, 1) then
        return nil
    end
    local count = 0
    for index in pairs(saved.scans) do
        if not integer(index, 1) or index > historyLimit then return nil end
        count = count + 1
    end
    if count ~= math.min(historyLimit, saved.nextScanID - 1) then return nil end
    for i = 1, count do
        if not validScan(saved.scans[i], saved.nextScanID - count + i - 1) then return nil end
    end
    return saved
end

-- The adapter owns a new scan until it records it. Saved data is validated
-- separately, on load, before it is available to readers.
function Auctions.record(history, scan)
    if scan.id ~= history.nextScanID or scan.id >= maxInteger then return history end
    local scans = {}
    for i = math.max(1, #history.scans - historyLimit + 2), #history.scans do
        scans[#scans + 1] = history.scans[i]
    end
    scans[#scans + 1] = scan
    return { version = 2, scans = scans, nextScanID = scan.id + 1 }
end

function Auctions.selectScan(history, scope, now, maxAge)
    if not Auctions.validScope(scope) then return nil, "unknown_scope" end
    if not integer(now, 0) or not integer(maxAge, 0) then return nil, "invalid_time" end
    for i = #history.scans, 1, -1 do
        local scan = history.scans[i]
        if sameScope(scan.scope, scope) then
            if scan.consistency == "invalidated" then return nil, "invalidated", scan end
            if scan.observedAt == nil then return nil, "unknown", scan end
            local age = now - scan.observedAt
            if age < 0 or age > maxAge then return nil, "stale", scan end
            return scan, scan.coverage, scan
        end
    end
    return nil, "unknown"
end

-- Returns price observations only. No scan in this schema certifies executable supply.
function Auctions.observations(history, scope, variant, now, maxAge)
    if not Auctions.validScope(scope) then return nil, "unknown_scope" end
    local id = nonempty(variant) and tonumber(variant:match("^item:(%d+)"))
    if not identity(id, variant) then return nil, "unknown_identity" end
    local current, status, scan = Auctions.selectScan(history, scope, now, maxAge)
    if not current then return nil, status, scan end
    local offers = {}
    for index, lot in pairs(current.lots) do
        if lot.variant == variant and lot.buyout > 0 then offers[index] = lot end
    end
    return offers, status, scan
end

function Auctions.tiers(offers)
    local tiers = {}
    for _, lot in pairs(offers) do
        local reason = listingError(lot)
        if reason then return nil, reason end
        if lot.buyout == 0 then return nil, "bid_only" end
        local key = lot.variant
        local itemTiers = tiers[key] or {}
        tiers[key] = itemTiers
        if lot.kind == "commodity" then
            local price = lot.buyout / lot.quantity
            local tierKey = string.format("commodity:%.0f", price)
            local tier = itemTiers[tierKey] or { kind = "commodity", unitPrice = price, quantity = 0 }
            if lot.quantity > maxInteger - tier.quantity then return nil, "quantity_overflow" end
            tier.quantity = tier.quantity + lot.quantity
            itemTiers[tierKey] = tier
        else
            local tierKey = string.format("lot:%.0f:%.0f", lot.buyout, lot.quantity)
            local tier = itemTiers[tierKey] or { kind = "lot", lotPrice = lot.buyout, lotQuantity = lot.quantity, lots = 0 }
            tier.lots = tier.lots + 1
            itemTiers[tierKey] = tier
        end
    end
    return tiers
end
