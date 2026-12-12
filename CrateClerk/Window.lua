-- Dark window with the rounded border picture. Bottom tabs stay real tabs.
-- Shift/Ctrl row clicks: chat link or AH search by itemID (same on every tab).
local ADDON, ns = ...

local format = string.format
local UNKNOWN = "|cffb4b4bc??|r"
local DIM = "|cffb4b4bc-|r"
local ROW_H, HEAD_H = 16, 18
local FILTER_H = 22
local FILTER_HINT = "Filter by name or related items"
local BORDER = "Interface\\AddOns\\CrateClerk\\media\\Border"
local CORNER = 14

function ns.PaintBorder(frame)
    if frame.clerkEdge then return end
    local existing = { frame:GetRegions() }
    for i = 1, #existing do
        local region = existing[i]
        if region.GetObjectType and region:GetObjectType() == "Texture" then
            region:Hide()
        end
    end
    if frame.Inset and frame.Inset.Hide then frame.Inset:Hide() end
    if frame.SetBackdrop then pcall(frame.SetBackdrop, frame, nil) end
    local close = frame.CloseButton
    if not close and frame.GetName and frame:GetName() then
        close = _G[frame:GetName() .. "Close"]
    end
    local kids = { frame:GetChildren() }
    for i = 1, #kids do
        local child = kids[i]
        local kind = child.GetObjectType and child:GetObjectType()
        if child ~= close and kind ~= "Button" and child.Hide then child:Hide() end
    end

    local u0, u1, u2, u3 = 0, 7 / 16, 9 / 16, 1
    local function piece(coords, point, rel, relPoint, x, y)
        local tex = frame:CreateTexture(nil, "BACKGROUND")
        tex:SetTexture(BORDER)
        if tex.SetHorizTile then tex:SetHorizTile(false) end
        if tex.SetVertTile then tex:SetVertTile(false) end
        tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        tex:SetVertexColor(1, 1, 1)
        tex:SetPoint(point, rel, relPoint, x, y)
        return tex
    end
    local tl = piece({ u0, u1, u0, u1 }, "TOPLEFT", frame, "TOPLEFT", 0, 0)
    tl:SetSize(CORNER, CORNER)
    local tr = piece({ u2, u3, u0, u1 }, "TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    tr:SetSize(CORNER, CORNER)
    local bl = piece({ u0, u1, u2, u3 }, "BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    bl:SetSize(CORNER, CORNER)
    local br = piece({ u2, u3, u2, u3 }, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    br:SetSize(CORNER, CORNER)
    local top = piece({ u1, u2, u0, u1 }, "TOPLEFT", tl, "TOPRIGHT", 0, 0)
    top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT", 0, 0)
    local bottom = piece({ u1, u2, u2, u3 }, "TOPLEFT", bl, "TOPRIGHT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT", 0, 0)
    local left = piece({ u0, u1, u1, u2 }, "TOPLEFT", tl, "BOTTOMLEFT", 0, 0)
    left:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT", 0, 0)
    local right = piece({ u2, u3, u1, u2 }, "TOPLEFT", tr, "BOTTOMLEFT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT", 0, 0)
    local center = piece({ u1, u2, u1, u2 }, "TOPLEFT", tl, "BOTTOMRIGHT", 0, 0)
    center:SetPoint("BOTTOMRIGHT", br, "TOPLEFT", 0, 0)
    frame.clerkEdge = true
    if frame.TitleText then
        frame.TitleText:ClearAllPoints()
        frame.TitleText:SetPoint("TOP", 0, -16)
    end
    frame:HookScript("OnShow", function(self)
        if self.Inset and self.Inset.Hide then self.Inset:Hide() end
        if self.NineSlice and self.NineSlice.Hide then self.NineSlice:Hide() end
    end)
end

-- Writs-tab row wash: same RGB as Tips.lua ns.WRIT_TINT overlays; stronger alpha over stripes.
local ROW_TINT_ALPHA = 0.50
local function WritRowTintColor(kind)
    local base = ns.WRIT_TINT and ns.WRIT_TINT[kind]
    if not base then return nil end
    return base[1], base[2], base[3], ROW_TINT_ALPHA
end

-- green = completed always; yellow/orange/red only when the writ item is in bags
-- (not bank). Required-item location still drives yellow/orange/red.
local function WritRowTintKind(order, byWrit, writBags)
    if not order then return nil end
    if ns.WritDone and ns.WritDone(order, byWrit) then return "green" end
    if not writBags or writBags <= 0 then return nil end
    local where = ns.WritRequiredItemWhere and ns.WritRequiredItemWhere(order)
    if where == "bags" then return "yellow" end
    if where == "bank" then return "orange" end
    return "red"
end

local PAGES = {
    crates = {
        { key = "skip", title = "Skip", width = 32 },
        { key = "name", title = "Crate", width = 156, justify = "LEFT", sort = "name" },
        { key = "level", title = "Lvl", width = 32, sort = "level" },
        { key = "bags", title = "Bags", width = 40, sort = "bags" },
        { key = "empty", title = "Empty", width = 78, sort = "empty" },
        { key = "fillName", title = "Lowest fill", width = 148, justify = "LEFT", sort = "fillName" },
        { key = "fill", title = "Fill", width = 74, sort = "fill" },
        { key = "favor", title = "Favor", width = 42, sort = "favor" },
        { key = "coin", title = "Coin", width = 70, sort = "coin" },
        { key = "each", title = "Per favor", width = 96, sort = "each" },
    },
    writs = {
        { key = "skip", title = "Skip", width = 32 },
        { key = "name", title = "Item", width = 172, justify = "LEFT", sort = "name" },
        { key = "trade", title = "Trade", width = 88, justify = "LEFT", sort = "trade" },
        { key = "rank", title = "Rank", width = 70, justify = "LEFT", sort = "rankOrder" },
        { key = "writs", title = "Writs", width = 40, sort = "writs" },
        { key = "items", title = "Items", width = 40, sort = "items" },
        { key = "writ", title = "Writ", width = 100, sort = "writ" },
        { key = "materials", title = "Materials", width = 100, sort = "materials" },
        { key = "sum", title = "Net profit", width = 110, sort = "sum" },
        { key = "rep", title = "Rep", width = 40, sort = "rep" },
        { key = "each", title = "Cost per rep*", width = 120, sort = "each", warn = true,
          tip = "Less = better. Negative values mean net profit on top of the rep." },
    },
    receipts = {
        { key = "skip", title = "Skip", width = 32 },
        { key = "name", title = "Crate", width = 156, justify = "LEFT", sort = "name" },
        { key = "rank", title = "Rank", width = 72, justify = "LEFT", sort = "rankOrder" },
        { key = "bags", title = "Bags", width = 40, sort = "bags" },
        { key = "empty", title = "Empty", width = 78, sort = "empty" },
        { key = "receipt", title = "Receipt", width = 74, sort = "receipt" },
        { key = "coin", title = "Coin", width = 70, sort = "coin" },
        { key = "net", title = "Net", width = 74, sort = "net" },
        { key = "rep", title = "Rep", width = 40, sort = "rep" },
        { key = "each", title = "Cost per rep*", width = 120, sort = "each", warn = true,
          tip = 'Less = better. Based on price of favor from lowest "Per favor" entry in Crates tab highlighted in green which can be ignored via the checkbox next to it.' },
    },
}

local function PageWidth(page)
    local width = 0
    for _, col in ipairs(PAGES[page]) do width = width + col.width end
    return width
end

local WIDTH = math.max(PageWidth("crates"), PageWidth("writs"), PageWidth("receipts"))
local SCROLL_W = 28

local function Money(copper, asProfit)
    return ns.Coins(copper, nil, asProfit)
end

local function CountText(n)
    n = tonumber(n) or 0
    if n > 0 then return tostring(n) end
    return DIM
end

local function TextHas(haystack, needle)
    if not haystack or haystack == "" or not needle or needle == "" then return false end
    return tostring(haystack):lower():find(needle, 1, true) ~= nil
end

local function FilterNeedle(frame)
    if not (frame and frame.filterBox) then return "" end
    local text = frame.filterBox:GetText() or ""
    return text:lower():match("^%s*(.-)%s*$") or ""
end

local function RowMatchesFilter(page, record, needle)
    if needle == "" then return true end
    if page == "crates" then
        local crate = record.crate
        if crate and (TextHas(crate.name, needle) or TextHas(crate.fullName, needle)) then return true end
        for _, choice in ipairs(record.choices or {}) do
            if TextHas(choice.label, needle) then return true end
            if ns.ItemLabel and TextHas(ns.ItemLabel(choice.id, choice.label), needle) then return true end
        end
    elseif page == "writs" then
        local order = record.order
        if order then
            if TextHas(order.label, needle) or TextHas(order.title, needle) then return true end
            if TextHas(ns.ItemLabel and ns.ItemLabel(order.item, order.label) or order.label, needle) then return true end
        end
        if record.writID and order and ns.ItemLabel then
            if TextHas(ns.ItemLabel(record.writID, order.title), needle) then return true end
        end
    elseif page == "receipts" then
        local crate = record.crate
        if crate and (TextHas(crate.name, needle) or TextHas(crate.fullName, needle)) then return true end
        if TextHas(ns.RECEIPT_LABEL, needle) then return true end
    end
    return false
end

local function VisibleRows(page, rows, needle)
    if needle == "" then return rows end
    local out = {}
    for _, row in ipairs(rows) do
        if RowMatchesFilter(page, row, needle) then out[#out + 1] = row end
    end
    return out
end

local function SyncFilterHint(frame)
    if not (frame and frame.filterHint and frame.filterBox) then return end
    local empty = (frame.filterBox:GetText() or "") == ""
    frame.filterHint:SetShown(empty)
end

-- Lowest Cost per rep / Per favor (less = better on every sheet tab).
local function BestEach(rows)
    local best
    for _, row in ipairs(rows) do
        if row.each and (not best or row.each < best) then best = row.each end
    end
    return best
end

local function MarkBest(text, on)
    if on then return "|cff6dff9a" .. text .. "|r" end
    return text
end

-- Maths when tipMath (Always show the maths) is on, or while Shift is held.
-- Shift-click row handlers stay separate (OnClick); hover only reads IsShiftKeyDown.
local function WantMaths()
    return (ns.db and ns.db.tipMath) or IsShiftKeyDown()
end

local function TipParts(fromItem)
    local maths = WantMaths()
    local db = ns.db
    if not fromItem then
        -- Sheet rows always show prices; Net reward follows Show net reward; maths gated.
        return (db and db.tipReward) and true or false, true, maths
    end
    return db.tipReward, db.tipPrices, maths
end

-- Live Shift toggle: hovered sheet row (Writs/Crates/Receipts), if any.
local tipRow

local function AddCrateTip(tip, row, fromItem)
    local reward, prices, maths = TipParts(fromItem)
    if not (reward or prices or maths) then return end
    if fromItem then
        tip:AddLine(" ")
        tip:AddLine("CrateClerk", 0.77, 0.63, 0.35)
    end
    if reward then
        -- Profit = coin − (empty + fill) = −row.net (tab Net is cost-signed).
        local profit = row.net ~= nil and -row.net or nil
        tip:AddDoubleLine("Net reward", ns.NetRewardText(row.favor or UNKNOWN, "Favor", profit), 1, 0.82, 0, 1, 1, 1)
        -- Same figure as the Crates Per favor column (gated by tipReward).
        tip:AddDoubleLine("Per favor", (row.net and not row.favor) and UNKNOWN or Money(row.each), 1, 0.82, 0, 1, 1, 1)
    end
    if prices then
        tip:AddDoubleLine("Empty crate", ns.Coins(row.empty), 1, 0.82, 0, 1, 1, 1)
        tip:AddLine("Fills, cheapest first:", 1, 0.82, 0)
        for i, choice in ipairs(row.choices) do
            local left = format("  %dx %s", choice.count, choice.label)
            local right = choice.cost and format("%s  (%s ea)", ns.Coins(choice.cost), ns.Coins(choice.unit)) or "|cff808080no price|r"
            local g = (i == 1 and choice.cost) and 0.2 or 0.8
            tip:AddDoubleLine(left, right, g, 1, g, 1, 1, 1)
        end
        -- Avoid a second Per favor when tipReward already printed it.
        if row.net and not maths and not reward then
            tip:AddDoubleLine("Per favor", ns.Coins(row.each), 1, 0.82, 0, 1, 1, 1)
        end
    end
    if maths and row.net then
        tip:AddLine(" ")
        tip:AddLine("Maths", 1, 0.82, 0)
        tip:AddDoubleLine("  Empty crate", ns.Coins(row.empty), 0.8, 0.8, 0.8, 1, 1, 1)
        tip:AddDoubleLine("+ Lowest fill", ns.Coins(row.fill), 0.8, 0.8, 0.8, 1, 1, 1)
        tip:AddDoubleLine("- Coin at hand-in", row.coin and ns.Coins(row.coin) or UNKNOWN, 0.8, 0.8, 0.8, 1, 1, 1)
        tip:AddDoubleLine("= Net", ns.Coins(row.net), 1, 0.82, 0, 1, 1, 1)
        tip:AddDoubleLine("/ Favor", row.favor or UNKNOWN, 0.8, 0.8, 0.8, 1, 1, 1)
        tip:AddDoubleLine("= Per favor", ns.Coins(row.each), 1, 0.82, 0, 1, 1, 1)
    end
    if (prices or maths) and row.best and not row.empty then
        tip:AddLine("No auction price for the empty crate, so Per favor stays blank.", 1, 0.45, 0.35, true)
    end
end

local function AddWritTip(tip, row, fromItem)
    local order = row.order
    local reward, prices, maths = TipParts(fromItem)
    if not (reward or prices or maths) then return end
    if fromItem then
        tip:AddLine(" ")
        tip:AddLine("CrateClerk", 0.77, 0.63, 0.35)
    end
    -- Money = Writs Net profit (coin − writ − materials). Signed Coins(..., asProfit).
    -- Show for every writ tip when reward is on (incomplete and completed).
    if reward then
        tip:AddDoubleLine("Net reward", ns.NetRewardText(row.rep, "rep", row.sum, row.ahGap), 1, 0.82, 0, 1, 1, 1)
    end
    local writCost = row.writID and ns.Coins(row.writ) or "|cff808080writ not found yet|r"
    local itemCost = row.materials and ns.Coins(row.materials) or "|cff808080no price|r"
    if prices then
        tip:AddDoubleLine(order.trade, order.rank, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
        tip:AddDoubleLine("Writ", writCost, 1, 0.82, 0, 1, 1, 1)
        tip:AddDoubleLine(format("%dx %s", order.count, order.label), itemCost, 1, 0.82, 0, 1, 1, 1)
        if not maths then tip:AddDoubleLine("Cost per rep", ns.Coins(row.each), 1, 0.82, 0, 1, 1, 1) end
    end
    if maths then
        tip:AddLine(" ")
        tip:AddLine("Maths", 1, 0.82, 0)
        if row.coin and row.coin > 0 then
            tip:AddDoubleLine("  Coin at hand-in", ns.Coins(row.coin), 0.8, 0.8, 0.8, 1, 1, 1)
        end
        -- Expense amounts carry an explicit minus so the profit breakdown is obvious.
        tip:AddDoubleLine("- Writ", row.writ and ns.Coins(-row.writ) or writCost, 0.8, 0.8, 0.8, 1, 1, 1)
        tip:AddDoubleLine(format("- %dx %s", order.count, order.label),
            row.materials and ns.Coins(-row.materials) or itemCost, 0.8, 0.8, 0.8, 1, 1, 1)
        tip:AddDoubleLine("= Net profit", ns.Coins(row.sum, nil, true), 1, 0.82, 0, 1, 1, 1)
        tip:AddDoubleLine("/ Reputation", row.rep, 0.8, 0.8, 0.8, 1, 1, 1)
        tip:AddDoubleLine("= Cost per rep (= −Net profit / rep)", ns.Coins(row.each), 1, 0.82, 0, 1, 1, 1)
    end
    if prices and (row.writs > 0 or row.items > 0) then
        tip:AddLine(format("In bags: %d writ, %d %s", row.writs, row.items, order.label), 0.6, 0.8, 1)
    end
end

local function AddReceiptTip(tip, row, fromItem)
    local reward, prices, maths = TipParts(fromItem)
    if not (reward or prices or maths) then return end
    if fromItem then
        tip:AddLine(" ")
        tip:AddLine("CrateClerk", 0.77, 0.63, 0.35)
    end
    if reward then
        -- Profit = coin − (empty + receipt) = −row.net (tab Net is cost-signed).
        local profit = row.net ~= nil and -row.net or nil
        tip:AddDoubleLine("Net reward", ns.NetRewardText(row.rep, "rep", profit), 1, 0.82, 0, 1, 1, 1)
        -- Same figure as the Receipts Cost per rep* column (gated by tipReward).
        tip:AddDoubleLine("Per rep", Money(row.each), 1, 0.82, 0, 1, 1, 1)
    end
    if prices then
        tip:AddDoubleLine("Empty crate", ns.Coins(row.empty), 1, 0.82, 0, 1, 1, 1)
        tip:AddDoubleLine(format("Receipt (%d Favor)", ns.RECEIPT_FAVOR), ns.Coins(row.receipt), 1, 0.82, 0, 1, 1, 1)
        -- Avoid a second per-rep line when tipReward already printed Per rep.
        if not maths and not reward then tip:AddDoubleLine("Cost per rep", ns.Coins(row.each), 1, 0.82, 0, 1, 1, 1) end
    end
    if maths and row.net then
        tip:AddLine(" ")
        tip:AddLine("Maths", 1, 0.82, 0)
        tip:AddDoubleLine("  Empty crate", ns.Coins(row.empty), 0.8, 0.8, 0.8, 1, 1, 1)
        tip:AddDoubleLine("+ Receipt", ns.Coins(row.receipt), 0.8, 0.8, 0.8, 1, 1, 1)
        tip:AddDoubleLine("- Coin at hand-in", ns.Coins(row.coin), 0.8, 0.8, 0.8, 1, 1, 1)
        tip:AddDoubleLine("= Net", ns.Coins(row.net), 1, 0.82, 0, 1, 1, 1)
        tip:AddDoubleLine("= Cost per rep", ns.Coins(row.each), 1, 0.82, 0, 1, 1, 1)
    end
    if prices or maths then
        if row.favorFrom then
            tip:AddLine(format("Favor is priced from %s.", row.favorFrom.crate.name), 0.7, 0.7, 0.7, true)
        else
            tip:AddLine("No priced crate yet, so the receipt has no gold cost.", 1, 0.45, 0.35, true)
        end
    end
end

local function OnItemTip(tip, itemID, itemName)
    local db = ns.db
    itemID = tonumber(itemID)
    -- Forever's item post-call sometimes has no data.id. The name still identifies
    -- Sealed Artisan's Writ (262890) when the link was not passed through.
    if not itemID and ns.SealedWritIDByName then
        itemID = ns.SealedWritIDByName(itemName)
    end
    local sealed = itemID and ns.SealedWritRank and ns.SealedWritRank(itemID)
    local order = (not sealed and itemID and ns.writByItemID[itemID]) or (not sealed and itemName and ns.writByTitle[itemName])
    -- Required-for lines are for materials only — never on a Craftsman's Writ tip
    -- (would print the writ/quest title again beside the item's own name).
    -- A sealed writ is not that writ order, even if a bag scan mapped the same id.
    if itemID and (sealed or not order) and ns.AddRequiredWritTip then
        ns.AddRequiredWritTip(tip, itemID)
    end

    if db and (db.tipReward or db.tipPrices or db.tipMath or IsShiftKeyDown()) then
        if itemID == ns.RECEIPT_ITEM or itemName == ns.RECEIPT_LABEL then
            local rows, _, favorEach, favorFrom = ns.ReceiptRows()
            local best
            for _, row in ipairs(rows) do
                if row.each and (not best or row.each < best.each) then best = row end
            end
            AddReceiptTip(tip, best or ns.ScoreReceipt(nil, favorEach, favorFrom), true)
        else
            local crate = (itemID and ns.crateByID[itemID]) or (itemName and ns.crateByName[itemName])
            if crate then
                AddCrateTip(tip, ns.ScoreCrate(crate), true)
            elseif order then
                AddWritTip(tip, ns.ScoreWrit(order), true)
            end
        end
    end

    if order and ns.AddWritOwnedTip then ns.AddWritOwnedTip(tip, order) end
end

function ns.HookItemTips()
    if ns.tipsHooked then return end
    ns.tipsHooked = true
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
            if tip ~= GameTooltip and tip ~= ItemRefTooltip then return end
            local name, link
            if tip.GetItem then
                name, link = tip:GetItem()
            end
            local id = data and data.id
            if not tonumber(id) then
                local blob = link
                if type(blob) ~= "string" and type(data) == "table" then
                    blob = data.hyperlink or data.guid
                end
                if type(blob) == "string" then
                    id = blob:match("item:(%d+)")
                end
            end
            OnItemTip(tip, id, name)
        end)
        return
    end
    local function hook(tip)
        local name, link = tip:GetItem()
        local id = link and tonumber(link:match("item:(%d+)"))
        OnItemTip(tip, id, name)
    end
    GameTooltip:HookScript("OnTooltipSetItem", hook)
    if ItemRefTooltip then ItemRefTooltip:HookScript("OnTooltipSetItem", hook) end
end

-- Rebuild open tip when Shift is pressed/released so maths appears/disappears live.
-- Sheet rows: ShowRowTip again. Item tips: SetHyperlink to re-run the post-call.
local modTip = CreateFrame("Frame")
modTip:RegisterEvent("MODIFIER_STATE_CHANGED")
modTip:SetScript("OnEvent", function(_, _, key)
    if key ~= "LSHIFT" and key ~= "RSHIFT" then return end
    if tipRow and tipRow:IsShown() and tipRow:IsMouseOver() and tipRow.record then
        ShowRowTip(tipRow)
        return
    end
    if not GameTooltip:IsShown() then return end
    local getItem = GameTooltip.GetItem
    if not getItem then return end
    local name, link = getItem(GameTooltip)
    if link and GameTooltip.SetHyperlink then
        GameTooltip:SetHyperlink(link)
    end
end)

-- Shift = writ/crate (or plan line). Ctrl = materials / cheapest fill / receipt stamp.
local function RowLinkTarget(page, record, ctrl)
    if not record then return nil end
    if page == "writs" and record.order then
        if ctrl then
            return record.order.item, record.order.label
        end
        local writID = record.writID or (ns.WritItemID and ns.WritItemID(record.order))
        return writID, record.order.title
    elseif page == "crates" and record.crate then
        if ctrl then
            local fill = record.best or (record.choices and record.choices[1])
            if fill then return fill.id, fill.label end
            return nil
        end
        return record.crate.id, record.crate.fullName or record.crate.name
    elseif page == "receipts" and record.crate then
        if ctrl then
            return ns.RECEIPT_ITEM, ns.RECEIPT_LABEL
        end
        return record.crate.id, record.crate.fullName or record.crate.name
    end
end

local function ShowRowTip(row)
    local record = row.record
    if not record then return end
    tipRow = row
    local page = ns.db.page
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if page == "writs" then
        GameTooltip:AddLine(record.order.title, 1, 1, 1)
        AddWritTip(GameTooltip, record, false)
        local status = ns.WritStatus(record.order)
        if status == "done" then
            local c = ns.WRIT_TINT and ns.WRIT_TINT.green
            if c then
                GameTooltip:AddLine("Completed", c[1], c[2], c[3])
            else
                GameTooltip:AddLine("Completed", 0.30, 0.95, 0.45)
            end
        elseif status == "ready" then
            local c = ns.WRIT_TINT and ns.WRIT_TINT.yellow
            if c then
                GameTooltip:AddLine("Ready to hand in", c[1], c[2], c[3])
            else
                GameTooltip:AddLine("Ready to hand in", 1.00, 0.92, 0.18)
            end
        end
        if ns.AddWritOwnedTip and status ~= "done" then
            ns.AddWritOwnedTip(GameTooltip, record.order)
        end
        if ns.PriceBook and ns.PriceBook() == "TSM" then
            GameTooltip:AddLine("Shift-click: Search TSM for writ + materials, or link writ in chat", 0.7, 0.7, 0.7)
            GameTooltip:AddLine("Ctrl-click: Link materials in chat", 0.7, 0.7, 0.7)
        else
            GameTooltip:AddLine("Shift-click: Search AH for writ (if open) or link it in chat", 0.7, 0.7, 0.7)
            GameTooltip:AddLine("Ctrl-click: Search AH for item (if open) or link it in chat", 0.7, 0.7, 0.7)
        end
    elseif page == "receipts" then
        GameTooltip:AddLine((record.crate.fullName or record.crate.name) .. " + " .. ns.RECEIPT_LABEL, 1, 1, 1)
        AddReceiptTip(GameTooltip, record, false)
        if ns.PriceBook and ns.PriceBook() == "TSM" then
            GameTooltip:AddLine("Shift-click: Search TSM for crate + receipt, or link crate in chat", 0.7, 0.7, 0.7)
            GameTooltip:AddLine("Ctrl-click: Link receipt in chat", 0.7, 0.7, 0.7)
        else
            GameTooltip:AddLine("Shift-click: Search AH for crate (if open) or link it in chat", 0.7, 0.7, 0.7)
            GameTooltip:AddLine("Ctrl-click: Search AH for item (if open) or link it in chat", 0.7, 0.7, 0.7)
        end
    else
        GameTooltip:AddLine(record.crate.fullName or record.crate.name, 1, 1, 1)
        AddCrateTip(GameTooltip, record, false)
        if ns.PriceBook and ns.PriceBook() == "TSM" then
            GameTooltip:AddLine("Shift-click: Search TSM for crate + cheapest fill, or link crate in chat", 0.7, 0.7, 0.7)
            GameTooltip:AddLine("Ctrl-click: Link cheapest fill in chat", 0.7, 0.7, 0.7)
        else
            GameTooltip:AddLine("Shift-click: Search AH for crate (if open) or link it in chat", 0.7, 0.7, 0.7)
            GameTooltip:AddLine("Ctrl-click: Search AH for item (if open) or link it in chat", 0.7, 0.7, 0.7)
        end
    end
    if record.skipped then
        GameTooltip:AddLine("Ticked rows stay on the sheet and drop out of the cost.", 1, 0.55, 0.3)
    end
    GameTooltip:Show()
end

local function MakeCheck(parent, label, x, y, apply)
    local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    box:SetSize(22, 22)
    box:SetPoint("TOPLEFT", x, y)
    local text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", box, "RIGHT", 2, 0)
    text:SetText(label)
    ns.UseQuestFont(text, 12)
    box.label = text
    box:SetScript("OnClick", function(self)
        apply(self:GetChecked() and true or false)
        ns.Refresh()
        ns.SyncOptions()
    end)
    return box
end

-- Circular radios for mutually exclusive Options choices (same as High value writs modes).
local function MakeRadioLabeled(parent, label, x, y, apply)
    local box
    local ok = pcall(function()
        box = CreateFrame("CheckButton", nil, parent, "UIRadioButtonTemplate")
    end)
    if not (ok and box) then
        box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    end
    box:SetSize(16, 16)
    box:SetPoint("TOPLEFT", x, y)
    local text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", box, "RIGHT", 2, 0)
    text:SetText(label)
    ns.UseQuestFont(text, 12)
    box.label = text
    box:SetScript("OnClick", function(self)
        apply(self:GetChecked() and true or false)
        ns.Refresh()
        ns.SyncOptions()
    end)
    return box
end

-- Options sits on UIParent, like ForeverCore's settings page. It is not a child of the
-- window the slider scales, so a click does not move the thumb out from under the cursor.
local function PlaceOptions(panel)
    local main = ns.frame
    if not (panel and main) then return end
    local right, top = main:GetRight(), main:GetTop()
    if not (right and top) then return end
    local ui = UIParent:GetEffectiveScale()
    local mainScale = main:GetEffectiveScale()
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", right * mainScale / ui + 4, top * mainScale / ui)
end

local function CreateOptions()
    local panel = CreateFrame("Frame", "CrateClerkOptions", UIParent, "BasicFrameTemplateWithInset")
    -- Categories stacked top-to-bottom with thin horizontal dividers between them.
    local INNER_W = 312
    panel:SetSize(340, 700)
    panel:SetFrameStrata("HIGH")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:Hide()
    tinsert(UISpecialFrames, "CrateClerkOptions")
    if panel.TitleText then
        panel.TitleText:SetText("Options")
        ns.UseQuestFont(panel.TitleText, 16)
    end
    ns.PaintBorder(panel)

    local y = -36
    local function Heading(text, hint)
        local font = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        font:SetPoint("TOPLEFT", 14, y)
        font:SetText(text)
        ns.UseQuestFont(font, 13)
        local rowH = 18
        if hint then
            local grey = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            grey:SetPoint("TOPLEFT", font, "TOPRIGHT", 6, 0)
            grey:SetText(hint)
            grey:SetTextColor(0.45, 0.45, 0.50)
            ns.UseQuestFont(grey, 11)
            -- Cap width to the panel inset so long hints wrap instead of overlapping.
            local titleW = font:GetStringWidth() or 0
            local avail = INNER_W - titleW - 6
            if avail < 80 then avail = INNER_W end
            grey:SetWidth(avail)
            grey:SetWordWrap(true)
            grey:SetNonSpaceWrap(false)
            grey:SetJustifyH("LEFT")
            grey:SetJustifyV("TOP")
            local hintH = grey:GetStringHeight() or 12
            if hintH > 14 then rowH = math.ceil(hintH) + 6 end
        end
        y = y - rowH
        return font
    end

    local function AddDivider()
        y = y - 6
        local line = panel:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(0.5, 0.5, 0.5, 0.4)
        line:SetHeight(1)
        line:SetPoint("TOPLEFT", 14, y)
        line:SetPoint("TOPRIGHT", -14, y)
        y = y - 10
    end

    -- 1) Prices (TSM custom-price strings; default is DBRecent / dbrecent) — exclusive radios
    Heading("Prices", "TSM · Recent is the default")
    panel.recent = MakeRadioLabeled(panel, "Recent value", 12, y, function(on)
        if on then ns.db.priceSource = "dbrecent" end
    end)
    panel.market = MakeRadioLabeled(panel, "Market value", 160, y, function(on)
        if on then ns.db.priceSource = "dbmarket" end
    end)
    y = y - 26
    panel.note = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.note:SetPoint("TOPLEFT", 16, y)
    panel.note:SetWidth(INNER_W)
    panel.note:SetJustifyH("LEFT")
    ns.UseQuestFont(panel.note, 11)
    y = y - 28

    AddDivider()

    -- 2) Window
    Heading("Window")
    local slider = CreateFrame("Slider", "CrateClerkScale", panel, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", 22, y - 6)
    slider:SetWidth(230)
    slider:SetMinMaxValues(0.5, 1.5)
    slider:SetValueStep(0.05)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    if slider.Text then
        slider.Text:SetText("Scale")
        ns.UseQuestFont(slider.Text, 11)
    end
    if slider.Low then
        slider.Low:SetText("50%")
        ns.UseQuestFont(slider.Low, 10)
    end
    if slider.High then
        slider.High:SetText("150%")
        ns.UseQuestFont(slider.High, 10)
    end
    panel.scaleValue = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.scaleValue:SetPoint("TOP", slider, "BOTTOM", 0, 0)
    ns.UseQuestFont(panel.scaleValue, 11)
    slider:SetScript("OnValueChanged", function(self, value)
        if self.quiet then return end
        local stepped = math.floor((value * 20) + 0.5) / 20
        if stepped < 0.5 then stepped = 0.5 elseif stepped > 1.5 then stepped = 1.5 end
        panel.scaleValue:SetText(string.format("%d%%", stepped * 100))
        if ns.db.scale == stepped then return end
        ns.db.scale = stepped
        ns.ApplyScale()
    end)
    panel.scale = slider
    y = y - 72

    AddDivider()

    -- 3) Item tooltips
    Heading("Item tooltips", "(Shift to show maths)")
    panel.tipReward = MakeCheck(panel, "Show net reward", 12, y, function(on) ns.db.tipReward = on end)
    panel.tipPrices = MakeCheck(panel, "Show prices", 160, y, function(on) ns.db.tipPrices = on end)
    y = y - 24
    panel.tipMath = MakeCheck(panel, "Always show the maths", 12, y, function(on) ns.db.tipMath = on end)
    y = y - 28

    AddDivider()

    -- 4) Item highlights (writ icons always tint; materials gated below)
    Heading("Item highlights", "(Refer to Writs tab for legend)")
    panel.tintBagBank = MakeCheck(panel,
        "Highlight related items in bags and bank for owned writs",
        12, y,
        function(on)
            ns.db.tintBagBank = on
            if ns.RefreshItemTints then ns.RefreshItemTints(true) end
        end)
    do
        local lab = panel.tintBagBank.label
        lab:ClearAllPoints()
        lab:SetPoint("TOPLEFT", panel.tintBagBank, "TOPRIGHT", 2, -2)
        lab:SetWidth(INNER_W - 16)
        lab:SetWordWrap(true)
        lab:SetNonSpaceWrap(false)
        lab:SetJustifyH("LEFT")
        lab:SetJustifyV("TOP")
    end
    y = y - 40
    panel.tipAnyIncompleteWrit = MakeCheck(panel,
        "Include items required for unowned incomplete writs",
        12, y,
        function(on)
            ns.db.tipAnyIncompleteWrit = on
            if ns.RefreshItemTints then ns.RefreshItemTints(true) end
        end)
    do
        local lab = panel.tipAnyIncompleteWrit.label
        lab:ClearAllPoints()
        lab:SetPoint("TOPLEFT", panel.tipAnyIncompleteWrit, "TOPRIGHT", 2, -2)
        lab:SetWidth(INNER_W - 16)
        lab:SetWordWrap(true)
        lab:SetNonSpaceWrap(false)
        lab:SetJustifyH("LEFT")
        lab:SetJustifyV("TOP")
    end
    y = y - 40
    panel.highlightCompletedWrits = MakeCheck(panel,
        "Highlight items for completed writs",
        12, y,
        function(on)
            ns.db.highlightCompletedWrits = on
            if ns.RefreshItemTints then ns.RefreshItemTints(true) end
        end)
    panel.highlightCompletedWrits.label:SetWidth(INNER_W - 16)
    panel.highlightCompletedWrits.label:SetJustifyH("LEFT")
    y = y - 28

    AddDivider()

    -- 5) High value writs sparkly highlight (Tips.lua reads the same SV keys)
    Heading("High value writs sparkly highlight")
    local GREY_OFF = { 0.62, 0.60, 0.55 }

    local function TinyNum(parent)
        local edit = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
        edit:SetSize(28, 18)
        edit:SetAutoFocus(false)
        edit:SetNumeric(true)
        edit:SetMaxLetters(2)
        edit:SetJustifyH("CENTER")
        edit:SetTextInsets(3, 3, 0, 0)
        return edit
    end

    local function MakeRadio(parent, x, yy)
        local box
        local ok = pcall(function()
            box = CreateFrame("CheckButton", nil, parent, "UIRadioButtonTemplate")
        end)
        if not (ok and box) then
            box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
        end
        box:SetSize(16, 16)
        box:SetPoint("TOPLEFT", x, yy)
        return box
    end

    local function ClampInt(n, lo, hi, fallback)
        n = tonumber(n)
        if not n then return fallback end
        n = math.floor(n + 0.5)
        if n < lo then return lo end
        if n > hi then return hi end
        return n
    end

    local function TintRefresh()
        if ns.RefreshItemTints then ns.RefreshItemTints(true) end
    end

    local function SyncSparkleControls()
        local db = ns.db
        if not db then return end
        local on = db.sparkleEnabled and true or false
        local mode = db.sparkleMode == "net" and "net" or "top"
        local function setEdit(edit, enabled)
            if enabled then
                edit:Enable()
                edit:SetTextColor(1, 1, 1)
            else
                edit:Disable()
                edit:SetTextColor(GREY_OFF[1], GREY_OFF[2], GREY_OFF[3])
            end
        end
        local function setLabel(fs, enabled)
            if enabled then
                fs:SetTextColor(1, 1, 1)
            else
                fs:SetTextColor(GREY_OFF[1], GREY_OFF[2], GREY_OFF[3])
            end
        end
        if panel.sparkleModeTop then
            if on then panel.sparkleModeTop:Enable() else panel.sparkleModeTop:Disable() end
            panel.sparkleModeTop:SetChecked(mode == "top")
        end
        if panel.sparkleModeNet then
            if on then panel.sparkleModeNet:Enable() else panel.sparkleModeNet:Disable() end
            panel.sparkleModeNet:SetChecked(mode == "net")
        end
        setEdit(panel.sparkleTopPct, on and mode == "top")
        setEdit(panel.sparkleNetMoney, on and mode == "net")
        if panel.sparkleTopPrefix then setLabel(panel.sparkleTopPrefix, on and mode == "top") end
        if panel.sparkleTopSuffix then setLabel(panel.sparkleTopSuffix, on and mode == "top") end
        if panel.sparkleNetPrefix then setLabel(panel.sparkleNetPrefix, on and mode == "net") end
    end
    panel.SyncSparkleControls = SyncSparkleControls

    panel.sparkleEnabled = MakeCheck(panel, "Enabled", 12, y, function(on)
        ns.db.sparkleEnabled = on and true or false
        SyncSparkleControls()
        TintRefresh()
    end)
    panel.sparkleEnabled.label:SetWidth(INNER_W - 16)
    panel.sparkleEnabled.label:SetJustifyH("LEFT")
    y = y - 28

    -- Mode: Top N% median
    panel.sparkleModeTop = MakeRadio(panel, 16, y - 2)
    panel.sparkleTopPrefix = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.sparkleTopPrefix:SetPoint("LEFT", panel.sparkleModeTop, "RIGHT", 4, 0)
    panel.sparkleTopPrefix:SetText("Top")
    ns.UseQuestFont(panel.sparkleTopPrefix, 12)
    panel.sparkleTopPct = TinyNum(panel)
    panel.sparkleTopPct:SetPoint("LEFT", panel.sparkleTopPrefix, "RIGHT", 4, 0)
    panel.sparkleTopSuffix = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.sparkleTopSuffix:SetPoint("LEFT", panel.sparkleTopPct, "RIGHT", 2, 0)
    panel.sparkleTopSuffix:SetWidth(INNER_W - 120)
    panel.sparkleTopSuffix:SetJustifyH("LEFT")
    panel.sparkleTopSuffix:SetWordWrap(true)
    panel.sparkleTopSuffix:SetText("% median value among incomplete writs")
    ns.UseQuestFont(panel.sparkleTopSuffix, 12)
    panel.sparkleModeTop:SetScript("OnClick", function()
        ns.db.sparkleMode = "top"
        SyncSparkleControls()
        TintRefresh()
        ns.Refresh()
    end)
    local function CommitTopPct()
        local n = ClampInt(panel.sparkleTopPct:GetText(), 1, 99, ns.db.sparkleTopPct or 25)
        ns.db.sparkleTopPct = n
        panel.sparkleTopPct:SetText(tostring(n))
        TintRefresh()
    end
    panel.sparkleTopPct:SetScript("OnEnterPressed", function(self)
        CommitTopPct()
        self:ClearFocus()
    end)
    panel.sparkleTopPct:SetScript("OnEditFocusLost", CommitTopPct)
    panel.sparkleTopPct:SetScript("OnTextChanged", function(self, user)
        if not user or self.quiet then return end
        local raw = self:GetText() or ""
        local digits = raw:gsub("%D", "")
        if digits ~= raw then
            self.quiet = true
            self:SetText(digits)
            self.quiet = false
        end
    end)
    y = y - 28

    -- Mode: net profit threshold (shared money parser: 5g, 5g 30s, 30s, …)
    panel.sparkleModeNet = MakeRadio(panel, 16, y - 2)
    panel.sparkleNetPrefix = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.sparkleNetPrefix:SetPoint("LEFT", panel.sparkleModeNet, "RIGHT", 4, 0)
    panel.sparkleNetPrefix:SetText("With net profit of >=")
    ns.UseQuestFont(panel.sparkleNetPrefix, 12)
    panel.sparkleNetMoney = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    panel.sparkleNetMoney:SetSize(88, 18)
    panel.sparkleNetMoney:SetAutoFocus(false)
    panel.sparkleNetMoney:SetMaxLetters(24)
    panel.sparkleNetMoney:SetJustifyH("LEFT")
    panel.sparkleNetMoney:SetTextInsets(4, 4, 0, 0)
    panel.sparkleNetMoney:SetPoint("LEFT", panel.sparkleNetPrefix, "RIGHT", 4, 0)
    panel.sparkleModeNet:SetScript("OnClick", function()
        ns.db.sparkleMode = "net"
        SyncSparkleControls()
        TintRefresh()
        ns.Refresh()
    end)
    local function CommitNetMoney()
        local raw = (panel.sparkleNetMoney:GetText() or ""):match("^%s*(.-)%s*$") or ""
        local copper
        if raw == "" then
            copper = 3000
        else
            copper = ns.ParseMoney and ns.ParseMoney(raw)
        end
        if copper == nil then
            copper = tonumber(ns.db.sparkleNetCopper) or 3000
        end
        if copper < 0 then copper = 0 end
        ns.db.sparkleNetCopper = copper
        -- Keep legacy keys roughly in sync for older tips/docs readers.
        ns.db.sparkleNetGold = math.floor(copper / 10000)
        ns.db.sparkleNetSilver = math.floor((copper % 10000) / 100)
        panel.sparkleNetMoney.quiet = true
        panel.sparkleNetMoney:SetText(ns.FormatMoneyInput and ns.FormatMoneyInput(copper) or tostring(copper))
        panel.sparkleNetMoney.quiet = false
        TintRefresh()
    end
    panel.sparkleNetMoney:SetScript("OnEnterPressed", function(self)
        CommitNetMoney()
        self:ClearFocus()
    end)
    panel.sparkleNetMoney:SetScript("OnEditFocusLost", CommitNetMoney)
    y = y - 32

    AddDivider()

    -- 6) Gameplay
    Heading("Gameplay")
    panel.diplomatLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.diplomatLabel:SetPoint("TOPLEFT", 16, y - 2)
    panel.diplomatLabel:SetText("Diplomat legacy talent rank")
    ns.UseQuestFont(panel.diplomatLabel, 12)
    panel.diplomatRank = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    panel.diplomatRank:SetSize(18, 18)
    panel.diplomatRank:SetAutoFocus(false)
    panel.diplomatRank:SetNumeric(true)
    panel.diplomatRank:SetMaxLetters(1)
    panel.diplomatRank:SetJustifyH("CENTER")
    panel.diplomatRank:SetTextInsets(2, 2, 0, 0)
    panel.diplomatRank:SetPoint("LEFT", panel.diplomatLabel, "RIGHT", 6, 0)
    local function CommitDiplomatRank()
        local raw = panel.diplomatRank:GetText() or ""
        local n = tonumber(raw)
        if n == nil or n < 0 or n > 5 or raw:match("%D") then
            n = ns.DiplomatRank and ns.DiplomatRank() or 0
        end
        n = math.floor(n + 0.5)
        if n < 0 then n = 0 end
        if n > 5 then n = 5 end
        if ns.SetDiplomatRank then ns.SetDiplomatRank(n) end
        panel.diplomatRank.quiet = true
        panel.diplomatRank:SetText(tostring(n))
        panel.diplomatRank.quiet = false
        ns.Refresh()
    end
    panel.diplomatRank:SetScript("OnEnterPressed", function(self)
        CommitDiplomatRank()
        self:ClearFocus()
    end)
    panel.diplomatRank:SetScript("OnEditFocusLost", CommitDiplomatRank)
    panel.diplomatRank:SetScript("OnTextChanged", function(self, user)
        if not user or self.quiet then return end
        local raw = self:GetText() or ""
        local digit = raw:match("^[0-5]") or ""
        if digit ~= raw then
            self.quiet = true
            self:SetText(digit)
            self.quiet = false
        end
    end)
    y = y - 24
    panel.listedOnly = MakeCheck(panel, "Auction-listed writs only", 12, y, function(on) ns.db.listedOnly = on end)
    y = y - 24
    panel.autoHandIn = MakeCheck(panel, "Hand in sealed crates and notarized containers (hold Shift to stop)", 12, y, function(on) ns.db.autoHandIn = on end)
    panel.autoHandIn.label:SetWidth(INNER_W - 16)
    panel.autoHandIn.label:SetJustifyH("LEFT")

    panel:SetScript("OnShow", function(self)
        self:SetFrameStrata("HIGH")
        if ns.frame then self:SetFrameLevel(ns.frame:GetFrameLevel() + 5) end
        PlaceOptions(self)
        ns.SyncOptions()
    end)
    return panel
