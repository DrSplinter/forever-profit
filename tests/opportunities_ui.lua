local controls, edits = {}, {}

local function control()
    local widget = { text = "", scripts = {} }
    for _, method in ipairs({
        "SetPoint", "SetWidth", "SetHeight", "SetSize", "SetFrameStrata",
        "SetJustifyH", "EnableMouse", "SetMovable", "RegisterForDrag",
        "StartMoving", "StopMovingOrSizing", "SetBackdrop", "SetBackdropColor",
        "SetAutoFocus", "SetMaxLetters", "ClearFocus", "SetScrollChild",
        "SetVerticalScroll", "RegisterEvent",
    }) do
        widget[method] = function() end
    end
    function widget:SetScript(event, listener) self.scripts[event] = listener end
    function widget:SetText(value) self.text = value end
    function widget:GetText() return self.text end
    function widget:GetStringHeight() return 200 end
    function widget:SetShown(shown) self.shown = shown end
    function widget:Show() self:SetShown(true) end
    function widget:Hide() self:SetShown(false) end
    function widget:CreateFontString() return control() end
    controls[#controls + 1] = widget
    return widget
end

local namespace, environment = dofile("tests/load_addon.lua")({
    SlashCmdList = {},
    CreateFrame = function(kind)
        local widget = control()
        if kind == "EditBox" then edits[#edits + 1] = widget end
        return widget
    end,
    C_Item = { GetItemInfo = function(id)
        return id == 100 and "Moonglow Vest" or "Leather", "|Hitem:" .. id .. ":0|h[Item]|h"
    end },
})
local vest, leather = "item:100", "item:101"
local inventory = { money = 100, [leather] = 2 }
local leatherPrice = 22
namespace.captureSnapshot = function()
    return {
        catalog = { ["craft:1"] = {
            id = "craft:1", output = { [vest] = 1 }, input = { [leather] = 2 }, limit = 1,
        } },
        recipeLimits = { ["craft:1"] = {} },
        inventory = inventory,
        prices = { [leather] = 20 },
    }
end
namespace.opportunityMarket = function(variants, maxAge)
    assert(variants[vest .. ":0"] and variants[leather .. ":0"] and maxAge == 1800)
    return {
        [vest .. ":0"] = {
            status = "current", indicativePrice = 100, observedQuantity = 9,
            age = 50, coverage = "partial", source = "auction_replication", market = "test",
        },
        [leather .. ":0"] = {
            status = "current", indicativePrice = leatherPrice, age = 50,
            source = "auction_replication", market = "test",
            tiers = { { kind = "lot", lotQuantity = 3, lotPrice = 66, lots = 1 } },
        },
    }, "Test auctioneer", "partial"
end

local function find(fragment)
    for _, widget in ipairs(controls) do
        if widget.text:find(fragment, 1, true) then return widget end
    end
    error("Missing UI text: " .. fragment)
end

environment.SlashCmdList.FOREVERPROFIT("opportunities")
assert(find("Market: Test auctioneer (partial)"))
local row = find("Moonglow Vest  |")
row.scripts.OnClick()
assert(find("Suggested additional crafts: 0"))
edits[1]:SetText("500")
edits[2]:SetText("5")
find("Apply assumptions").scripts.OnClick()
edits[3]:SetText("120")
edits[3].scripts.OnEnterPressed(edits[3])
assert(find("Target per unit: 1s 20c (entered)"))
assert(find("Profit versus best material sale: 74c"))
assert(find("Suggested additional crafts: 1"))
edits[4]:SetText("20")
edits[4].scripts.OnEnterPressed(edits[4])
assert(find("Selected crafts: 20"))
assert(find("Leather  40 / 2 / 38"))
assert(find("Hypothetical:"))
assert(find("Suggested additional crafts: 1"))
find("All recipes").scripts.OnClick()
assert(find("Positive profit") and row.shown)
find("Sort by Profit / unit").scripts.OnClick()
assert(find("Sort by ROI"))

edits[4]:SetText("1")
leatherPrice = 64
find("Refresh").scripts.OnClick()
assert(find("Vendor-only profit scenario: 74c"))
assert(find("Net AH estimate: 1s 20c"))
assert(find("Profit versus best material sale: -6c"))
assert(find("Suggested additional crafts: 0"))
inventory = { money = 100 }
find("Refresh").scripts.OnClick()
assert(find("Leather  2 / 0 / 2  | acquisition 66c (indicative AH)"))
assert(find("Profit versus best material sale: 48c"))
assert(find("Craft 1 → 1 units  |  Stock 0  |  Demand unknown"))
inventory[vest] = 20
find("Refresh").scripts.OnClick()
assert(find("Craft 0 → 0 units  |  Stock 20  |  Demand unknown"))

print("opportunities UI tests passed")
