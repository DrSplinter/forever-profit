local _, namespace = ...
local Capture = {}
namespace.Capture = Capture

local quantity = namespace.Resources.isQuantity
local function positive(value)
    return quantity(value) and value > 0
end

local function denseLength(rows)
    if type(rows) ~= "table" then return nil end
    local count, last = 0, 0
    for index in pairs(rows) do
        if not positive(index) then return nil end
        count = count + 1
        last = math.max(last, index)
    end
    if count == last then return count end
end

local function itemId(link)
    local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
    return quantity(id) and id > 0 and id or nil
end

local function record(source, at, value, reason)
    return { source = source, at = at, value = value, reason = reason }
end

local function missing(source, at, reason)
    return { unavailable = record(source, at, nil, reason) }
end

function Capture.inventory(api, at)
    local source = "player:bags"
    local bags = api.C_Container
    local lastBag = api.NUM_BAG_SLOTS
    if not bags or not bags.GetContainerNumSlots or not bags.GetContainerItemInfo
        or not api.GetMoney or not quantity(lastBag) then
        return missing(source, at, "inventory_api_unavailable"), {}
    end
    local stacks, items = {}, {}
    local function readBag(bag)
        local slots = bags.GetContainerNumSlots(bag)
        if not quantity(slots) then return false end
        for slot = 1, slots do
            local info = bags.GetContainerItemInfo(bag, slot)
            if info then
                if type(info) ~= "table" or not quantity(info.itemID) or info.itemID == 0
                    or not quantity(info.stackCount) or info.stackCount == 0 then
                    return false
                end
                stacks[#stacks + 1] = { item = info.itemID, count = info.stackCount }
                items[info.itemID] = true
            end
        end
        return true
    end
    for bag = 0, lastBag do
        if not readBag(bag) then return missing(source, at, "bag_unavailable"), {} end
    end
    local bagIndex = api.Enum and api.Enum.BagIndex
    local reagentBag = bagIndex and bagIndex.ReagentBag
    if quantity(reagentBag) and reagentBag > lastBag and not readBag(reagentBag) then
        return missing(source, at, "reagent_bag_unavailable"), {}
    end
    return { player = record(source, at, { money = api.GetMoney(), stacks = stacks }) }, items
end

function Capture.merchant(api, at)
    local guid = api.UnitGUID and api.UnitGUID("npc")
    local source = "merchant:" .. (guid or "unknown")
    local rows, items, byItem = {}, {}, {}
    local count = api.GetMerchantNumItems and api.GetMerchantNumItems()
    local modern = api.C_MerchantFrame and api.C_MerchantFrame.GetItemInfo
    if not guid or not quantity(count) or not api.GetMerchantItemLink
        or not (modern or api.GetMerchantItemInfo) then
        return missing(source, at, "merchant_unavailable"), items
    end
    for index = 1, count do
        local id = source .. ":" .. index
        local item = itemId(api.GetMerchantItemLink(index))
        local price, lot, stock, extended, available, currency
        if modern then
            local info = modern(index)
            if type(info) == "table" then
                price, lot, stock = info.price, info.stackCount, info.numAvailable
                extended, available = info.hasExtendedCost, info.isPurchasable
                currency = info.currencyID
            end
        else
            local _, _, copper, stack, remaining, purchasable, _, hasExtendedCost, currencyID =
                api.GetMerchantItemInfo(index)
            price, lot, stock, extended, available = copper, stack, remaining, hasExtendedCost, purchasable
            currency = currencyID
        end
        local stockLots
        if stock == -1 then
            stockLots = "unlimited"
        elseif quantity(stock) and quantity(lot) and lot > 0 then
            -- Single-item offers have the same capacity under either stock unit.
            if lot == 1 or stock == 0 then stockLots = stock end
        end
        local value = {
            item = item, price = price, lot = lot, stockLots = stockLots, reportedStock = stock,
            purchasable = available, extendedCost = extended, currency = currency,
        }
        local reason
        if currency or (extended ~= false and extended ~= 0) then
            reason = "extended_or_unknown_cost"
        elseif stockLots == nil then
            reason = "unknown_stock_in_lots"
        elseif available ~= true and available ~= 1 and stockLots ~= 0 then
            reason = "purchase_unavailable"
        end
        if item then
            items[item] = true
            local previous = byItem[item]
            if previous then
                rows[previous].reason = "ambiguous_shared_stock"
                reason = "ambiguous_shared_stock"
            end
            byItem[item] = id
        end
        rows[id] = record(source, at, value, reason)
    end
    return rows, items
end

function Capture.prices(api, at, items)
    local getInfo = api.C_Item and api.C_Item.GetItemInfo or api.GetItemInfo
    local rows = {}
    for id in pairs(items) do
        local price
        if getInfo then
            local _, _, _, _, _, _, _, _, _, _, vendorPrice = getInfo(id)
            price = vendorPrice
        end
        local key = namespace.Resources.item(id)
        rows[key] = record("item-info:vendor-sell", at, { item = id, price = price })
    end
    return rows
end

local function recipeValue(trade, spell, itemRecipeType, basicReagentType, id, info)
    local schematic = trade.GetRecipeSchematic(id, false)
    local requirements = trade.GetRecipeRequirements(id)
    local spellInfo = spell.GetSpellInfo(id)
    local cooldown, daily, charges = trade.GetRecipeCooldown(id)
    local slotCount = type(schematic) == "table" and denseLength(schematic.reagentSlotSchematics)
    local castTime = type(spellInfo) == "table" and spellInfo.castTime
    if info.disabled ~= false or info.supportsQualities ~= false
        or not slotCount or schematic.recipeType ~= itemRecipeType or schematic.isRecraft ~= false
        or not positive(schematic.outputItemID) or not positive(schematic.quantityMin)
        or schematic.quantityMin ~= schematic.quantityMax
        or type(requirements) ~= "table" or next(requirements)
        or type(castTime) ~= "number" or castTime < 0 or not quantity(math.ceil(castTime))
        or (cooldown ~= nil and not (type(cooldown) == "number"
            and cooldown >= 0 and cooldown < math.huge))
        or (daily ~= nil and type(daily) ~= "boolean")
        or (charges ~= nil and not quantity(charges))
        or ((daily or (cooldown and cooldown > 0)) and not positive(charges)) then
        return nil
    end
    local reagentRows = {}
    for index = 1, slotCount do
        local slot = schematic.reagentSlotSchematics[index]
        if type(slot) ~= "table" or slot.reagentType ~= basicReagentType or slot.required ~= true
            or not positive(slot.quantityRequired) or denseLength(slot.reagents) ~= 1
            or type(slot.variableQuantities) ~= "table" or next(slot.variableQuantities) then
            return nil
        end
        local reagent = slot.reagents[1]
        if type(reagent) ~= "table" or reagent.currencyID ~= nil or not positive(reagent.itemID) then
            return nil
        end
        reagentRows[index] = { item = reagent.itemID, count = slot.quantityRequired }
    end
    return {
        item = schematic.outputItemID, count = schematic.quantityMin,
        durationMs = math.ceil(castTime), reagents = reagentRows,
        limit = positive(charges) and charges or 1,
        reportedCharges = charges, reportedCooldown = cooldown, reportedDaily = daily,
    }
end

function Capture.recipes(api, at)
    local source = "profession:filtered-list"
    local rows, items = {}, {}
    local trade, spell, enums = api.C_TradeSkillUI, api.C_Spell, api.Enum
    local itemRecipeType = enums and enums.TradeskillRecipeType and enums.TradeskillRecipeType.Item
    local basicReagentType = enums and enums.CraftingReagentType and enums.CraftingReagentType.Basic
    if not (trade and trade.GetFilteredRecipeIDs and trade.GetRecipeInfo
        and trade.GetRecipeSchematic and trade.GetRecipeRequirements and trade.GetRecipeCooldown
        and trade.IsTradeSkillLinked and trade.IsTradeSkillGuild and trade.IsTradeSkillGuildMember
        and trade.IsNPCCrafting and spell and spell.GetSpellInfo
        and quantity(itemRecipeType) and quantity(basicReagentType)) then
        return missing(source, at, "recipe_api_unavailable"), items
    end
    if trade.IsTradeSkillLinked() or trade.IsTradeSkillGuild() or trade.IsTradeSkillGuildMember()
        or trade.IsNPCCrafting() then
        return missing(source, at, "external_profession"), items
    end
    local ids = trade.GetFilteredRecipeIDs()
    if not denseLength(ids) then return missing(source, at, "profession_unavailable"), items end
    local seen = {}
    for _, id in ipairs(ids) do
        if positive(id) and not seen[id] then
            seen[id] = true
            local info = trade.GetRecipeInfo(id)
            local key = string.format("%.0f", id)
            if type(info) ~= "table" or type(info.learned) ~= "boolean" then
                rows[key] = record(source, at, nil, "recipe_info_unavailable")
            elseif info.learned then
                local value = recipeValue(trade, spell, itemRecipeType, basicReagentType, id, info)
                rows[key] = record(source, at, value, value == nil and "recipe_unavailable_or_unsupported" or nil)
                if value then
                    items[value.item] = true
                    for _, reagent in ipairs(value.reagents) do items[reagent.item] = true end
                end
            end
        end
    end
    return rows, items
end