end

local function QuestColor(fs)
    ns.UseQuestFont(fs, 12)
end

function ns.SyncOptions()
    local panel = ns.frame and ns.frame.options
    local db = ns.db
    if not (panel and db) then return end
    local hasTSM = ns.UsingTSM()
    panel.recent:SetChecked(db.priceSource == "dbrecent")
    panel.market:SetChecked(db.priceSource == "dbmarket")
    if hasTSM then
        panel.recent:Enable()
        panel.market:Enable()
        QuestColor(panel.recent.label)
        QuestColor(panel.market.label)
        if db.priceSource ~= "dbrecent" and db.priceSource ~= "dbmarket" then
            panel.note:SetText("Custom TSM price: " .. db.priceSource)
        else
            panel.note:SetText("")
        end
    else
        panel.recent:Disable()
        panel.market:Disable()
        panel.recent.label:SetTextColor(0.62, 0.60, 0.55)
        panel.market.label:SetTextColor(0.62, 0.60, 0.55)
        if ns.PriceBook() == "Auctionator" then
            panel.note:SetText("Auctionator's last scan is the price source while TSM is off.")
        else
            panel.note:SetText("These TSM settings wait until TSM is loaded.")
        end
    end
    local scale = db.scale or 1
    panel.scale.quiet = true
    panel.scale:SetValue(scale)
    panel.scale.quiet = false
    panel.scaleValue:SetText(string.format("%d%%", scale * 100))
    panel.tipReward:SetChecked(db.tipReward)
    panel.tipPrices:SetChecked(db.tipPrices)
    panel.tipMath:SetChecked(db.tipMath)
    if panel.tintBagBank then
        panel.tintBagBank:SetChecked(db.tintBagBank ~= false)
    end
    if panel.tipAnyIncompleteWrit then
        panel.tipAnyIncompleteWrit:SetChecked(db.tipAnyIncompleteWrit and true or false)
    end
    if panel.highlightCompletedWrits then
        panel.highlightCompletedWrits:SetChecked(db.highlightCompletedWrits and true or false)
    end
    if panel.sparkleEnabled then
        panel.sparkleEnabled:SetChecked(db.sparkleEnabled and true or false)
        if db.sparkleMode ~= "top" and db.sparkleMode ~= "net" then
            db.sparkleMode = "top"
        end
        db.sparkleTopPct = tonumber(db.sparkleTopPct) or 25
        if db.sparkleTopPct < 1 then db.sparkleTopPct = 1 end
        if db.sparkleTopPct > 99 then db.sparkleTopPct = 99 end
        db.sparkleNetCopper = tonumber(db.sparkleNetCopper)
        if not db.sparkleNetCopper then
            local gold = tonumber(db.sparkleNetGold) or 0
            local silver = tonumber(db.sparkleNetSilver) or 30
            db.sparkleNetCopper = gold * 10000 + silver * 100
        end
        if db.sparkleNetCopper < 0 then db.sparkleNetCopper = 0 end
        if panel.sparkleTopPct then
            panel.sparkleTopPct.quiet = true
            panel.sparkleTopPct:SetText(tostring(db.sparkleTopPct))
            panel.sparkleTopPct.quiet = false
        end
        if panel.sparkleNetMoney then
            panel.sparkleNetMoney.quiet = true
            panel.sparkleNetMoney:SetText(ns.FormatMoneyInput and ns.FormatMoneyInput(db.sparkleNetCopper) or "")
            panel.sparkleNetMoney.quiet = false
        end
        if panel.SyncSparkleControls then panel.SyncSparkleControls() end
    end
    panel.listedOnly:SetChecked(db.listedOnly)
    if panel.diplomatRank then
        if ns.EnsureDiplomatRankSeeded then ns.EnsureDiplomatRankSeeded() end
        local rank = ns.DiplomatRank and ns.DiplomatRank() or 0
        panel.diplomatRank.quiet = true
        panel.diplomatRank:SetText(tostring(rank))
        panel.diplomatRank.quiet = false
    end
    panel.autoHandIn:SetChecked(db.autoHandIn)
