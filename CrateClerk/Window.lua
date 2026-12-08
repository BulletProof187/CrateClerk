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

local TINT = {
    done = { 0.376, 0.753, 0.439, 0.45 },
    ready = { 0.910, 0.816, 0.282, 0.42 },
    short = { 0.85, 0.25, 0.25, 0.42 },
}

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
        { key = "each", title = "Each", width = 84, sort = "each" },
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
        { key = "sum", title = "Sum", width = 100, sort = "sum" },
        { key = "rep", title = "Rep", width = 40, sort = "rep" },
        { key = "each", title = "Each", width = 84, sort = "each" },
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
        { key = "each", title = "Each", width = 84, sort = "each" },
    },
}

local function PageWidth(page)
    local width = 0
    for _, col in ipairs(PAGES[page]) do width = width + col.width end
    return width
end

local WIDTH = math.max(PageWidth("crates"), PageWidth("writs"), PageWidth("receipts"))
local SCROLL_W = 28

local function Money(copper)
    return ns.Coins(copper)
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

local function TipParts(fromItem)
    if not fromItem then return true, true, true end
    local db = ns.db
    return db.tipReward, db.tipPrices, db.tipMath
end

local function AddCrateTip(tip, row, fromItem)
    local reward, prices, maths = TipParts(fromItem)
    if not (reward or prices or maths) then return end
    if fromItem then
        tip:AddLine(" ")
        tip:AddLine("CrateClerk", 0.77, 0.63, 0.35)
    end
    if reward then
        tip:AddDoubleLine("Reward", format("%s Favor + %s", row.favor or UNKNOWN, row.coin and ns.Coins(row.coin) or UNKNOWN),
            1, 0.82, 0, 1, 1, 1)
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
        if row.net and not maths then
            tip:AddDoubleLine("Each Favor", ns.Coins(row.each), 1, 0.82, 0, 1, 1, 1)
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
        tip:AddDoubleLine("= Each", ns.Coins(row.each), 1, 0.82, 0, 1, 1, 1)
    end
    if (prices or maths) and row.best and not row.empty then
        tip:AddLine("No auction price for the empty crate, so Each stays blank.", 1, 0.45, 0.35, true)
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
    if reward then
        tip:AddDoubleLine("Reward", row.rep .. " reputation", 1, 0.82, 0, 1, 1, 1)
    end
    local writCost = row.writID and ns.Coins(row.writ) or "|cff808080writ not found yet|r"
    local itemCost = row.materials and ns.Coins(row.materials) or "|cff808080no price|r"
    if prices then
        tip:AddDoubleLine(order.trade, order.rank, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
        tip:AddDoubleLine("Writ", writCost, 1, 0.82, 0, 1, 1, 1)
        tip:AddDoubleLine(format("%dx %s", order.count, order.label), itemCost, 1, 0.82, 0, 1, 1, 1)
        if not maths then tip:AddDoubleLine("Each reputation", ns.Coins(row.each), 1, 0.82, 0, 1, 1, 1) end
    end
    if maths then
        tip:AddLine(" ")
        tip:AddLine("Maths", 1, 0.82, 0)
        tip:AddDoubleLine("  Writ", writCost, 0.8, 0.8, 0.8, 1, 1, 1)
        tip:AddDoubleLine(format("+ %dx %s", order.count, order.label), itemCost, 0.8, 0.8, 0.8, 1, 1, 1)
        tip:AddDoubleLine("= Sum", ns.Coins(row.sum), 1, 0.82, 0, 1, 1, 1)
        tip:AddDoubleLine("/ Reputation", row.rep, 0.8, 0.8, 0.8, 1, 1, 1)
        tip:AddDoubleLine("= Each", ns.Coins(row.each), 1, 0.82, 0, 1, 1, 1)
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
        tip:AddDoubleLine("Reward", format("%d reputation + %s", row.rep, ns.Coins(row.coin)), 1, 0.82, 0, 1, 1, 1)
    end
    if prices then
        tip:AddDoubleLine("Empty crate", ns.Coins(row.empty), 1, 0.82, 0, 1, 1, 1)
        tip:AddDoubleLine(format("Receipt (%d Favor)", ns.RECEIPT_FAVOR), ns.Coins(row.receipt), 1, 0.82, 0, 1, 1, 1)
        if not maths then tip:AddDoubleLine("Each reputation", ns.Coins(row.each), 1, 0.82, 0, 1, 1, 1) end
    end
    if maths and row.net then
        tip:AddLine(" ")
        tip:AddLine("Maths", 1, 0.82, 0)
        tip:AddDoubleLine("  Empty crate", ns.Coins(row.empty), 0.8, 0.8, 0.8, 1, 1, 1)
        tip:AddDoubleLine("+ Receipt", ns.Coins(row.receipt), 0.8, 0.8, 0.8, 1, 1, 1)
        tip:AddDoubleLine("- Coin at hand-in", ns.Coins(row.coin), 0.8, 0.8, 0.8, 1, 1, 1)
        tip:AddDoubleLine("= Net", ns.Coins(row.net), 1, 0.82, 0, 1, 1, 1)
        tip:AddDoubleLine("= Each", ns.Coins(row.each), 1, 0.82, 0, 1, 1, 1)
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
    if not (db and (db.tipReward or db.tipPrices or db.tipMath)) then return end
    if itemID == ns.RECEIPT_ITEM or itemName == ns.RECEIPT_LABEL then
        local rows, _, favorEach, favorFrom = ns.ReceiptRows()
        local best
        for _, row in ipairs(rows) do
            if row.each and (not best or row.each < best.each) then best = row end
        end
        AddReceiptTip(tip, best or ns.ScoreReceipt(nil, favorEach, favorFrom), true)
        return
    end
    local crate = (itemID and ns.crateByID[itemID]) or (itemName and ns.crateByName[itemName])
    if crate then
        AddCrateTip(tip, ns.ScoreCrate(crate), true)
        return
    end
    local order = (itemID and ns.writByItemID[itemID]) or (itemName and ns.writByTitle[itemName])
    if order then AddWritTip(tip, ns.ScoreWrit(order), true) end
end

function ns.HookItemTips()
    if ns.tipsHooked then return end
    ns.tipsHooked = true
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
            if tip ~= GameTooltip and tip ~= ItemRefTooltip then return end
            local name = tip.GetItem and tip:GetItem()
            OnItemTip(tip, data and data.id, name)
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
    local page = ns.db.page
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if page == "writs" then
        GameTooltip:AddLine(record.order.title, 1, 1, 1)
        AddWritTip(GameTooltip, record, false)
        local status = ns.WritStatus(record.order)
        if status == "done" then
            GameTooltip:AddLine("Turned in today (until the daily reset)", 0.376, 0.753, 0.439)
        elseif status == "ready" then
            GameTooltip:AddLine("Ready to hand in", 0.910, 0.816, 0.282)
        elseif status == "short" then
            GameTooltip:AddLine("In the quest log, short the item", 0.85, 0.25, 0.25)
        end
        GameTooltip:AddLine("Alt-click: mark turned in today, or undo", 0.7, 0.7, 0.7)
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
    panel:SetSize(300, 400)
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

    local function Heading(text, y)
        local font = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        font:SetPoint("TOPLEFT", 14, y)
        font:SetText(text)
        ns.UseQuestFont(font, 13)
    end

    Heading("TSM price", -38)
    panel.recent = MakeCheck(panel, "Recent value", 12, -50, function() ns.db.priceSource = "dbrecent" end)
    panel.market = MakeCheck(panel, "Market value", 140, -50, function() ns.db.priceSource = "dbmarket" end)
    panel.note = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.note:SetPoint("TOPLEFT", 16, -76)
    panel.note:SetWidth(248)
    panel.note:SetJustifyH("LEFT")
    ns.UseQuestFont(panel.note, 11)

    Heading("Scale", -108)
    local slider = CreateFrame("Slider", "CrateClerkScale", panel, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", 22, -128)
    slider:SetWidth(230)
    slider:SetMinMaxValues(0.5, 1.5)
    slider:SetValueStep(0.05)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    if slider.Text then
        slider.Text:SetText("Window")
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

    Heading("Item tooltips", -168)
    panel.tipReward = MakeCheck(panel, "Show the reward", 12, -186, function(on) ns.db.tipReward = on end)
    panel.tipPrices = MakeCheck(panel, "Show prices", 140, -186, function(on) ns.db.tipPrices = on end)
    panel.tipMath = MakeCheck(panel, "Show the maths", 12, -210, function(on) ns.db.tipMath = on end)
    Heading("Writs", -240)
    panel.listedOnly = MakeCheck(panel, "Auction-listed writs only", 12, -258, function(on) ns.db.listedOnly = on end)
    Heading("Reputation", -288)
    panel.legacyRep = MakeCheck(panel, "Legacy +10% reputation", 12, -306, function(on) ns.db.legacyRep = on end)
    Heading("Hand-in", -334)
    panel.autoHandIn = MakeCheck(panel, "Hand in sealed crates and notarized containers (hold Shift to stop)", 12, -352, function(on) ns.db.autoHandIn = on end)
    panel.autoHandIn.label:SetWidth(300)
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
    panel.listedOnly:SetChecked(db.listedOnly)
    panel.legacyRep:SetChecked(db.legacyRep)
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
    local tint = row:CreateTexture(nil, "BACKGROUND", nil, 1)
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
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:RegisterForClicks("LeftButtonUp")
    row:SetScript("OnClick", function(self)
        local record = self.record
        if not record then return end
        local page = ns.db.page

        -- Alt stays writs-only for daily mark; do not mix with link modifiers.
        if page == "writs" and IsAltKeyDown() and not IsShiftKeyDown() and not IsControlKeyDown() then
            ns.MarkWrit(record.order, not ns.WritDone(record.order))
            ns.Refresh()
            return
        end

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
    Cell(row, cols, "sum"):SetText(Money(record.sum))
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
        header.label:SetText(title)
        header.label:SetJustifyH(col.justify or "RIGHT")
        ns.UseQuestFont(header.label, 12)
        header.label:SetTextColor(1, 0.82, 0)
        header.sortKey = col.sort
        x = x + col.width
    end
    for i = #cols + 1, #grid.headers do grid.headers[i]:Hide() end
end

local PAGE_INDEX = { crates = 1, writs = 2, receipts = 3, plan = 4 }

local function PaintTabs(frame)
    if not (frame and frame.tabs) then return end
    local selected = PAGE_INDEX[ns.db and ns.db.page or "crates"] or 1
    for i, tab in ipairs(frame.tabs) do
        local regions = { tab:GetRegions() }
        for n = 1, #regions do
            local region = regions[n]
            if region.GetObjectType and region:GetObjectType() == "Texture" then
                if region ~= tab.sheet and region ~= tab.rule then region:Hide() end
            end
        end
        if not tab.sheet then
            tab.sheet = tab:CreateTexture(nil, "BACKGROUND")
            tab.sheet:SetPoint("TOPLEFT", 4, 0)
            tab.sheet:SetPoint("BOTTOMRIGHT", -4, 2)
            tab.rule = tab:CreateTexture(nil, "BORDER")
            tab.rule:SetPoint("BOTTOMLEFT", tab.sheet, "BOTTOMLEFT", 0, 0)
            tab.rule:SetPoint("BOTTOMRIGHT", tab.sheet, "BOTTOMRIGHT", 0, 0)
            tab.rule:SetColorTexture(0.77, 0.63, 0.35, 1)
        end
        local text = tab.GetFontString and tab:GetFontString()
        ns.UseQuestFont(text, 11)
        if i == selected then
            -- Lighter face + gold label + thicker gold underline.
            tab.sheet:SetColorTexture(0.110, 0.114, 0.149, 1)
            tab.rule:SetHeight(3)
            tab.rule:Show()
            if text then text:SetTextColor(1, 0.82, 0) end
        else
            tab.sheet:SetColorTexture(0.047, 0.047, 0.063, 1)
            tab.rule:Hide()
            if text then text:SetTextColor(0.55, 0.55, 0.60) end
        end
        tab.sheet:Show()
    end
end

function ns.Refresh()
    local frame = ns.frame
    if not (frame and frame:IsShown() and ns.db) then return end
    if frame.TitleText then ns.UseQuestFont(frame.TitleText, 16) end
    local page = ns.db.page or "crates"
    if page ~= "plan" and not PAGES[page] then page = "crates" end
    ns.db.page = page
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
        topY = topY - (FILTER_H + 2)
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
                local status = ns.WritStatus(record.order, byTitle)
                if status then
                    local color = TINT[status]
                    row.tint:SetColorTexture(color[1], color[2], color[3], color[4])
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

    frame.legend = CreateFrame("Frame", nil, frame)
    frame.legend:SetHeight(16)
    frame.legend:SetPoint("TOPLEFT", 16, -36)
    frame.legend:SetPoint("TOPRIGHT", -16, -36)
    local legend = {
        { TINT.short, "Item missing" },
        { TINT.ready, "Ready to hand in" },
        { TINT.done, "Turned in today" },
    }
    local previous
    for _, entry in ipairs(legend) do
        local swatch = frame.legend:CreateTexture(nil, "ARTWORK")
        swatch:SetSize(12, 10)
        if previous then swatch:SetPoint("LEFT", previous, "RIGHT", 14, 0) else swatch:SetPoint("LEFT", 0, 0) end
        swatch:SetColorTexture(entry[1][1], entry[1][2], entry[1][3], 0.9)
        local label = frame.legend:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("LEFT", swatch, "RIGHT", 4, 0)
        label:SetText(entry[2])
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
    local names = { "Crates", "Writs", "Receipts", "Plan and buy" }
    local keys = { "crates", "writs", "receipts", "plan" }
    for i = 1, 4 do
        local ok, tab = pcall(CreateFrame, "Button", "CrateClerkTab" .. i, frame, "CharacterFrameTabButtonTemplate")
        if not ok or not tab then
            tab = CreateFrame("Button", "CrateClerkTab" .. i, frame, "PanelTabButtonTemplate")
        end
        tab:SetID(i)
        tab.page = keys[i]
        tab:SetText(names[i])
        local tabText = tab.GetFontString and tab:GetFontString()
        ns.UseQuestFont(tabText, 11)
        if PanelTemplates_TabResize then PanelTemplates_TabResize(tab, 0) end
        local index = i
        tab:SetScript("OnClick", function(self)
            ns.db.page = self.page
            if PanelTemplates_SetTab then pcall(PanelTemplates_SetTab, frame, index) end
            ns.Refresh()
        end)
        if i == 1 then
            tab:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 16, -22)
        else
            tab:SetPoint("LEFT", frame.tabs[i - 1], "RIGHT", -16, 0)
        end
        frame.tabs[i] = tab
    end
    if PanelTemplates_SetNumTabs then pcall(PanelTemplates_SetNumTabs, frame, 4) end
    if PanelTemplates_SetTab then pcall(PanelTemplates_SetTab, frame, 1) end
    PaintTabs(frame)

    frame:SetScript("OnShow", ns.Refresh)
    frame:SetScript("OnHide", function() frame.options:Hide() end)
    ns.frame = frame
    ns.ApplyScale()
    frame:Hide()
end
