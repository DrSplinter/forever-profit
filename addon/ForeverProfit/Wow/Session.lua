local _, namespace = ...
local Capture, Snapshot = namespace.Capture, namespace.Snapshot
local observations = {}
local merchantOpen, tradeOpen
local merchantItems, recipeItems = {}, {}

local function close(channel)
    for _, observation in pairs(observations[channel] or {}) do
        observation.closed = true
    end
end

local function refresh()
    local now = math.floor(GetTime())
    local inventory, items = Capture.inventory(_G, now)
    observations.inventory = inventory
    if merchantOpen then
        observations.buys, merchantItems = Capture.merchant(_G, now)
    end
    if tradeOpen then
        observations.recipes, recipeItems = Capture.recipes(_G, now)
    end
    for id in pairs(merchantItems) do items[id] = true end
    for id in pairs(recipeItems) do items[id] = true end
    observations.sells = Capture.prices(_G, now, items)
    return Snapshot.build(observations, now, 60, 100)
end

namespace.captureSnapshot = refresh

-- The standalone loader can load the exact TOC without a game event loop.
if not CreateFrame then return end
local frame = CreateFrame("Frame")
for _, event in ipairs({
    "MERCHANT_SHOW", "MERCHANT_UPDATE", "MERCHANT_CLOSED",
    "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_CLOSE",
}) do
    frame:RegisterEvent(event)
end
frame:SetScript("OnEvent", function(_, event)
    if event == "MERCHANT_CLOSED" then
        merchantOpen = false
        close("buys")
    elseif event == "TRADE_SKILL_CLOSE" then
        tradeOpen = false
    elseif event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
        merchantOpen = event == "MERCHANT_SHOW" or merchantOpen
    elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" then
        tradeOpen = event == "TRADE_SKILL_SHOW" or tradeOpen
    end
    if merchantOpen or tradeOpen then refresh() end
end)