end

local grid

local function EnsureRow(index)
    local row = grid.rows[index]
    if row then return row end
    row = CreateFrame("Button", nil, grid.content)
    row:SetSize(WIDTH, ROW_H)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_H)
    local stripe = row:CreateTexture(nil, "BACKGROUND", nil, 0)
    stripe:SetAllPoints()
    -- Soft alternate rows; kept under status tint so writ colors stay visible.
    stripe:SetColorTexture(0.12, 0.12, 0.14, (index % 2 == 0) and 0.45 or 0)
    row.stripe = stripe
    -- ARTWORK above stripe BACKGROUND so status wash stays visible on writ rows.
    local tint = row:CreateTexture(nil, "ARTWORK", nil, 0)
    tint:SetAllPoints()
    tint:Hide()
    row.tint = tint
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.check:SetSize(16, 16)
    row.check:SetPoint("LEFT", 6, 0)
    row.check:SetScript("OnClick", function(self)
        local record = row.record
        if not record then return end
        local page = ns.db.page
        local key = page == "writs" and (record.writID or ns.WritKey(record.order)) or record.crate.id
        if key then ns.SetSkipped(page, key, self:GetChecked() and true or false) end
        ns.Refresh()
    end)
    row.check:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Skip", 1, 1, 1)
        GameTooltip:AddLine("Tick to leave this row out of the other costs.", 0.85, 0.85, 0.85, true)
        GameTooltip:Show()
    end)
    row.check:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.cells = {}
    for i = 1, 12 do
        local font = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        ns.UseQuestFont(font, 12)
        font:SetWordWrap(false)
        row.cells[i] = font
    end
    row:SetScript("OnEnter", function(self) ShowRowTip(self) end)
    row:SetScript("OnLeave", function(self)
        if tipRow == self then tipRow = nil end
        GameTooltip:Hide()
    end)
    row:RegisterForClicks("LeftButtonUp")
    row:SetScript("OnClick", function(self)
        local record = self.record
        if not record then return end
        local page = ns.db.page

        if IsControlKeyDown() and not IsShiftKeyDown() and not IsAltKeyDown() then
            local id, name = RowLinkTarget(page, record, true)
            if not id then return end
            -- TSM: Ctrl always links the related item in chat only.
            if ns.PriceBook and ns.PriceBook() == "TSM" then
                ns.LinkItemInChat(id, name)
            else
                ns.InsertItemLink(id, name)
            end
            return
        end

        if IsShiftKeyDown() and not IsControlKeyDown() and not IsAltKeyDown() then
            if ns.PriceBook and ns.PriceBook() == "TSM" then
                -- Chat focused → link writ/crate; else TSM Shopping for primary + related.
                if ns.ChatEditFocused and ns.ChatEditFocused() then
                    local id, name = RowLinkTarget(page, record, false)
                    if id then ns.LinkItemInChat(id, name) end
                else
                    ns.RunShopping(ns.ShoppingNames(page, record))
                end
            else
                local id, name = RowLinkTarget(page, record, false)
                if id then ns.InsertItemLink(id, name) end
            end
        end
    end)
    grid.rows[index] = row
    return row
