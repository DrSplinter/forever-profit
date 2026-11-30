local _, namespace = ...
local Resources, Opportunity = namespace.Resources, namespace.Opportunity
local frame
local pageSize = 9

local function number(value, format)
    return value == nil and "—" or string.format(format or "%.0f", value)
end

local function coins(value)
    if value == nil then return "—" end
    local absolute = math.abs(value)
    local gold = math.floor(absolute / 10000)
    local silver = math.floor(absolute % 10000 / 100)
    local copper = absolute % 100
    local amount = number(copper, copper % 1 == 0 and "%.0f" or "%.2f") .. "c"
    if silver > 0 or gold > 0 then amount = silver .. "s " .. amount end
    if gold > 0 then amount = gold .. "g " .. amount end
    return (value < 0 and "-" or "") .. amount
end

local function integer(text)
    if not text:match("^%d+$") then return nil end
    local value = tonumber(text)
    return Resources.isQuantity(value) and value or nil
end

local function text(parent, x, y, width, value, font)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    label:SetPoint("TOPLEFT", x, y)
    label:SetWidth(width)
    label:SetJustifyH("LEFT")
    label:SetText(value or "")
    return label
end

local function button(parent, x, y, width, label, action)
    local control = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    control:SetPoint("TOPLEFT", x, y)
    control:SetSize(width, 24)
    control:SetText(label)
    control:SetScript("OnClick", action)
    return control
end

local function field(parent, x, y, width)
    local edit = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    edit:SetPoint("TOPLEFT", x, y)
    edit:SetSize(width, 24)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(16)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return edit
end

local sorts = {
    { name = "Profit / unit", value = function(r) return r.result.profitPerUnit end },
    { name = "ROI", value = function(r) return r.result.roi end },
    { name = "Capital", ascending = true, value = function(r) return r.result.capital end },
    { name = "Supply", value = function(r) return r.market and r.market.observedQuantity end },
    { name = "Own sales", value = function(r) return r.result.ownSales end },
}
local filters = {
    { name = "All recipes", matches = function() return true end },
    { name = "Positive profit", matches = function(r) return r.result.profit and r.result.profit > 0 end },
    { name = "ROI available", matches = function(r) return r.result.roi ~= nil end },
    { name = "Capital available", matches = function(r) return r.result.capital ~= nil end },
    { name = "Observed supply", matches = function(r) return r.market and r.market.observedQuantity end },
    { name = "Own sales evidence", matches = function(r) return r.result.ownSales ~= nil end },
    { name = "Suggested craft", matches = function(r) return r.result.suggestedCrafts > 0 end },
}
local reasons = {
    stock_unknown = "Carried inventory unavailable.",
    already_stocked = "Known finished stock covers the suggested production.",
    craft_unavailable = "This recipe has no available executions.",
    data_unavailable = "Enter fee and deposit assumptions and check prices and materials.",
    unprofitable = "Net profit is zero or negative.",
    insufficient_cash_or_supply = "Insufficient cash or verified material supply.",
    supported = "Based on carried inventory and entered assumptions.",
}

