local loadAddon = dofile("tests/load_addon.lua")
local namespace = loadAddon({ SlashCmdList = {}, next = next })
local Capture, Snapshot = namespace.Capture, namespace.Snapshot
local Resources, Plans = namespace.Resources, namespace.Plans
local herb, potion, junk = Resources.item(11), Resources.item(22), Resources.item(33)

local api = {
    NUM_BAG_SLOTS = 1,
    GetMoney = function() return 50 end,
    C_Container = {
        GetContainerNumSlots = function(bag) return ({ [0] = 4, [2] = 1 })[bag] or 0 end,
        GetContainerItemInfo = function(bag, slot)
            if bag == 2 then return { itemID = 33, stackCount = 3 } end
            if slot == 1 then return { itemID = 11, stackCount = 1 } end
            if slot == 2 then return { itemID = 11, stackCount = 2 } end
            if slot == 4 then return { itemID = 33, stackCount = 1 } end
        end,
    },
    UnitGUID = function(token) assert(token == "npc"); return "fixture" end,
    GetMerchantNumItems = function() return 6 end,
    GetMerchantItemLink = function(index)
        return "item:" .. ({ 11, 44, 55, 66, 77, 77 })[index]
    end,
    C_MerchantFrame = {
        GetItemInfo = function(index)
            return {
                price = index == 4 and 0 or 10,
                stackCount = index <= 2 and 5 or 1,
                numAvailable = ({ -1, 7, 0, 3, 1, 1 })[index],
                hasExtendedCost = false,
                isPurchasable = index ~= 3,
            }
        end,
    },
    C_Item = {
        GetItemInfo = function(id)
            local values = { [22] = 20, [33] = 0 }
            return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, values[id]
        end,
    },
    C_Spell = { GetSpellInfo = function() return { castTime = 1500.2 } end },
    Enum = { TradeskillRecipeType = { Item = 0 }, CraftingReagentType = { Basic = 0 }, BagIndex = { ReagentBag = 2 } },
    C_TradeSkillUI = {
        GetFilteredRecipeIDs = function() return { 100, 101, 102, 103, 104 } end,
        GetRecipeInfo = function(id)
            return { learned = id ~= 104, disabled = false, supportsQualities = false }
        end,
        GetRecipeSchematic = function(id, recraft)
            assert(recraft == false)
            return {
                recipeType = 0, isRecraft = false, quantityMin = 2,
                quantityMax = id == 102 and 3 or 2, outputItemID = 22,
                reagentSlotSchematics = {
                    { reagentType = 0, required = true, reagents = { { itemID = 11 } },
                        quantityRequired = 1, variableQuantities = {} },
                    { reagentType = 0, required = true, reagents = { { itemID = 11 } },
                        quantityRequired = 2, variableQuantities = {} },
                },
            }
        end,
        GetRecipeCooldown = function(id)
            if id == 101 then return 60, false, 0 end
            if id == 103 then return 60, false, 2 end
        end,
        GetRecipeRequirements = function() return {} end,
        IsTradeSkillLinked = function() return false end,
        IsTradeSkillGuild = function() return false end,
        IsTradeSkillGuildMember = function() return false end,
        IsNPCCrafting = function() return false end,
    },
}