end

local function PlaceCells(row, cols)
    local x = 0
    for i, col in ipairs(cols) do
        local font = row.cells[i]
        font:ClearAllPoints()
        font:SetPoint("LEFT", x + 2, 0)
        font:SetWidth(col.width - 4)
        font:SetJustifyH(col.justify or "RIGHT")
        font:SetText("")
        font:Show()
        x = x + col.width
    end
    for i = #cols + 1, #row.cells do row.cells[i]:Hide() end
    row:SetWidth(x)
end

local function Cell(row, cols, key)
    for i, col in ipairs(cols) do
        if col.key == key then return row.cells[i] end
    end
end

local function PaintCrate(row, cols, record, best, level)
    local name = MarkBest(record.crate.name, record.each and record.each == best)
    Cell(row, cols, "name"):SetText(name)
    local levelText = tostring(record.level)
    if level < record.level then levelText = "|cffff6a62" .. levelText .. "|r" end
    Cell(row, cols, "level"):SetText(levelText)
    Cell(row, cols, "bags"):SetText(CountText(record.bags))
    Cell(row, cols, "empty"):SetText(Money(record.empty))
    local fill = record.best and format("%dx %s", record.best.count, record.best.label) or "|cffb4b4bcno prices|r"
    Cell(row, cols, "fillName"):SetText(fill)
    Cell(row, cols, "fill"):SetText(Money(record.fill))
    Cell(row, cols, "favor"):SetText(record.favor or UNKNOWN)
    Cell(row, cols, "coin"):SetText(record.coin and Money(record.coin) or UNKNOWN)
    local each = (record.net and not record.favor) and UNKNOWN or Money(record.each)
    Cell(row, cols, "each"):SetText(each)
