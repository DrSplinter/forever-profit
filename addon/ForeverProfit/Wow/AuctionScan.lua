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

local function finish(reason)
    if not scan then return end
    frame:SetScript("OnUpdate", nil)
    scan.status = reason and "partial" or "complete"
    scan.reason = reason
    history = Auctions.record(history, scan)
    ForeverProfitAuctionHistory = history
    print(string.format("ForeverProfit auction | %s | listings=%d | read=%d/%s | skipped=%d%s",
        scan.status, scan.accepted, scan.read, tostring(scan.expected), scan.skipped,
        reason and (" | " .. reason) or ""))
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
    local link = api.GetReplicateItemLink(index)
    local variant = type(link) == "string" and link:match("|H(item:[^|]+)|h")
    local lot
    if status == 0 and variant and Auctions.isInteger(itemID, 1)
        and tonumber(variant:match("^item:(%d+)")) == itemID then
        lot = Auctions.normalizeListing({
            itemID = itemID, variant = variant, quantity = quantity,
            minBid = minBid, buyout = buyout, bid = bid,
            kind = purchaseKind(itemID),
        })
    end
    if not lot then return false end
    scan.lots[index] = lot
    scan.accepted = scan.accepted + 1
    return true
end

local function update()
    local now = GetTime()
    if now >= deadline then
        finish(scan.expected and "read_timeout" or "response_timeout")
        return
    end
    if scan.expected == nil then return end
    local target = math.min(scan.expected, maxRows)
    if scan.read < target then
        for index = scan.read, math.min(target, scan.read + rowsPerFrame) - 1 do
            if not readLot(index) then
                missing[#missing + 1] = index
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
            if readLot(missing[i]) then scan.skipped = scan.skipped - 1 end
            retryIndex = i + 1
        end
        if retryIndex <= #missing then return end
    end
    local reason = scan.expected > maxRows and "row_limit"
        or (scan.skipped > 0 and "unavailable_or_unsupported_rows")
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
        history = Auctions.openHistory(ForeverProfitAuctionHistory)
    elseif event == "AUCTION_HOUSE_SHOW" then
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
            scan.expected = count
            scan.observedAt = GetServerTime()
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

local function market()
    local realm = GetRealmName()
    local faction = UnitFactionGroup("player")
    if realm and realm ~= "" and faction then return realm .. "/" .. faction end
    local character = UnitGUID("player")
    if character then return "character/" .. character end
end

function namespace.scanAuctions()
    if not supported then print("ForeverProfit auction | API unavailable"); return end
    if not history then print("ForeverProfit auction | history schema unavailable"); return end
    if not open then print("ForeverProfit auction | open the auction house first"); return end
    if scan then print("ForeverProfit auction | scan in progress"); return end
    local now = GetServerTime()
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
    local scope = market()
    if not scope then print("ForeverProfit auction | market scope unavailable"); return end
    lastRequest = now
    scan = {
        id = history.nextScanID, market = scope, build = select(2, GetBuildInfo()),
        location = GetMinimapZoneText(),
        source = "auction_replication", requestedAt = now,
        read = 0, accepted = 0, skipped = 0, lots = {},
    }
    deadline = GetTime() + 30
    missing, retryIndex, purchaseKinds = {}, 1, {}
    frame:SetScript("OnUpdate", update)
    ownRequest = true
    api.ReplicateItems()
    ownRequest = false
    print("ForeverProfit auction | scan requested")
end

function namespace.auctionOffers(itemID, maxAge)
    if not history then return nil, "unknown" end
    return Auctions.offers(history, market(), itemID, GetServerTime(), maxAge)
end

function namespace.showAuctionHistory()
    local latest = history and history.scans[#history.scans]
    if not latest then print("ForeverProfit auction | no saved scans"); return end
    print(string.format("ForeverProfit auction | saved=%d | last=%s | listings=%d | observed=%s | %s",
        #history.scans, latest.status, latest.accepted, tostring(latest.observedAt),
        latest.location or latest.source or "unknown source"))
end
