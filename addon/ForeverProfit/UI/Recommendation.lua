local _, namespace = ...
local Planner = namespace.Planner
local frame

local function label(snapshot, id)
    local action = snapshot.catalog[id]
    local verb, item, count
    if id:match("^sell:") then
        verb = "Sell"
        item, count = next(action.input)
    else
        verb = id:match("^buy:") and "Buy" or "Craft"
        item, count = next(action.output)
    end
    local itemID = tonumber(item:match("^item:(%d+)$"))
    local name = C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(itemID)
    local description = string.format("%s %.0f x %s", verb, count, name or item)
    local recipe = snapshot.recipeLimits[id]
    if recipe then
        if recipe.conservativeSingleCraft then
            description = description .. " (one-craft snapshot assumption)"
        elseif recipe.reportedCharges then
            description = description .. string.format(" (%.0f reported charges)", recipe.reportedCharges)
        end
        if recipe.snapshotCapApplied then
            description = description .. string.format(" (snapshot cap %.0f)", action.limit)
        end
    end
    return description
end

local function displayCoverage(snapshot)
    local counts = {}
    for _, channel in ipairs({ "inventory", "buys", "recipes", "sells" }) do
        local status = { known = 0, unknown = 0, stale = 0 }
        for _, observation in pairs(snapshot.observations[channel]) do
            status[observation.status] = status[observation.status] + 1
        end
        counts[#counts + 1] = string.format("%s %d/%d/%d",
            channel, status.known, status.unknown, status.stale)
    end
    print("ForeverProfit | Known/unknown/stale | " .. table.concat(counts, " | "))
    local assumed, capped = 0, 0
    for _, recipe in pairs(snapshot.recipeLimits) do
        if recipe.conservativeSingleCraft then assumed = assumed + 1 end
        if recipe.snapshotCapApplied then capped = capped + 1 end
    end
    print(string.format("ForeverProfit | One-craft assumptions %d | Capped recipes %d |"
        .. " Snapshot cap %.0f for recipes, unlimited buys and sales",
        assumed, capped, snapshot.executionCap))
    print("ForeverProfit | Uses current merchant offers and filtered recipes."
        .. " Refresh the plan if inventory, prices or windows change before acting.")
end

local function display(snapshot, result)
    displayCoverage(snapshot)
    if result.status == "invalid" then
        print("ForeverProfit planner unavailable (" .. result.diagnostics.reason .. ")")
        return
    end
    local status = result.status == "optimal" and "Optimal among valued plans in this snapshot"
        or "Best valued plan found (" .. result.diagnostics.reason .. ")"
    print(string.format("ForeverProfit | %s | profit %+.0f copper | cash %+.0f copper",
        status, result.profit, result.cashChange))
    if not result.diagnostics.pricesComplete then
        print(string.format("ForeverProfit | Unknown item prices %d",
            #result.diagnostics.missingPrices))
    end
    if #result.plan == 0 then print("ForeverProfit | No actions recommended") end
    local index = 1
    while index <= #result.plan do
        local id = result.plan[index]
        local count = 1
        while result.plan[index + count] == id do count = count + 1 end
        print(string.format("%d. %s%s", index, label(snapshot, id),
            count > 1 and string.format(" (repeat %d times total)", count) or ""))
        index = index + count
    end
end

function namespace.recommend()
    local snapshot = namespace.captureSnapshot()
    local search, result = Planner.start(snapshot, snapshot.prices, {},
        { maxAttempts = 4096, maxDepth = 12 })
    frame = frame or CreateFrame("Frame")
    if not search then
        frame:SetScript("OnUpdate", nil)
        display(snapshot, result)
        return
    end
    print("ForeverProfit | Searching current snapshot...")
    frame:SetScript("OnUpdate", function(self)
        search, result = Planner.advance(search, 48)
        if not search then
            self:SetScript("OnUpdate", nil)
            display(snapshot, result)
        end
    end)
end