end

local function PaintWrit(row, cols, record, best)
    local order = record.order
    local itemName = ns.ItemLabel(order.item, order.label) or order.label
    local label = order.count > 1 and format("%s (x%d)", itemName, order.count) or itemName
    Cell(row, cols, "name"):SetText(MarkBest(label, record.each and record.each == best))
    Cell(row, cols, "trade"):SetText(order.trade)
    Cell(row, cols, "rank"):SetText(order.rank)
    Cell(row, cols, "writs"):SetText(CountText(record.writs))
    Cell(row, cols, "items"):SetText(CountText(record.items))
    Cell(row, cols, "writ"):SetText(Money(record.writ))
    Cell(row, cols, "materials"):SetText(Money(record.materials))
    Cell(row, cols, "sum"):SetText(Money(record.sum, true))
    Cell(row, cols, "rep"):SetText(record.rep or DIM)
    Cell(row, cols, "each"):SetText(Money(record.each))
end

local function PaintReceipt(row, cols, record, best)
    Cell(row, cols, "name"):SetText(MarkBest(record.crate.name, record.each and record.each == best))
    Cell(row, cols, "rank"):SetText(record.crate.tier)
    Cell(row, cols, "bags"):SetText(CountText(record.bags))
    Cell(row, cols, "empty"):SetText(Money(record.empty))
    Cell(row, cols, "receipt"):SetText(Money(record.receipt))
    Cell(row, cols, "coin"):SetText(Money(record.coin))
    Cell(row, cols, "net"):SetText(Money(record.net))
    Cell(row, cols, "rep"):SetText(record.rep or DIM)
    Cell(row, cols, "each"):SetText(Money(record.each))
end

local function ShowWarning(text)
    grid.warning:SetText(text or "")
    grid.warning:SetShown(text ~= nil)
    grid.scroll:SetShown(text == nil)
end

-- Shared header buttons are reused across tabs (Crates/Receipts both use slot 10
-- for the cost column). Always force gold unless col.warn — tip alone must not
-- drive color, and leftover orange from Cost per rep* must not stick on Per favor.
local HEADER_GOLD = { 1, 0.82, 0 }
local HEADER_WARN = { 1, 0.5, 0 } -- |cffff8000

local function PaintHeaderLabel(label, title, warn, justify)
    if not label then return end
    -- Font first (UseQuestFont also paints cream), then text, then final color.
    ns.UseQuestFont(label, 12)
    label:SetJustifyH(justify or "RIGHT")
    label:SetText(title or "")
    local c = warn and HEADER_WARN or HEADER_GOLD
    label:SetTextColor(c[1], c[2], c[3])
end

local function LayoutHeaders(page)
    local cols = PAGES[page]
    local sortKey = ns.db.sort[page]
    local x = 0
    for i, col in ipairs(cols) do
        local header = grid.headers[i]
        header:Show()
        header:ClearAllPoints()
        header:SetPoint("TOPLEFT", x, 0)
        header:SetSize(col.width, HEAD_H)
        local title = col.title
        if col.sort and col.sort == sortKey then
            title = title .. (ns.SortRising(page) and " ^" or " v")
        end
        local warn = col.warn and true or false
        -- Color after font+text every layout (tab switch / sort / refresh).
        PaintHeaderLabel(header.label, title, warn, col.justify or "RIGHT")
        header.sortKey = col.sort
        header.tip = col.tip
        header.warn = warn
        x = x + col.width
    end
    for i = #cols + 1, #grid.headers do
        local header = grid.headers[i]
        header:Hide()
        header.tip = nil
        header.warn = false
        -- Reset so a later Show cannot inherit Cost per rep* orange.
        PaintHeaderLabel(header.label, "", false, "RIGHT")
    end
end

local PAGE_INDEX = { crates = 1, writs = 2, receipts = 3, plan = 4 }

-- Bottom tabs use the news-window border slices. Shorter than the old character
-- tabs, one shared width wide enough for the longest label. They sit a little
-- below the frame and draw behind it, the same way news tabs sit behind the
-- splash. The top still tucks under the window border. Active face is a bit
-- brighter with a gold label.
local MAIN_TAB_H = 36
local MAIN_TAB_OVERLAP = 12
local MAIN_TAB_DROP = 8
local MAIN_TAB_GAP = -10
local MAIN_TAB_EDGE = 14
local MAIN_TAB_BORDER = "Interface\\AddOns\\CrateClerk\\media\\Border"