local function details(row, items, count, manual)
    local result = row.result
    local selected = Opportunity.forQuantity(row.input, count or 1)
    local quote = row.market
    local lines = {
        row.name,
        "Target per unit: " .. coins(row.input.listPrice)
            .. (manual and " (entered)" or " (observed asking price)"),
        "Market source: " .. (quote and quote.source or "unavailable"),
        "Market age (seconds): " .. number(quote and quote.age)
            .. "  Coverage: " .. (quote and quote.coverage or "unknown"),
        "Observed buyout units: " .. number(quote and quote.observedQuantity),
        "Market turnover: unavailable   Own sales: " .. number(result.ownSales),
        "Carried finished units: " .. number(result.ownedFinished)
            .. "   Own listings: " .. number(result.ownListings),
        "Suggested additional crafts: " .. number(result.suggestedCrafts),
        reasons[result.reason],
        "Selected crafts: " .. number(count or 1) .. " → " .. number(selected.output)
            .. " units   Snapshot limit: " .. number(row.input.craftLimit),
        selected.hypothetical and "Hypothetical: exceeds the craft limit or cash/supply is insufficient or unknown."
            or (selected.indicativeAcquisition and "Acquisition uses an indicative AH basket." or ""),
        "Material cost: " .. coins(selected.cost) .. "   Cash for materials: " .. coins(selected.cash),
        "Sell owned materials directly • Vendor: " .. coins(selected.directVendor)
            .. "   Net AH estimate: " .. coins(selected.directAuction),
        "Vendor-only profit scenario: " .. coins(selected.vendorProfit),
        "Break-even per unit: " .. coins(selected.breakEven),
        "Fee assumption: " .. number(row.input.feeRate) .. " bp   Estimated fee: " .. coins(selected.fee),
        "Refundable deposit exposure: " .. coins(selected.deposit)
            .. "   Total capital: " .. coins(selected.capital),
        "Profit versus best material sale: " .. coins(selected.profit) .. "   ROI: "
            .. (selected.roi and number(selected.roi * 100, "%.1f%%") or "—"),
        "Reagents (required / carried / missing)",
    }
    local keys = {}
    for key in pairs(selected.materials) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local material = selected.materials[key]
        lines[#lines + 1] = items[key].name .. "  " .. number(material.required)
            .. " / " .. number(material.owned) .. " / " .. number(material.missing)
            .. "  | acquisition " .. coins(material.purchase)
            .. (material.purchaseOffer and material.purchaseOffer.indicative and " (indicative AH)" or "")
        local sale = material.auctionSale
        if material.auctionUnitNet then
            lines[#lines + 1] = "  Net AH per unit " .. coins(material.auctionUnitNet)
                .. " · " .. sale.source .. " · " .. number(sale.age) .. "s"
        end
        local tiers = material.market and material.market.tiers or {}
        for index = 1, math.min(10, #tiers) do
            local tier = tiers[index]
            if tier.kind == "lot" then
                lines[#lines + 1] = "  " .. number(tier.lots) .. " lots of " .. number(tier.lotQuantity)
                    .. " at " .. coins(tier.lotPrice) .. " per lot"
            else
                lines[#lines + 1] = "  " .. number(tier.quantity) .. " observed at "
                    .. coins(tier.unitPrice) .. " per unit"
            end
        end
        if #tiers > 10 then lines[#lines + 1] = "  " .. number(#tiers - 10) .. " more observed tiers" end
    end
    return table.concat(lines, "\n")
end

local function create()
    local panel = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    panel:SetSize(790, 490)
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
    panel:SetBackdropColor(0.055, 0.075, 0.095, 0.98)
    text(panel, 16, -14, 470, "ForeverProfit Opportunities", "GameFontNormalLarge")
    button(panel, 730, -9, 48, "Close", function() panel:Hide() end)
    local status = text(panel, 16, -45, 742)
    text(panel, 16, -78, 70, "Fee (bp)")
    local fee = field(panel, 76, -72, 60)
    text(panel, 152, -78, 106, "Deposit per unit")
    local deposit = field(panel, 254, -72, 70)
    text(panel, 345, -78, 43, "Target")
    local target = field(panel, 396, -72, 66)
    text(panel, 475, -78, 40, "Crafts")
    local amount = field(panel, 522, -72, 60)
    local header = text(panel, 16, -126, 398, "Recipe  |  Profit / unit  |  ROI  |  Capital  |  Supply")
    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 421, -124)
    scroll:SetSize(337, 339)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(337, 339)
    scroll:SetScrollChild(content)
    local description = text(content, 0, 0, 337)
    local pageLabel = text(panel, 95, -442, 210)

    local rows, items, buttons, visible, overrides = {}, {}, {}, {}, {}
    local confirmedFee, confirmedDeposit
    local page, sortIndex, filterIndex, selection = 1, 1, 1
    local render
    local function selectedRow()
        for _, row in ipairs(rows) do
            if row.id == selection then return row end
        end
    end
    local function renderDetails()
        local row = selectedRow()
        local crafts = integer(amount:GetText())
        if crafts and (crafts < 1 or crafts > 100) then crafts = nil end
        description:SetText(row and details(row, items, crafts, overrides[row.id] ~= nil)
            or "Select a learned recipe. Enter estimated fee (basis points) and refundable deposit per unit (copper), then apply assumptions.")
        content:SetHeight(math.max(339, description:GetStringHeight() + 8))
        scroll:SetVerticalScroll(0)
    end
    local function selectRow(row)
        selection = row and row.id
        target:SetText(row and overrides[row.id] and number(overrides[row.id]) or "")
        amount:SetText(row and number(math.max(1, row.result.suggestedCrafts)) or "")
        renderDetails()
    end
    local function refresh()
        local row = selectedRow()
        if row then overrides[row.id] = integer(target:GetText()) end
        local venue, marketStatus
        rows, items, venue, marketStatus = namespace.captureOpportunities(
            confirmedFee, confirmedDeposit, overrides)
        local message = venue and "Market: " .. venue .. " (" .. marketStatus .. ")"
            or "Market unavailable. Scan at an auctioneer or enter a target price for a selected recipe."
        if #rows == 0 then message = "Open a crafting profession and refresh to load supported learned recipes." end
        local assumptions = confirmedFee and ("Assumed fee " .. confirmedFee
            .. " bp / deposit " .. coins(confirmedDeposit)) or "Fee and deposit assumptions pending"
        status:SetText(message .. "\n" .. assumptions)
        if selection and not selectedRow() then selectRow(nil) end
        render()
    end
    button(panel, 594, -72, 108, "Apply assumptions", function()
        local rate, value = integer(fee:GetText()), integer(deposit:GetText())
        if not rate or rate >= 10000 or not value then
            status:SetText("Enter a fee from 0 to 9999 basis points and a deposit in whole copper.")
            return
        end
        confirmedFee, confirmedDeposit = rate, value
        fee:ClearFocus()
        deposit:ClearFocus()
        refresh()
    end)
    button(panel, 710, -72, 68, "Refresh", refresh)
    for _, edit in ipairs({ fee, deposit, target }) do
        edit:SetScript("OnEnterPressed", function(self) self:ClearFocus(); refresh() end)
    end
    amount:SetScript("OnEnterPressed", function(self) self:ClearFocus(); renderDetails() end)
    local sortButton = button(panel, 16, -98, 191, "", function()
        sortIndex = sortIndex % #sorts + 1
        page = 1
        render()
    end)
    local filterButton = button(panel, 216, -98, 189, "", function()
        filterIndex = filterIndex % #filters + 1
        page = 1
        render()
    end)
    button(panel, 16, -437, 64, "Previous", function() page = page - 1; render() end)
    button(panel, 341, -437, 64, "Next", function() page = page + 1; render() end)
    for index = 1, pageSize do
        buttons[index] = button(panel, 16, -148 - (index - 1) * 31, 389, "", function()
            selectRow(visible[index])
        end)
    end
    render = function()
        local sort, filter = sorts[sortIndex], filters[filterIndex]
        sortButton:SetText("Sort by " .. sort.name)
        filterButton:SetText(filter.name)
        table.sort(rows, function(a, b)
            local left, right = sort.value(a), sort.value(b)
            if left ~= right then
                if left == nil then return false end
                if right == nil then return true end
                if sort.ascending then return left < right end
                return left > right
            end
            if a.name ~= b.name then return a.name < b.name end
            return a.id < b.id
        end)
        local filtered = {}
        for _, row in ipairs(rows) do
            if filter.matches(row) then filtered[#filtered + 1] = row end
        end
        local pages = math.max(1, math.ceil(#filtered / pageSize))
        page = math.max(1, math.min(page, pages))
        pageLabel:SetText(string.format("Page %d of %d   |   %d recipes", page, pages, #filtered))
        for index, control in ipairs(buttons) do
            local row = filtered[(page - 1) * pageSize + index]
            visible[index] = row
            if row then
                local result = row.result
                local freshness = row.market and (row.market.status .. " " .. number(row.market.age) .. "s")
                    or "quote unavailable"
                control:SetText(table.concat({ row.name, coins(result.profitPerUnit),
                    result.roi and number(result.roi * 100, "%.1f%%") or "—",
                    coins(result.capital), number(row.market and row.market.observedQuantity) }, "  |  ")
                    .. "\nCraft " .. result.suggestedCrafts .. " → " .. result.suggestedOutput
                    .. " units  |  Stock " .. number(result.ownedFinished)
                    .. "  |  Demand unknown  |  " .. freshness)
                control:Show()
            else
                control:Hide()
            end
        end
        header:SetShown(#filtered > 0)
        renderDetails()
    end
    panel.refresh = refresh
    panel:Hide()
    return panel
end

function namespace.showOpportunities()
    if not frame then frame = create() end
    frame:Show()
    frame.refresh()
end
