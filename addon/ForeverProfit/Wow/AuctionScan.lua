local addonName, namespace = ...
if not CreateFrame then return end

local Auctions = namespace.Auctions
local frame = CreateFrame("Frame")
local api = C_AuctionHouse
local history, scan, deadline, open
local missing, retryIndex, retryAt, ownRequest
local purchaseKinds
local maxRows, rowsPerFrame = 100000, 100
local cooldown = 15 * 60
local lastRequest
local supported = api and type(api.ReplicateItems) == "function"
    and type(api.GetNumReplicateItems) == "function"
    and type(api.GetReplicateItemInfo) == "function"
    and type(api.GetReplicateItemLink) == "function"
    and type(api.MakeItemKey) == "function"
    and type(api.GetItemKeyInfo) == "function"

local function venueScope()
    local scope = {
        character = UnitGUID("player"),
        auctioneer = UnitGUID("npc"),
        venue = UnitName("npc"),
        zone = GetZoneText(),
        location = GetMinimapZoneText(),
    }
    if Auctions.validScope(scope) then return scope end
end

local function showRejections(scan)
    local lines = {}
    for reason, count in pairs(Auctions.rejectionCounts(scan.rejections)) do
        lines[#lines + 1] = reason .. "=" .. count
    end
    table.sort(lines)
    if #lines > 0 then print("ForeverProfit auction rejected | " .. table.concat(lines, " | ")) end
end

local function finish(reason)
    if not scan then return end
    frame:SetScript("OnUpdate", nil)
    scan.reason = reason or nil
    scan.coverage, scan.consistency = Auctions.scanState(scan)
    history = Auctions.record(history, scan)
    ForeverProfitAuctionHistoryV2 = history
    print(string.format("ForeverProfit auction | coverage=%s | consistency=%s | listings=%d | read=%d/%s | skipped=%d%s",
        scan.coverage, scan.consistency, scan.accepted, scan.read, tostring(scan.expected), scan.skipped,
        reason and (" | " .. reason) or ""))
    showRejections(scan)
    scan = nil
    missing, retryIndex, retryAt, purchaseKinds = nil, nil, nil, nil
end

local function purchaseKind(itemID)
    if purchaseKinds[itemID] then return purchaseKinds[itemID] end
    local info = api.GetItemKeyInfo(api.MakeItemKey(itemID))
    if not info or type(info.isCommodity) ~= "boolean" then return nil end
    local kind = info.isCommodity and "commodity" or "lot"
    purchaseKinds[itemID] = kind
    return kind
end

local function readLot(index)
    local _, _, quantity, _, _, _, _, minBid, _, buyout, bid, _, _, _, _,
        status, itemID = api.GetReplicateItemInfo(index)
    if status == nil then return nil, "missing_status" end
    if status ~= 0 then return nil, "inactive_listing" end
    local link = api.GetReplicateItemLink(index)
    local variant = link
    if type(link) == "string" and link ~= "" then
        variant = link:match("|H([^|]+)|h") or false
    end
    return Auctions.normalizeListing({
        itemID = itemID, variant = variant,
        quantity = quantity, minBid = minBid, buyout = buyout, bid = bid,
        kind = Auctions.isInteger(itemID, 1) and purchaseKind(itemID) or nil,
    })
end

local function update()
    local now = GetTime()
    if now >= deadline then
        finish(scan.expected and "read_timeout" or "response_timeout")
        return
    end
    if scan.expected == nil then return end
    local current = scan
    local target = math.min(scan.expected, maxRows)
    if scan.read < target then
        for index = scan.read, math.min(target, scan.read + rowsPerFrame) - 1 do
            local lot, reason = readLot(index)
            if scan ~= current then return end
            if lot then
                scan.lots[index] = lot
                scan.accepted = scan.accepted + 1
            else
                missing[#missing + 1] = index
                scan.rejections[index] = reason
                scan.skipped = scan.skipped + 1
            end
            scan.read = index + 1
        end
    end
    if scan.read < target then return end
    if #missing > 0 then
        retryAt = retryAt or now + 2
        if now < retryAt then return end
        for i = retryIndex, math.min(#missing, retryIndex + rowsPerFrame - 1) do
            local index = missing[i]
            local lot, reason = readLot(index)
            if scan ~= current then return end
            scan.rejections[index] = reason
            if lot then
                scan.lots[index] = lot
                scan.accepted = scan.accepted + 1
                scan.skipped = scan.skipped - 1
            end
            retryIndex = i + 1
        end
        if retryIndex <= #missing then return end
    end
    local reason = scan.expected > maxRows and "row_limit"
        or (scan.skipped > 0 and "rejected_rows")
    finish(reason)
end

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGOUT")
if supported then
    frame:RegisterEvent("AUCTION_HOUSE_SHOW")
    frame:RegisterEvent("AUCTION_HOUSE_CLOSED")
    frame:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE")
end
frame:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name == addonName then
        history = Auctions.openHistory(ForeverProfitAuctionHistoryV2)
    elseif event == "AUCTION_HOUSE_SHOW" then
        finish("venue_changed")
        open = true
    elseif event == "AUCTION_HOUSE_CLOSED" then
        open = false
        finish("house_closed")
    elseif event == "PLAYER_LOGOUT" then
        finish("logout")
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" and scan then
        local count = api.GetNumReplicateItems()
        if not Auctions.isInteger(count, 0) then
            finish("invalid_result_count")
            return
        end
        if scan.expected == nil then
            local observedAt = GetServerTime()
            if not Auctions.isInteger(observedAt, scan.requestedAt) then
                finish("invalid_response_time")
                return
            end
            scan.expected = count
            scan.observedAt = observedAt
            deadline = GetTime() + 90
        elseif scan.expected ~= count then
            finish("results_replaced")
        end
    end
end)

if supported and hooksecurefunc then
    hooksecurefunc(api, "ReplicateItems", function()
        if ownRequest then return end
        lastRequest = GetServerTime()
        finish("other_replication_request")
    end)
end

function namespace.scanAuctions()
    if not supported then print("ForeverProfit auction | API unavailable"); return end
    if not history then print("ForeverProfit auction | history schema unavailable"); return end
    if not open then print("ForeverProfit auction | open the auction house first"); return end
    if scan then print("ForeverProfit auction | scan in progress"); return end
    local now = GetServerTime()
    local _, build = GetBuildInfo()
    if not Auctions.isInteger(now, 0) or type(build) ~= "string" or build == "" then
        print("ForeverProfit auction | scan provenance unavailable")
        return
    end
    local latest = history.scans[#history.scans]
    local prior = lastRequest or (latest and latest.requestedAt)
    if prior and now - prior < cooldown then
        print("ForeverProfit auction | wait " .. (cooldown - (now - prior)) .. " seconds")
        return
    end
    if api.IsThrottledMessageSystemReady and not api.IsThrottledMessageSystemReady() then
        print("ForeverProfit auction | client busy; try again later")
        return
    end
    lastRequest = now
    local scope = venueScope()
    local location = scope and scope.location or GetMinimapZoneText()
    scan = {
        id = history.nextScanID, scope = scope, build = build,
        location = type(location) == "string" and location ~= "" and location or nil,
        source = "auction_replication", requestedAt = now,
        read = 0, accepted = 0, skipped = 0, lots = {}, rejections = {},
    }
    deadline = GetTime() + 30
    missing, retryIndex, purchaseKinds = {}, 1, {}
    frame:SetScript("OnUpdate", update)
    ownRequest = true
    api.ReplicateItems()
    ownRequest = false
    print("ForeverProfit auction | scan requested")
end

function namespace.auctionObservations(variant, maxAge, scope)
    if not history then return nil, "unknown" end
    if scope == nil and open then scope = venueScope() end
    return Auctions.observations(history, scope, variant, GetServerTime(), maxAge)
end

function namespace.opportunityMarket(variants, maxAge)
    local latest = history and history.scans[#history.scans]
    local scope = open and venueScope() or nil
    if not open and latest then scope = latest.scope end
    if not history or not scope then return {}, nil, "unknown_scope" end
    local quotes, status = namespace.ItemMarket.localBatch(history, scope, variants, GetServerTime(), maxAge)
    return quotes, scope.venue .. " / " .. scope.location, status
end

function namespace.showAuctionHistory()
    local latest = history and history.scans[#history.scans]
    if not history then print("ForeverProfit auction | history schema unavailable"); return end
    if not latest then print("ForeverProfit auction | no saved venue-scoped scans"); return end
    print(string.format("ForeverProfit auction | saved=%d | coverage=%s | consistency=%s | listings=%d | observed=%s | %s",
        #history.scans, latest.coverage, latest.consistency, latest.accepted, tostring(latest.observedAt),
        latest.location or "unknown location"))
    if latest.scope then print("ForeverProfit auction venue | " .. latest.scope.venue)
    else print("ForeverProfit auction venue | unknown") end
    showRejections(latest)
end