local function BuildMainTabFace(tab)
    if tab.clerkFace then return end
    local u0, u1, u2, u3 = 0, 7 / 16, 9 / 16, 1
    local parts = {}
    local function piece(coords)
        local tex = tab:CreateTexture(nil, "BACKGROUND")
        tex:SetTexture(MAIN_TAB_BORDER)
        if tex.SetHorizTile then tex:SetHorizTile(false) end
        if tex.SetVertTile then tex:SetVertTile(false) end
        tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        tex:SetVertexColor(1, 1, 1)
        tex.clerkTab = true
        parts[#parts + 1] = tex
        return tex
    end
    local bl = piece({ u0, u1, u2, u3 })
    bl:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 0, 0)
    bl:SetSize(MAIN_TAB_EDGE, MAIN_TAB_EDGE)
    local br = piece({ u2, u3, u2, u3 })
    br:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", 0, 0)
    br:SetSize(MAIN_TAB_EDGE, MAIN_TAB_EDGE)
    local bottom = piece({ u1, u2, u2, u3 })
    bottom:SetPoint("TOPLEFT", bl, "TOPRIGHT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT", 0, 0)
    local left = piece({ u0, u1, u1, u2 })
    left:SetPoint("TOPLEFT", tab, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT", 0, 0)
    local right = piece({ u2, u3, u1, u2 })
    right:SetPoint("TOPRIGHT", tab, "TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMLEFT", br, "TOPLEFT", 0, 0)
    local center = piece({ u1, u2, u1, u2 })
    center:SetPoint("TOPLEFT", tab, "TOPLEFT", MAIN_TAB_EDGE, 0)
    center:SetPoint("BOTTOMRIGHT", br, "TOPLEFT", 0, 0)
    tab.clerkParts = parts
    tab.clerkFace = true
end

-- Launch width of every bottom tab. First paint uses the 108px text floor
-- ("Plan and buy" before the font has been drawn). 152 added the two 14px
-- corners and 16px of side padding on top of that, and PanelTemplates_TabResize
-- adds another 20 once the font is on screen. Neither belongs in the tab.
-- 4px of side inset keeps the label off the edges; the corners stay 14px art.
local MAIN_TAB_W = 108

local function MainTabWidth()
    return MAIN_TAB_W
end

local function MainTabLabelBox(width)
    return math.max(width - 8, 24)
end

local function FitMainTabLabel(tab, width)
    local text = tab.GetFontString and tab:GetFontString()
    if not text then return end
    text:ClearAllPoints()
    text:SetPoint("CENTER", tab, "CENTER", 0, 1)
    text:SetWordWrap(false)
    text:SetJustifyH("CENTER")
    -- Font first, then the box. SetFont after SetWidth drops the constraint,
    -- and the button then grows to the laid-out string.
    ns.UseQuestFont(text, 12)
    text:SetWidth(MainTabLabelBox(width))
    local selected = PAGE_INDEX[ns.db and ns.db.page or "crates"] or 1
    if tab:GetID() == selected then
        text:SetTextColor(1, 0.82, 0)
    else
        text:SetTextColor(1, 0.965, 0.878)
    end
end

-- PanelTemplates_TabResize (and any later SetWidth) must not stick.
local function HoldMainTabWidth(frame, tab)
    if tab._clerkHold then return end
    tab._clerkHold = true
    tab:UnregisterAllEvents()
    tab:SetScript("OnEvent", nil)
    tab:SetScript("OnShow", nil)
    tab:HookScript("OnSizeChanged", function(self)
        local width = frame.mainTabWidth
        if not width or self._clerkSizing then return end
        local w, h = self:GetWidth(), self:GetHeight()
        if math.abs((w or 0) - width) < 0.5 and math.abs((h or 0) - MAIN_TAB_H) < 0.5 then
            return
        end
        self._clerkSizing = true
        FitMainTabLabel(self, width)
        self:SetSize(width, MAIN_TAB_H)
        self._clerkSizing = false
    end)
end

local function StackMainTabs(frame)
    local host = frame and frame.tabHost
    if not host then return end
    local level = frame:GetFrameLevel() or 1
    host:SetFrameStrata(frame:GetFrameStrata() or "HIGH")
    host:SetFrameLevel(math.max(level - 8, 0))
    host:SetScale(frame:GetScale() or 1)
end

local function PaintTabs(frame)
    if not (frame and frame.tabs) then return end
    local selected = PAGE_INDEX[ns.db and ns.db.page or "crates"] or 1
    local width = frame.mainTabWidth or MainTabWidth()
    frame.mainTabWidth = width
    StackMainTabs(frame)
    for i, tab in ipairs(frame.tabs) do
        BuildMainTabFace(tab)
        if frame.tabHost then
            tab:SetFrameLevel((frame.tabHost:GetFrameLevel() or 1) + i)
        end
        local regions = { tab:GetRegions() }
        for n = 1, #regions do
            local region = regions[n]
            if region.GetObjectType and region:GetObjectType() == "Texture" and not region.clerkTab then
                region:Hide()
            end
        end
        local active = i == selected
        local tint = active and 1.4 or 1
        local parts = tab.clerkParts
        if parts then
            for n = 1, #parts do
                parts[n]:SetVertexColor(tint, tint, tint, 1)
                parts[n]:Show()
            end
        end
        FitMainTabLabel(tab, width)
        -- After the label. A font change above can resize the button.
        tab:SetSize(width, MAIN_TAB_H)
    end
end

function ns.UpdateHiredWarn()
    local frame = ns.frame
    local warn = frame and frame.hiredWarn
    if not warn then return end
    -- Never on Plan and buy; sheet tabs only (Crates / Writs / Receipts).
    local page = ns.db and ns.db.page
    if page == "plan" then
        warn:Hide()
        return
    end
    local show = ns.TradeQuestWarningNeeded and ns.TradeQuestWarningNeeded()
    warn:SetShown(show and true or false)
end

function ns.Refresh()
    local frame = ns.frame
    if not (frame and frame:IsShown() and ns.db) then return end
    if frame.TitleText then ns.UseQuestFont(frame.TitleText, 16) end
    if ns.UpdateHiredWarn then ns.UpdateHiredWarn() end
    local page = ns.db.page or "crates"
    if page ~= "plan" and not PAGES[page] then page = "crates" end
    ns.db.page = page
    if page ~= "plan" and ns.EnsureDefaultSort then ns.EnsureDefaultSort(page) end
    if PanelTemplates_SetTab then pcall(PanelTemplates_SetTab, frame, PAGE_INDEX[page] or 1) end

    local onPlan = page == "plan"
    local onWrits, onReceipts = page == "writs", page == "receipts"
    frame.legend:SetShown(onWrits and not onPlan)
    frame.receiptNote:SetShown(onReceipts and not onPlan)
    if frame.clearBtn then frame.clearBtn:SetShown(not onPlan) end
    local book = ns.PriceBook()
    local nativeEmpty = book == "Native" and not ns.HasNativePrices()
    if frame.scanBtn then
        frame.scanBtn:SetShown(book == "Native")
    end
    if frame.recommend then
        frame.recommend:SetShown(book == "Native")
    end
    if ns.ShowPlanPage then
        local ok, err = pcall(ns.ShowPlanPage, onPlan)
        if not ok then ns.Say("|cffff4040Plan tab error:|r " .. tostring(err)) end
    end
    if frame.updateBtn then
        if onPlan then
            frame.updateBtn:SetText("Clear")
        else
            frame.updateBtn:SetText("Update")
        end
    end
    if frame.filterBox then
        frame.filterBox:SetShown(not onPlan)
        SyncFilterHint(frame)
    end
    if frame.showCompleted then
        frame.showCompleted:SetShown(onWrits and not onPlan)
        if onWrits then
            frame.showCompleted:SetChecked(ns.db.showCompletedWrits and true or false)
        end
    end
    if onPlan then
        grid:Hide()
        ShowWarning(nil)
        if frame.centerScan then frame.centerScan:Hide() end
        frame.balance:SetText("")
        frame.ready:Hide()
        if book == "TSM" then
            frame.status:SetText("Price source: TSM " .. (ns.db.priceSource or ""))
        elseif book == "Auctionator" then
            frame.status:SetText("Price source: Auctionator scan")
        elseif book == "Native" then
            frame.status:SetText(ns.NativeScanIdleStatus and ns.NativeScanIdleStatus() or "No AH scan yet")
        end
        if ns.UpdateNativeScanUI then ns.UpdateNativeScanUI() end
        PaintTabs(frame)
        return
    end
    if frame.bankNote then frame.bankNote:Hide() end
    grid:Show()
    local cols = PAGES[page]
    LayoutHeaders(page)
    local topY = -36
    if onWrits or onReceipts then
        topY = -52
    end
    if frame.filterBox then
        frame.filterBox:ClearAllPoints()
        frame.filterBox:SetPoint("TOPLEFT", 16, topY)
        if frame.showCompleted and onWrits then
            frame.showCompleted:ClearAllPoints()
            frame.showCompleted:SetPoint("LEFT", frame.filterBox, "RIGHT", 12, 0)
        end
        topY = topY - (FILTER_H + 2)
    end
    -- Keep the sheet below the HiredWarn when it is showing (right-side content band).
    local warn = frame.hiredWarn
    if warn and warn:IsShown() then
        local warnBottom = -36 - (warn.size or 77) - 4
        if topY > warnBottom then topY = warnBottom end
    end
    grid:ClearAllPoints()
    grid:SetPoint("TOPLEFT", 16, topY)
    grid:SetPoint("BOTTOMRIGHT", -10, 52)

    local rows, priced
    local favorEach
    if onWrits then
        rows, priced = ns.WritRows()
    elseif onReceipts then
        rows, priced, favorEach = ns.ReceiptRows()
    else
        rows = ns.CrateRows()
        priced = false
        for _, row in ipairs(rows) do
            if row.empty or row.best then
                priced = true
                break
            end
        end
    end
    if book == "Native" then
        priced = ns.HasNativePrices()
    end

    local blocked
    if nativeEmpty then
        blocked = "Please open the AH and make the first scan. The item prices will be scanned and saved for later reference. However, either TradeSkillMaster or Auctionator addon is recommended."
    elseif not priced then
        if book == "TSM" then
            blocked = "TSM is loaded and has no prices yet. Sync the desktop app, or scan the auction house. Disable TSM to use CrateClerk's AH scan."
        elseif book == "Auctionator" then
            blocked = "Auctionator has no prices yet. Run a full auction scan. Disable Auctionator to use CrateClerk's AH scan."
        end
    elseif onWrits and #rows == 0 then
        blocked = "No writs have an auction price yet. Untick Auction-listed writs only in Options."
    end
    ShowWarning(blocked)
    if frame.centerScan then
        frame.centerScan:SetShown(nativeEmpty and not onPlan)
        if nativeEmpty then
            frame.centerScan:SetFrameLevel((grid:GetFrameLevel() or 1) + 21)
            if ns.AuctionHouseOpen() and not ns.IsNativeScanning() then
                frame.centerScan:Enable()
            else
                frame.centerScan:Disable()
            end
        end
    end

    local best = BestEach(rows)
    local level = UnitLevel("player") or 1
    local byTitle = onWrits and ns.QuestsForWrits() or nil
    local readyRep = 0
    if onWrits then
        for _, record in ipairs(rows) do
            local status = ns.WritStatus(record.order, byTitle)
            if status == "ready" and not record.skipped and record.rep then
                readyRep = readyRep + record.rep
            end
        end
    end
    local paintRows = blocked and {} or VisibleRows(page, rows, FilterNeedle(frame))
    if not blocked then
        for i, record in ipairs(paintRows) do
            local row = EnsureRow(i)
            row.record = record
            PlaceCells(row, cols)
            row.check:SetChecked(record.skipped and true or false)
            local alpha = record.skipped and 0.4 or 1
            for _, font in ipairs(row.cells) do font:SetAlpha(alpha) end
            if onWrits then
                PaintWrit(row, cols, record, best)
                local kind = WritRowTintKind(record.order, byTitle, record.writs)
                local r, g, b, a = WritRowTintColor(kind)
                if r then
                    row.tint:SetColorTexture(r, g, b, a)
                    row.tint:Show()
                    if row.stripe then row.stripe:Hide() end
                else
                    row.tint:Hide()
                    if row.stripe then row.stripe:Show() end
                end
            else
                row.tint:Hide()
                if row.stripe then row.stripe:Show() end
                if onReceipts then PaintReceipt(row, cols, record, best) else PaintCrate(row, cols, record, best, level) end
            end
            row:Show()
        end
    end
    local shown = #paintRows
    for i = shown + 1, #grid.rows do
        grid.rows[i].record = nil
        grid.rows[i]:Hide()
    end
    grid.content:SetHeight(math.max(shown * ROW_H, 1))
    grid.content:SetWidth(WIDTH)

    local favor = ns.FavorOnHand()
    if onWrits then
        frame.balance:SetText("Sealed writ: " .. Money(ns.PriceOf(ns.SEALED_WRIT)))
        frame.ready:SetText("Ready: +" .. ns.Grouped(readyRep) .. " rep")
        frame.ready:Show()
    elseif onReceipts then
        local receipts = favor and math.floor(favor / ns.RECEIPT_FAVOR) or nil
        frame.balance:SetText(format("On hand: %s Favor, %s stamps, %s a stamp",
            favor or "?", receipts or "?", Money(favorEach)))
        frame.ready:Hide()
    else
        frame.balance:SetText("On hand: " .. (favor or "?") .. " Favor")
        frame.ready:Hide()
    end
    if not ns.CanBuyReceipts() and onReceipts then
        frame.receiptNote:SetText("|cffff8a80Needs Friendly or better.|r  Buy the receipt from the vendor. Leave the crate empty.")
    elseif onReceipts then
        frame.receiptNote:SetText("Buy the receipt from the vendor. Leave the crate empty.")
    end

    if book == "TSM" then
        frame.status:SetText("Price source: TSM " .. (ns.db.priceSource or ""))
    elseif book == "Auctionator" then
        frame.status:SetText("Price source: Auctionator scan")
    elseif book == "Native" then
        frame.status:SetText(ns.NativeScanIdleStatus and ns.NativeScanIdleStatus() or "No AH scan yet")
    end
    if ns.UpdateHandButton then ns.UpdateHandButton(page) end
    if ns.UpdateNativeScanUI then ns.UpdateNativeScanUI() end
    PaintTabs(frame)
end

function ns.UpdateNativeScanUI()
    local frame = ns.frame
    if not frame then return end
    local native = ns.PriceBook() == "Native"
    local open = ns.AuctionHouseOpen()
    local busy = ns.IsNativeScanning and ns.IsNativeScanning()
    if frame.scanBtn then
        if native and open and not busy then frame.scanBtn:Enable() else frame.scanBtn:Disable() end
    end
    if frame.centerScan and frame.centerScan:IsShown() then
        if open and not busy then frame.centerScan:Enable() else frame.centerScan:Disable() end
    end
    if frame.recommend then frame.recommend:SetShown(native) end
    if ns.PlaceHandButton then ns.PlaceHandButton() end
end

function ns.Toggle()
    if not ns.db then return end
    if not ns.frame then ns.BuildWindow() end
    if ns.frame:IsShown() then ns.frame:Hide() else ns.frame:Show() end
end

function ns.BuildWindow()
    local frame = CreateFrame("Frame", "CrateClerkFrame", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(WIDTH + 16 + 10 + SCROLL_W, 520)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if self.options and self.options:IsShown() then PlaceOptions(self.options) end
    end)
    frame:SetClampedToScreen(true)
    frame:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
    -- Room below the frame so the lower tabs stay on screen.
    frame:SetClampRectInsets(0, 0, 0, -(MAIN_TAB_H - (MAIN_TAB_OVERLAP - MAIN_TAB_DROP)))
    tinsert(UISpecialFrames, "CrateClerkFrame")
    if frame.TitleText then
        frame.TitleText:SetText("CrateClerk")
    else
        local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        title:SetPoint("TOP", 0, -5)
        title:SetText("CrateClerk")
        ns.UseQuestFont(title, 16)
    end
    if frame.TitleText then ns.UseQuestFont(frame.TitleText, 16) end
    ns.PaintBorder(frame)

    -- Trade-post intro quests warning: content band above the table, right side (not the close button).
    do
        local HIRED_WARN_SIZE = 77 -- 96 × 0.8, rounded
        local warn = CreateFrame("Button", "CrateClerkHiredWarn", frame)
        warn:SetSize(HIRED_WARN_SIZE, HIRED_WARN_SIZE)
        -- Under upper content edge (~title bar), above the sheet; clear of CloseButton.
        warn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -36)
        warn:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
        warn:EnableMouse(true)
        local tex = warn:CreateTexture(nil, "OVERLAY")
        tex:SetAllPoints()
        tex:SetTexture("Interface\\AddOns\\CrateClerk\\media\\HiredWarn")
        warn.icon = tex
        warn.size = HIRED_WARN_SIZE

        local function BoldName(name)
            return "|cffffd200" .. tostring(name) .. "|r"
        end

        -- First GameTooltip line often uses header font; match it to the body line font.
        local function MatchFirstLineToBody()
            local tip = GameTooltip
            local tipName = tip and tip.GetName and tip:GetName()
            if not tipName then return end
            local first = _G[tipName .. "TextLeft1"]
            local body = _G[tipName .. "TextLeft2"]
            if not (first and body and body.GetFont) then return end
            local font, size, flags = body:GetFont()
            if font then first:SetFont(font, size, flags) end
        end

        -- Forever AddLine strips |Hitem (leaves the bare name). Re-apply on the FontString after Show.
        local pendingLinkLine, pendingLinkText

        local function SealedWritChatLink(itemID, label)
            itemID = tonumber(itemID)
            if not itemID or not label then return nil end
            local real = ns.ItemLink and ns.ItemLink(itemID, label)
            if real and tostring(real):find("|Hitem:", 1, true) then
                return real
            end
            -- Rare (blue). Forever prefers |cnIQx|; keep classic hex as a second fallback flavor.
            return format("|cnIQ3|Hitem:%d::::::::::::::::::::|h[%s]|h|r", itemID, label)
        end

        local function ForceTipLineHyperlink(lineIndex, fullText)
            if not (lineIndex and fullText) then return end
            local tipName = GameTooltip and GameTooltip.GetName and GameTooltip:GetName()
            local fs = tipName and _G[tipName .. "TextLeft" .. lineIndex]
            if not fs then return end
            fs:SetText(fullText)
            -- Confirm |Hitem survived (AddLine must not be the final authority for this line).
            local got = fs.GetText and fs:GetText() or ""
            if not tostring(got):find("|Hitem:", 1, true) then
                fs:SetText(fullText)
            end
        end

        local function TipHired()
            GameTooltip:AddLine("Quest " .. BoldName("You're Hired!") .. " is not completed. Visit the trade post carrying the required materials:", 1, 1, 1, true)
            GameTooltip:AddLine("Objective:", 1, 1, 1)
            GameTooltip:AddLine("Turn any 3 filled Waylaid Crates.", 0.9, 0.9, 0.9, true)
            GameTooltip:AddLine("Rewards:", 1, 1, 1)
            local hiredRep = (ns.RepOf and ns.YOURE_HIRED and ns.RepOf(ns.YOURE_HIRED.rep or 3000))
                or (ns.YOURE_HIRED and ns.YOURE_HIRED.rep) or 3000
            GameTooltip:AddLine("- " .. (ns.Grouped and ns.Grouped(hiredRep) or hiredRep) .. " reputation", 0.9, 0.9, 0.9)
            GameTooltip:AddLine("- 25 Merchant's Favor", 0.9, 0.9, 0.9)
            GameTooltip:AddLine("- Sealed Journeyman Writ", 0.9, 0.9, 0.9)
        end

        local function TipDeliveries()
            GameTooltip:AddLine("Quest " .. BoldName("Special Deliveries") .. " is not completed.", 1, 1, 1, true)
            GameTooltip:AddLine("Objective:", 1, 1, 1)
            GameTooltip:AddLine("Fulfill 3 Craftsman's Writs.", 0.9, 0.9, 0.9, true)
            GameTooltip:AddLine(BoldName("It's retroactive") .. " - if 3 writs were completed after the December 8/9 change, they will be counted here!", 1, 1, 1, true)
            GameTooltip:AddLine("Rewards:", 1, 1, 1)
            local delivRep = (ns.RepOf and ns.SPECIAL_DELIVERIES and ns.RepOf(ns.SPECIAL_DELIVERIES.rep or 4000))
                or (ns.SPECIAL_DELIVERIES and ns.SPECIAL_DELIVERIES.rep) or 4000
            GameTooltip:AddLine("- " .. (ns.Grouped and ns.Grouped(delivRep) or delivRep) .. " reputation", 0.9, 0.9, 0.9)
            GameTooltip:AddLine("- 30 Merchant's Favor", 0.9, 0.9, 0.9)
            local label = ns.SealedWritTipLabel and select(1, ns.SealedWritTipLabel())
            if label then
                local _, rank = ns.BestSealedWritChoice and ns.BestSealedWritChoice()
                local info = rank and ns.SEALED_WRIT_BY_RANK and ns.SEALED_WRIT_BY_RANK[rank]
                if not info and ns.SEALED_WRIT_BY_RANK then
                    for _, row in pairs(ns.SEALED_WRIT_BY_RANK) do
                        if row.label == label then info = row break end
                    end
                end
                local itemID = info and info.id
                local link = itemID and SealedWritChatLink(itemID, label)
                if link then
                    -- Body grey via |c codes (not AddLine rgb) so the item keeps quality color + brackets.
                    local painted = "|cffe6e6e6- Choose |r" .. link .. "|cffe6e6e6 for best expected value based on current prices|r"
                    GameTooltip:AddLine(painted, 1, 1, 1, true)
                    pendingLinkLine = GameTooltip:NumLines()
                    pendingLinkText = painted
                else
                    GameTooltip:AddLine("- Choose " .. tostring(label) .. " for best expected value based on current prices", 0.9, 0.9, 0.9, true)
                end
            else
                GameTooltip:AddLine("Your choice of a Sealed Journeyman, Expert, or Artisan Writ.", 1, 1, 1, true)
                GameTooltip:AddLine("Update the prices so the best value choice can be calculated.", 1, 0.25, 0.25, true)
            end
        end

        warn:SetScript("OnEnter", function(self)
            pendingLinkLine, pendingLinkText = nil, nil
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            if GameTooltip.SetHyperlinksEnabled then
                GameTooltip:SetHyperlinksEnabled(true)
            end
            local hiredOpen = ns.YoureHiredDone and not ns.YoureHiredDone()
            local delivOpen = ns.SpecialDeliveriesDone and not ns.SpecialDeliveriesDone()
            if hiredOpen then TipHired() end
            if hiredOpen and delivOpen then GameTooltip:AddLine(" ") end
            if delivOpen then TipDeliveries() end
            GameTooltip:Show()
            MatchFirstLineToBody()
            -- AddLine strips |Hitem on Forever; FontString:SetText keeps the chat-style link.
            ForceTipLineHyperlink(pendingLinkLine, pendingLinkText)
        end)
        warn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        warn:Hide()
        frame.hiredWarn = warn
    end

    frame.legend = CreateFrame("Frame", nil, frame)
    frame.legend:SetHeight(16)
    frame.legend:SetPoint("TOPLEFT", 16, -36)
    frame.legend:SetPoint("TOPRIGHT", -16, -36)
    -- Colors from ns.WRIT_TINT (Tips.lua); fall back if Tips failed to load.
    local legendFallback = {
        green = { 0.30, 0.95, 0.45 },
        yellow = { 1.00, 0.92, 0.18 },
        orange = { 1.00, 0.55, 0.08 },
        red = { 0.95, 0.22, 0.22 },
    }
    local legend = {
        { "green", "Completed" },
        { "yellow", "Item in bags" },
        { "orange", "Item in bank" },
        { "red", "Item missing" },
    }
    local previous
    for _, entry in ipairs(legend) do
        local kind, text = entry[1], entry[2]
        local color = (ns.WRIT_TINT and ns.WRIT_TINT[kind]) or legendFallback[kind]
        local swatch = frame.legend:CreateTexture(nil, "ARTWORK")
        swatch:SetSize(12, 10)
        if previous then swatch:SetPoint("LEFT", previous, "RIGHT", 14, 0) else swatch:SetPoint("LEFT", 0, 0) end
        swatch:SetColorTexture(color[1], color[2], color[3], 0.9)
        local label = frame.legend:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("LEFT", swatch, "RIGHT", 4, 0)
        label:SetText(text)
        ns.UseQuestFont(label, 11)
        previous = label
    end
    frame.legend:Hide()

    frame.receiptNote = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.receiptNote:SetPoint("TOPLEFT", 16, -36)
    frame.receiptNote:Hide()
    ns.UseQuestFont(frame.receiptNote, 11)

    local filter = CreateFrame("EditBox", "CrateClerkFilter", frame, "InputBoxTemplate")
    filter:SetAutoFocus(false)
    filter:SetSize(260, FILTER_H)
    filter:SetPoint("TOPLEFT", 16, -36)
    filter:SetMaxLetters(64)
    filter:SetTextInsets(8, 8, 0, 0)
    filter:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    filter:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    filter:SetScript("OnTextChanged", function()
        SyncFilterHint(frame)
        if ns.db and ns.db.page ~= "plan" then ns.Refresh() end
    end)
    filter:SetScript("OnEditFocusGained", function() SyncFilterHint(frame) end)
    filter:SetScript("OnEditFocusLost", function() SyncFilterHint(frame) end)
    local filterHint = filter:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    filterHint:SetPoint("LEFT", 10, 0)
    filterHint:SetPoint("RIGHT", -10, 0)
    filterHint:SetJustifyH("LEFT")
    filterHint:SetText(FILTER_HINT)
    ns.UseQuestFont(filterHint, 11)
    filterHint:SetTextColor(0.55, 0.55, 0.6)
    frame.filterBox = filter
    frame.filterHint = filterHint
    SyncFilterHint(frame)

    -- Writs tab: show completed rows (green). Account-wide setting.
    local showDone = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    showDone:SetSize(22, 22)
    local showDoneLabel = showDone:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    showDoneLabel:SetPoint("LEFT", showDone, "RIGHT", 2, 0)
    showDoneLabel:SetText("Show completed writs")
    ns.UseQuestFont(showDoneLabel, 11)
    showDone.label = showDoneLabel
    showDone:SetScript("OnClick", function(self)
        if not ns.db then return end
        ns.db.showCompletedWrits = self:GetChecked() and true or false
        ns.Refresh()
    end)
    showDone:Hide()
    frame.showCompleted = showDone

    grid = CreateFrame("Frame", nil, frame)
    grid:SetPoint("TOPLEFT", 16, -36)
    grid:SetPoint("BOTTOMRIGHT", -10, 52)
    grid.headers = {}
    grid.rows = {}
    for i = 1, 12 do
        local header = CreateFrame("Button", nil, grid)
        header:SetHeight(HEAD_H)
        local label = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetAllPoints()
        header.label = label
        header:SetScript("OnClick", function(self)
            if not self.sortKey then return end
            ns.ChooseSort(ns.db.page, self.sortKey)
            ns.Refresh()
        end)
        header:SetScript("OnEnter", function(self)
            if not self.tip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(self.tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        header:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        header:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        grid.headers[i] = header
    end
    local scroll = CreateFrame("ScrollFrame", nil, grid, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -(HEAD_H + 2))
    scroll:SetPoint("BOTTOMRIGHT", -SCROLL_W, 0)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(WIDTH, 1)
    scroll:SetScrollChild(content)
    grid.scroll, grid.content = scroll, content
    grid.warning = grid:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    grid.warning:SetPoint("CENTER", grid, "CENTER", -8, 24)
    grid.warning:SetWidth(WIDTH - 80)
    grid.warning:SetHeight(72)
    grid.warning:SetJustifyH("CENTER")
    grid.warning:SetJustifyV("MIDDLE")
    grid.warning:SetTextColor(1, 0.55, 0.45)
    grid.warning:Hide()

    local centerScan = CreateFrame("Button", nil, grid, "UIPanelButtonTemplate")
    centerScan:SetSize(90, 22)
    centerScan:SetPoint("CENTER", grid, "CENTER", -8, -48)
    centerScan:SetText("AH scan")
    centerScan:Hide()
    centerScan:SetScript("OnClick", function()
        if ns.StartNativeScan then ns.StartNativeScan() end
    end)
    frame.centerScan = centerScan

    frame.balance = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.balance:SetPoint("BOTTOMLEFT", 16, 30)
    ns.UseQuestFont(frame.balance, 12)
    frame.ready = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.ready:SetPoint("LEFT", frame.balance, "RIGHT", 14, 0)
    ns.UseQuestFont(frame.ready, 12)
    frame.ready:Hide()
    frame.status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.status:SetPoint("BOTTOMLEFT", 16, 16)
    ns.UseQuestFont(frame.status, 11)
    frame.bankNote = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.bankNote:SetPoint("BOTTOM", frame, "BOTTOM", 0, 16)
    frame.bankNote:SetText("* - have in bank")
    frame.bankNote:SetJustifyH("CENTER")
    frame.bankNote:SetTextColor(0.70, 0.70, 0.76)
    ns.UseQuestFont(frame.bankNote, 10)
    frame.bankNote:Hide()

    local update = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    update:SetSize(70, 20)
    update:SetPoint("BOTTOMRIGHT", -14, 26)
    update:SetText("Update")
    update:SetScript("OnClick", function()
        if ns.db and ns.db.page == "plan" then
            if ns.ClearPlanList then ns.ClearPlanList() end
        else
            ns.Refresh()
        end
    end)
    frame.updateBtn = update

    local options = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    options:SetSize(70, 20)
    options:SetPoint("RIGHT", update, "LEFT", -6, 0)
    options:SetText("Options")
    frame.options = CreateOptions()
    options:SetScript("OnClick", function()
        if frame.options:IsShown() then frame.options:Hide() else frame.options:Show() end
    end)
    frame.optionsBtn = options

    local clear = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    clear:SetSize(90, 20)
    clear:SetPoint("RIGHT", options, "LEFT", -6, 0)
    clear:SetText("Clear skips")
    clear:SetScript("OnClick", function()
        ns.ClearPageSkips(ns.db.page)
        ns.Refresh()
    end)
    frame.clearBtn = clear

    local scanBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    scanBtn:SetSize(70, 20)
    scanBtn:SetPoint("RIGHT", clear, "LEFT", -6, 0)
    scanBtn:SetText("AH scan")
    scanBtn:Hide()
    scanBtn:SetScript("OnClick", function()
        if ns.StartNativeScan then ns.StartNativeScan() end
    end)
    frame.scanBtn = scanBtn

    frame.recommend = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.recommend:SetPoint("BOTTOMRIGHT", -14, 8)
    frame.recommend:SetText("|cffb4b4bcTSM or Auctionator is recommended|r")
    frame.recommend:SetJustifyH("RIGHT")
    ns.UseQuestFont(frame.recommend, 10)
    frame.recommend:Hide()

    -- Footer addon version (muted, bottom-right). Keep clear of footer buttons and the
    -- native recommendation text (also bottom-right). Forever: prefer C_AddOns metadata,
    -- fall back to ns.ADDON_VERSION (verified against TOC).
    do
        local text = "v" .. (ns.AddonVersion and ns.AddonVersion() or ns.ADDON_VERSION or "?")
        frame.version = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        frame.version:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 18)
        frame.version:SetJustifyH("RIGHT")
        frame.version:SetText(text)
        frame.version:SetTextColor(0.55, 0.55, 0.60)
        -- Reduce height so it fits the gap above the footer buttons.
        frame.version:SetScale(0.75)
    end

    local function StyleButton(button)
        local fs = button.GetFontString and button:GetFontString()
        if not fs and button.GetName and button:GetName() then
            fs = _G[button:GetName() .. "Text"]
        end
        ns.UseButtonFont(fs, 11)
    end
    StyleButton(update)
    StyleButton(options)
    StyleButton(clear)
    StyleButton(scanBtn)
    StyleButton(centerScan)

    frame.tabs = {}
    frame.numTabs = 4
    local tabHost = CreateFrame("Frame", "CrateClerkTabHost", UIParent)
    tabHost:SetFrameStrata(frame:GetFrameStrata() or "HIGH")
    tabHost:SetFrameLevel(math.max((frame:GetFrameLevel() or 1) - 8, 0))
    tabHost:Hide()
    frame.tabHost = tabHost
    local names = { "Crates", "Writs", "Receipts", "Plan and buy" }
    local keys = { "crates", "writs", "receipts", "plan" }
    for i = 1, 4 do
        local ok, tab = pcall(CreateFrame, "Button", "CrateClerkTab" .. i, tabHost, "CharacterFrameTabButtonTemplate")
        if not ok or not tab then
            tab = CreateFrame("Button", "CrateClerkTab" .. i, tabHost, "PanelTabButtonTemplate")
        end
        tab:SetID(i)
        tab.page = keys[i]
        tab:SetText(names[i])
        local tabText = tab.GetFontString and tab:GetFontString()
        ns.UseQuestFont(tabText, 12)
        local index = i
        tab:SetScript("OnClick", function(self)
            ns.db.page = self.page
            if PanelTemplates_SetTab then pcall(PanelTemplates_SetTab, frame, index) end
            ns.Refresh()
        end)
        if i == 1 then
            frame.mainTabWidth = MainTabWidth()
            tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 16, MAIN_TAB_OVERLAP - MAIN_TAB_DROP)
        else
            tab:SetPoint("TOPLEFT", frame.tabs[i - 1], "TOPRIGHT", MAIN_TAB_GAP, 0)
        end
        HoldMainTabWidth(frame, tab)
        tab:SetSize(frame.mainTabWidth, MAIN_TAB_H)
        frame.tabs[i] = tab
    end
    if PanelTemplates_SetNumTabs then pcall(PanelTemplates_SetNumTabs, frame, 4) end
    if PanelTemplates_SetTab then pcall(PanelTemplates_SetTab, frame, 1) end
    PaintTabs(frame)

    frame:SetScript("OnShow", function(self)
        if self.tabHost then self.tabHost:Show() end
        ns.Refresh()
    end)
    frame:SetScript("OnHide", function(self)
        if self.options then self.options:Hide() end
        if self.tabHost then self.tabHost:Hide() end
    end)
    ns.frame = frame
    ns.ApplyScale()
    frame:Hide()
end

do
    local apply = ns.ApplyScale
    function ns.ApplyScale(...)
        apply(...)
        if ns.frame and ns.frame.tabHost then
            StackMainTabs(ns.frame)
        end
    end
end