local inventory, bagItems = Capture.inventory(api, 100)
local buys = Capture.merchant(api, 100)
local recipes, recipeItems = Capture.recipes(api, 100)
for id in pairs(recipeItems) do bagItems[id] = true end
local sells = Capture.prices(api, 100, bagItems)
local observations = { inventory = inventory, buys = buys, recipes = recipes, sells = sells }
local snapshot = Snapshot.build(observations, 160, 60, 8)
local catalog = snapshot.catalog
assert(snapshot.inventory.money == 50 and snapshot.inventory[herb] == 3)
assert(snapshot.inventory[junk] == 4)
assert(catalog["buy:merchant:fixture:1"].output[herb] == 5)
assert(catalog["buy:merchant:fixture:1"].input.money == 10)
assert(catalog["buy:merchant:fixture:1"].limit == 8)
assert(snapshot.observations.buys["merchant:fixture:2"].value.reportedStock == 7)
assert(snapshot.observations.buys["merchant:fixture:2"].status == "unknown")
assert(catalog["buy:merchant:fixture:3"].limit == 0)
assert(catalog["buy:merchant:fixture:4"].input.money == nil)
assert(catalog["buy:merchant:fixture:5"] == nil and catalog["buy:merchant:fixture:6"] == nil)
assert(snapshot.prices[herb] == nil and snapshot.observations.sells[herb].status == "unknown")
assert(snapshot.prices[junk] == 0 and snapshot.observations.sells[junk].status == "known")
assert(catalog["sell:" .. junk] == nil)
assert(catalog["craft:100"].duration == 1501 and catalog["craft:100"].limit == 1)
assert(catalog["craft:101"] == nil and catalog["craft:102"] == nil and recipes["104"] == nil)
assert(catalog["craft:103"].limit == 2)
assert(snapshot.recipeLimits["craft:100"].conservativeSingleCraft)
assert(snapshot.recipeLimits["craft:100"].reportedCharges == nil)
assert(snapshot.recipeLimits["craft:103"].reportedCharges == 2)
assert(snapshot.recipeLimits["craft:103"].reportedCooldown == 60)
assert(snapshot.recipeLimits["craft:103"].reportedDaily == false)
assert(not snapshot.recipeLimits["craft:103"].conservativeSingleCraft)
local capped = Snapshot.build(observations, 160, 60, 1)
assert(capped.recipeLimits["craft:103"].snapshotCapApplied)
assert(capped.recipeLimits["craft:103"].reportedCharges == 2)
assert(capped.catalog["craft:103"].limit == 1)
local state = Plans.state(catalog, snapshot.inventory, snapshot.sharedRemaining)
local final = assert(Plans.evaluate(catalog, state, {
    "buy:merchant:fixture:1", "craft:100", "sell:" .. potion,
}))
assert(final.inventory.money == 60 and final.inventory[herb] == 5 and final.inventory[potion] == 1)
assert(snapshot.observations.recipes["100"].source == "profession:filtered-list")
assert(snapshot.observations.recipes["100"].at == 100 and recipes["100"].status == nil)

local stale = Snapshot.build(observations, 161, 60, 8)
assert(stale.inventory == nil and next(stale.catalog) == nil and next(stale.prices) == nil)
assert(stale.observations.sells[junk].status == "stale" and stale.observations.sells[junk].value.price == 0)
buys["merchant:fixture:1"].closed = true
local closed = Snapshot.build(observations, 100, 60, 8)
assert(closed.observations.buys["merchant:fixture:1"].status == "stale")
assert(closed.catalog["buy:merchant:fixture:1"] == nil)
assert(Snapshot.build(observations, 99, 60, 8).inventory == nil)

inventory.player.value.stacks[1].count = Resources.maxInteger
assert(Snapshot.build(observations, 100, 60, 8).inventory == nil)
local missing = Capture.inventory({}, 100)
assert(Snapshot.build({ inventory = missing }, 100, 60, 8).observations.inventory.unavailable.status == "unknown")

local trade = api.C_TradeSkillUI
local getSchematic = trade.GetRecipeSchematic
trade.GetFilteredRecipeIDs = function() return { 100 } end
local function assertRejectedRecipe(change, expectedReason)
    trade.GetRecipeSchematic = function(id, recraft)
        local schematic = getSchematic(id, recraft)
        change(schematic, schematic.reagentSlotSchematics)
        return schematic
    end
    local captured, items = Capture.recipes(api, 100)
    local rejected = Snapshot.build({ recipes = captured }, 100, 60, 8)
    local row = rejected.observations.recipes["100"] or rejected.observations.recipes.unavailable
    assert(row.status == "unknown" and row.reason == expectedReason)
    assert(next(rejected.catalog) == nil and next(items) == nil)
end

local invalidRecipe = "recipe_unavailable_or_unsupported"
assertRejectedRecipe(function(_, slots) slots[1] = nil end, invalidRecipe)
assertRejectedRecipe(function(_, slots) slots[3], slots[2] = slots[2], nil end, invalidRecipe)
assertRejectedRecipe(function(_, slots) slots[1].reagents[3] = { itemID = 33 } end, invalidRecipe)
assertRejectedRecipe(function(_, slots) slots[1].reagents[2] = { itemID = 33 } end, invalidRecipe)
assertRejectedRecipe(function(_, slots) slots[1].reagents[1].itemID = nil end, invalidRecipe)
assertRejectedRecipe(function(_, slots) slots[1].quantityRequired = nil end, invalidRecipe)
assertRejectedRecipe(function(_, slots) slots[1].variableQuantities = nil end, invalidRecipe)
assertRejectedRecipe(function(schematic) schematic.quantityMin, schematic.quantityMax = nil, nil end, invalidRecipe)
assertRejectedRecipe(function(schematic) schematic.outputItemID = nil end, invalidRecipe)
api.Enum.CraftingReagentType.Basic = nil
assertRejectedRecipe(function(_, slots) slots[1].reagentType = nil end, "recipe_api_unavailable")
api.Enum.CraftingReagentType.Basic = 0
api.Enum.TradeskillRecipeType.Item = nil
assertRejectedRecipe(function(schematic) schematic.recipeType = nil end, "recipe_api_unavailable")
api.Enum.TradeskillRecipeType.Item = 0

local function observation(value, at)
    return { value = value, at = at or 100, source = "regression" }
end

local inventoryRow = observation({ money = 50, stacks = {} })
local otherInventory = observation({ money = 0, stacks = {} })
local priceRow = observation({ item = 22, price = 20 })
local otherPrice = observation({ item = 22, price = 0 })
for _, aliasFirst in ipairs({ false, true }) do
    local inventoryRows, priceRows = {}, {}
    if aliasFirst then
        inventoryRows.alias, priceRows.alias = otherInventory, otherPrice
    end
    inventoryRows.player, priceRows[potion] = inventoryRow, priceRow
    if not aliasFirst then
        inventoryRows.alias, priceRows.alias = otherInventory, otherPrice
    end
    priceRows[junk] = observation({ item = 33, price = 8 })
    local conflict = Snapshot.build({ inventory = inventoryRows, sells = priceRows }, 100, 60, 8)
    assert(conflict.inventory == nil and conflict.prices[potion] == nil)
    assert(conflict.catalog["sell:" .. potion] == nil and conflict.catalog["sell:" .. junk])
    for _, row in pairs(conflict.observations.inventory) do
        assert(row.status == "unknown" and row.reason == "conflicting_observations")
    end
    assert(conflict.observations.sells[potion].reason == "conflicting_observations")
    assert(conflict.observations.sells.alias.reason == "conflicting_observations")
end
local canonical = Snapshot.build({
    inventory = { player = inventoryRow, alias = observation(otherInventory.value, 39) },
    sells = { [potion] = priceRow, alias = observation(otherPrice.value, 39) },
}, 100, 60, 8)
assert(canonical.inventory.money == 50 and canonical.prices[potion] == 20)
assert(canonical.observations.inventory.alias.status == "stale")
assert(canonical.observations.sells.alias.status == "stale")
local aliases = Snapshot.build({ inventory = { alias = inventoryRow }, sells = { alias = priceRow } }, 100, 60, 8)
assert(aliases.inventory == nil and next(aliases.prices) == nil and next(aliases.catalog) == nil)
assert(aliases.observations.inventory.alias.reason == "noncanonical_observation_id")
assert(aliases.observations.sells.alias.reason == "noncanonical_observation_id")
print("ForeverProfit snapshot tests passed (" .. _VERSION .. ")")
