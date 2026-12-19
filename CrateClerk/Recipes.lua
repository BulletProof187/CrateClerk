-- Recipes tab: Merchant's Favor vendor lists as a scrolling table, grouped by standing.
-- Left profession labels are text buttons (not bottom-tab art). Both factions' exclusive
-- items stay on the list, with Alliance only / Horde only marks.
-- Columns, left to right: skill, recipe (icon + name), level, slot, armor or weapon type,
-- then Merchant's Favor price (number + live currency icon).
-- No column titles. Each column is only as wide as its widest entry on the open list.
local ADDON, ns = ...

local SIDE_W = 132
local ROW_H = 22
local HEAD_H = 18
local RULE_H = 10
local ICON = 18
local FAVOR_ICON = 14
local FAVOR_ICON_GAP = 3
local GAP = 8
local ONLY_W = 92
local SCROLL_W = 28
local LEFT_PAD = 4

local REP_ORDER = { "Friendly", "Honored", "Revered", "Exalted" }
local NONE_LABEL = "No standing required"

local ALLIANCE_RGB = { 0.29, 0.64, 1.00 }
local HORDE_RGB = { 1.00, 0.35, 0.35 }
local ALLIANCE_WASH = { 0.16, 0.43, 0.82, 0.18 }
local HORDE_WASH = { 0.75, 0.16, 0.16, 0.18 }
local CELL_DIM = { 0.78, 0.71, 0.54 }

local sheet
local tipRow

local function ItemTexture(itemID)
    itemID = tonumber(itemID)
    if not itemID then return nil end
    if C_Item and C_Item.GetItemIconByID then
        local icon = C_Item.GetItemIconByID(itemID)
        if icon then return icon end
    end
    if GetItemIcon then
        local icon = GetItemIcon(itemID)
        if icon then return icon end
    end
    local getter = GetItemInfo or (C_Item and C_Item.GetItemInfo)
    if getter then
        local _, _, _, _, _, _, _, _, _, texture = getter(itemID)
        if texture then return texture end
    end
    if ns.RequestLoad then ns.RequestLoad(itemID) end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function RecipeName(rec)
    if not rec then return "" end
    return (ns.ItemLabel and ns.ItemLabel(rec.id, rec.name)) or rec.name or ""
end

local function LevelText(level)
    if not level then return "" end
    return "lvl " .. tostring(level)
end

local function FavorInfo()
    if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and ns.FAVOR_CURRENCY then
        local info = C_CurrencyInfo.GetCurrencyInfo(ns.FAVOR_CURRENCY)
        if type(info) == "table" then return info end
    end
end

-- Live Merchant's Favor icon from the Forever currency API.
local function FavorIcon()
    local info = FavorInfo()
    if info and info.iconFileID then return info.iconFileID end
    if GetCurrencyInfo and ns.FAVOR_CURRENCY then
        local _, _, icon = GetCurrencyInfo(ns.FAVOR_CURRENCY)
        if icon then return icon end
    end
    return "Interface\\Icons\\Racial_Dwarf_FindTreasure"
end

local function FavorHeld()
    local info = FavorInfo()
    if info and info.quantity ~= nil then return info.quantity end
    if ns.FavorOnHand then return ns.FavorOnHand() end
end

local function FavorMarkup(amount)
    local icon = FavorIcon()
    local mark = icon and ("|T" .. tostring(icon) .. ":0|t") or ""
    local text = amount ~= nil and tostring(amount) or "?"
    if mark ~= "" then
        return text .. " " .. mark
    end
    return text
end

local function ShowItemTip(owner, rec)
    if not rec then return end
    tipRow = owner
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local shown = false
    if GameTooltip.SetItemByID then
        shown = pcall(GameTooltip.SetItemByID, GameTooltip, rec.id)
    end
    if not shown then
        local link = ns.ItemLink and ns.ItemLink(rec.id, rec.name)
        if link and GameTooltip.SetHyperlink then
            GameTooltip:SetHyperlink(link)
            shown = true
        end
    end
    if not shown then
        GameTooltip:AddLine(rec.name or "", 1, 1, 1)
        GameTooltip:Show()
    end
end

local function LinkRecipe(rec)
    if not rec then return end
    if IsShiftKeyDown() or IsControlKeyDown() then
        if ns.PriceBook and ns.PriceBook() == "TSM" then
            if ns.LinkItemInChat then ns.LinkItemInChat(rec.id, rec.name) end
        elseif ns.InsertItemLink then
            ns.InsertItemLink(rec.id, rec.name)
        end
    end
end

local function SortedGroup(rows)
    table.sort(rows, function(a, b)
        local sa, sb = a.skill or 0, b.skill or 0
        if sa ~= sb then return sa < sb end
        if a.name ~= b.name then return a.name < b.name end
        return (a.id or 0) < (b.id or 0)
    end)
    return rows
end

local function BuildDisplay(prof)
    local catalog = ns.RECIPE_CATALOG and ns.RECIPE_CATALOG[prof]
    local none, byRep = {}, {}
    for _, rec in ipairs(catalog or {}) do
        if rec.rep and rec.rep ~= "" then
            byRep[rec.rep] = byRep[rec.rep] or {}
            byRep[rec.rep][#byRep[rec.rep] + 1] = rec
        else
            none[#none + 1] = rec
        end
    end
    local display = {}
    local function addGroup(label, rows)
        if not rows or #rows == 0 then return end
        SortedGroup(rows)
        if #display > 0 then
            display[#display + 1] = { kind = "rule" }
        end
        display[#display + 1] = { kind = "head", label = label }
        for _, rec in ipairs(rows) do
            display[#display + 1] = { kind = "row", rec = rec }
        end
    end
    addGroup(NONE_LABEL, none)
    for _, standing in ipairs(REP_ORDER) do
        addGroup(standing, byRep[standing])
    end
    for standing, rows in pairs(byRep) do
        local known = false
        for _, name in ipairs(REP_ORDER) do
            if name == standing then known = true break end
        end
        if not known then addGroup(standing, rows) end
    end
    return display
end

local function Measure(text)
    local fs = sheet.measure
    fs:SetText(text or "")
    return fs:GetStringWidth() or 0
end

local function ColumnWidths(display)
    local skillW, recipeW, levelW, slotW, kindW, favorNumW = 0, 0, 0, 0, 0, 0
    for _, entry in ipairs(display) do
        if entry.kind == "row" then
            local rec = entry.rec
            if rec.skill then
                local w = Measure(tostring(rec.skill))
                if w > skillW then skillW = w end
            end
            local nameW = Measure(RecipeName(rec))
            local recW = ICON + 6 + nameW
            if recW > recipeW then recipeW = recW end
            if rec.level then
                local w = Measure(LevelText(rec.level))
                if w > levelW then levelW = w end
            end
            if rec.slot and rec.slot ~= "" then
                local w = Measure(rec.slot)
                if w > slotW then slotW = w end
            end
            if rec.armor and rec.armor ~= "" then
                local w = Measure(rec.armor)
                if w > kindW then kindW = w end
            end
            if rec.favor then
                local w = Measure(tostring(rec.favor))
                if w > favorNumW then favorNumW = w end
            end
        end
    end
    local favorW = 0
    if favorNumW > 0 then
        favorW = favorNumW + FAVOR_ICON_GAP + FAVOR_ICON
    end
    return skillW, recipeW, levelW, slotW, kindW, favorNumW, favorW
end

local function EnsureHead(index)
    local head = sheet.heads[index]
    if head then return head end
    head = sheet.content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    head:SetJustifyH("LEFT")
    ns.UseQuestFont(head, 12)
    head:SetTextColor(1, 0.82, 0)
    sheet.heads[index] = head
    return head
end

local function EnsureRule(index)
    local rule = sheet.rules[index]
    if rule then return rule end
    rule = sheet.content:CreateTexture(nil, "ARTWORK")
    rule:SetHeight(1)
    rule:SetColorTexture(0.43, 0.36, 0.21, 0.9)
    sheet.rules[index] = rule
    return rule
end

local function MakeCell(row, justify)
    local font = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    font:SetJustifyH(justify or "LEFT")
    font:SetWordWrap(false)
    ns.UseQuestFont(font, 12)
    font:SetTextColor(CELL_DIM[1], CELL_DIM[2], CELL_DIM[3])
    return font
end

local function EnsureRow(index)
    local row = sheet.rows[index]
    if row then return row end
    row = CreateFrame("Button", nil, sheet.content)
    row:SetHeight(ROW_H)
    row:RegisterForClicks("LeftButtonUp")
    local wash = row:CreateTexture(nil, "BACKGROUND")
    wash:SetAllPoints()
    wash:Hide()
    row.wash = wash
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

    row.skill = MakeCell(row, "RIGHT")
    row.level = MakeCell(row, "LEFT")
    row.slot = MakeCell(row, "LEFT")
    row.kind = MakeCell(row, "LEFT")
    row.favor = MakeCell(row, "RIGHT")
    local favorIcon = row:CreateTexture(nil, "ARTWORK")
    favorIcon:SetSize(FAVOR_ICON, FAVOR_ICON)
    row.favorIcon = favorIcon

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON, ICON)
    row.icon = icon

    local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    ns.UseQuestFont(name, 12)
    row.name = name

    -- Hit box covers the icon and the name only, so the item tip opens on the name.
    local hit = CreateFrame("Button", nil, row)
    hit:SetHeight(ROW_H)
    hit:RegisterForClicks("LeftButtonUp")
    hit:SetScript("OnEnter", function(self)
        ShowItemTip(self, row.record)
    end)
    hit:SetScript("OnLeave", function(self)
        if tipRow == self then tipRow = nil end
        if GameTooltip then GameTooltip:Hide() end
    end)
    hit:SetScript("OnClick", function()
        LinkRecipe(row.record)
    end)
    row.recipeHit = hit

    local only = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    only:SetJustifyH("RIGHT")
    only:SetWidth(ONLY_W)
    ns.UseQuestFont(only, 11)
    row.only = only

    row:SetScript("OnClick", function(self)
        LinkRecipe(self.record)
    end)
    sheet.rows[index] = row
    return row
end

local function PlaceRowCells(row, skillW, recipeW, levelW, slotW, kindW, favorNumW, favorW)
    local x = LEFT_PAD
    row.skill:ClearAllPoints()
    if skillW > 0 then
        row.skill:SetWidth(skillW)
        row.skill:SetPoint("LEFT", row, "LEFT", x, 0)
        row.skill:Show()
        x = x + skillW + GAP
    else
        row.skill:Hide()
    end

    row.icon:ClearAllPoints()
    row.icon:SetPoint("LEFT", row, "LEFT", x, 0)
    local nameW = row.name:GetStringWidth() or 0
    row.name:ClearAllPoints()
    row.name:SetWidth(math.max(nameW, 1))
    -- Icon and name share the same horizontal center (row midline).
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)

    row.recipeHit:ClearAllPoints()
    row.recipeHit:SetPoint("LEFT", row.icon, "LEFT", 0, 0)
    row.recipeHit:SetSize(ICON + 6 + math.max(nameW, 1), ROW_H)

    x = x + recipeW + GAP

    row.level:ClearAllPoints()
    if levelW > 0 then
        row.level:SetWidth(levelW)
        row.level:SetPoint("LEFT", row, "LEFT", x, 0)
        row.level:Show()
        x = x + levelW + GAP
    else
        row.level:Hide()
    end

    row.slot:ClearAllPoints()
    if slotW > 0 then
        row.slot:SetWidth(slotW)
        row.slot:SetPoint("LEFT", row, "LEFT", x, 0)
        row.slot:Show()
        x = x + slotW + GAP
    else
        row.slot:Hide()
    end

    row.kind:ClearAllPoints()
    if kindW > 0 then
        row.kind:SetWidth(kindW)
        row.kind:SetPoint("LEFT", row, "LEFT", x, 0)
        row.kind:Show()
        x = x + kindW + GAP
    else
        row.kind:Hide()
    end

    row.favor:ClearAllPoints()
    row.favorIcon:ClearAllPoints()
    if favorW > 0 then
        row.favor:SetWidth(favorNumW)
        row.favor:SetPoint("LEFT", row, "LEFT", x, 0)
        row.favor:Show()
        row.favorIcon:SetPoint("LEFT", row.favor, "RIGHT", FAVOR_ICON_GAP, 0)
        row.favorIcon:Show()
    else
        row.favor:Hide()
        row.favorIcon:Hide()
    end

    row.only:ClearAllPoints()
    row.only:SetPoint("RIGHT", row, "RIGHT", -4, 0)
end

local function PaintProfTabs()
    if not (sheet and sheet.profTabs) then return end
    local selected = (ns.db and ns.db.recipeProf) or "Alchemy"
    for _, tab in ipairs(sheet.profTabs) do
        local on = tab.prof == selected
        if on then
            tab.bg:SetColorTexture(0.23, 0.18, 0.11, 1)
            tab.bg:Show()
            tab.label:SetTextColor(1, 0.82, 0)
        else
            tab.bg:Hide()
            tab.label:SetTextColor(0.78, 0.71, 0.54)
        end
    end
end

local function LayoutList()
    if not sheet then return end
    local prof = (ns.db and ns.db.recipeProf) or "Alchemy"
    local display = BuildDisplay(prof)
    local skillW, recipeW, levelW, slotW, kindW, favorNumW, favorW = ColumnWidths(display)
    sheet.cols = { skillW, recipeW, levelW, slotW, kindW, favorW }
    local y = 0
    local headN, ruleN, rowN = 0, 0, 0
    local width = sheet.content:GetWidth() or 1
    for _, entry in ipairs(display) do
        if entry.kind == "head" then
            headN = headN + 1
            local head = EnsureHead(headN)
            head:ClearAllPoints()
            head:SetPoint("TOPLEFT", sheet.content, "TOPLEFT", 4, -y)
            head:SetPoint("TOPRIGHT", sheet.content, "TOPRIGHT", -4, -y)
            head:SetText(entry.label)
            head:Show()
            y = y + HEAD_H
        elseif entry.kind == "rule" then
            ruleN = ruleN + 1
            local rule = EnsureRule(ruleN)
            rule:ClearAllPoints()
            rule:SetPoint("TOPLEFT", sheet.content, "TOPLEFT", 4, -(y + 4))
            rule:SetPoint("TOPRIGHT", sheet.content, "TOPRIGHT", -4, -(y + 4))
            rule:Show()
            y = y + RULE_H
        else
            rowN = rowN + 1
            local rec = entry.rec
            local row = EnsureRow(rowN)
            row.record = rec
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", sheet.content, "TOPLEFT", 0, -y)
            row:SetPoint("TOPRIGHT", sheet.content, "TOPRIGHT", 0, -y)
            row:SetHeight(ROW_H)
            row.skill:SetText(rec.skill and tostring(rec.skill) or "")
            row.level:SetText(LevelText(rec.level))
            row.slot:SetText(rec.slot or "")
            row.kind:SetText(rec.armor or "")
            row.favor:SetText(rec.favor and tostring(rec.favor) or "")
            row.favorIcon:SetTexture(FavorIcon())
            row.icon:SetTexture(ItemTexture(rec.id))
            row.name:SetText(RecipeName(rec))
            PlaceRowCells(row, skillW, recipeW, levelW, slotW, kindW, favorNumW, favorW)
            if rec.faction == "Alliance" then
                row.only:SetText("Alliance only")
                row.only:SetTextColor(ALLIANCE_RGB[1], ALLIANCE_RGB[2], ALLIANCE_RGB[3])
                row.wash:SetColorTexture(ALLIANCE_WASH[1], ALLIANCE_WASH[2], ALLIANCE_WASH[3], ALLIANCE_WASH[4])
                row.wash:Show()
            elseif rec.faction == "Horde" then
                row.only:SetText("Horde only")
                row.only:SetTextColor(HORDE_RGB[1], HORDE_RGB[2], HORDE_RGB[3])
                row.wash:SetColorTexture(HORDE_WASH[1], HORDE_WASH[2], HORDE_WASH[3], HORDE_WASH[4])
                row.wash:Show()
            else
                row.only:SetText("")
                row.wash:Hide()
            end
            row:Show()
            y = y + ROW_H
        end
    end
    for i = headN + 1, #sheet.heads do sheet.heads[i]:Hide() end
    for i = ruleN + 1, #sheet.rules do sheet.rules[i]:Hide() end
    for i = rowN + 1, #sheet.rows do
        sheet.rows[i].record = nil
        sheet.rows[i]:Hide()
    end
    sheet.content:SetHeight(math.max(y, 1))
    local scrollW = sheet.scroll:GetWidth()
    if (not scrollW or scrollW < 2) and sheet.GetWidth then
        scrollW = (sheet:GetWidth() or 0) - SIDE_W - SCROLL_W - 8
    end
    if scrollW and scrollW > 1 then
        sheet.content:SetWidth(scrollW)
    elseif width and width > 1 then
        sheet.content:SetWidth(width)
    end
    PaintProfTabs()
    if ns.PaintRecipesFavorFooter then ns.PaintRecipesFavorFooter() end
end

local function MakeProfTab(parent, info, index)
    local tab = CreateFrame("Button", nil, parent)
    tab:SetHeight(22)
    tab:SetPoint("TOPLEFT", 4, -6 - (index - 1) * 24)
    tab:SetPoint("TOPRIGHT", -4, -6 - (index - 1) * 24)
    local bg = tab:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:Hide()
    tab.bg = bg
    tab:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    local label = tab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", 6, 0)
    label:SetPoint("RIGHT", -4, 0)
    label:SetJustifyH("LEFT")
    label:SetText(info.label)
    ns.UseQuestFont(label, 12)
    tab.label = label
    tab.prof = info.key
    tab:SetScript("OnClick", function(self)
        if not ns.db then return end
        ns.db.recipeProf = self.prof
        if sheet and sheet.scroll then sheet.scroll:SetVerticalScroll(0) end
        LayoutList()
    end)
    tab:SetScript("OnEnter", function(self)
        if (ns.db and ns.db.recipeProf or "Alchemy") ~= self.prof then
            self.label:SetTextColor(1, 0.965, 0.878)
        end
    end)
    tab:SetScript("OnLeave", function()
        PaintProfTabs()
    end)
    return tab
end

local function BuildSheet(parent)
    local panel = CreateFrame("Frame", "CrateClerkRecipes", parent)
    panel:SetPoint("TOPLEFT", 12, -32)
    panel:SetPoint("BOTTOMRIGHT", -12, 48)
    panel:EnableMouse(true)
    panel:Hide()

    local side = CreateFrame("Frame", nil, panel)
    side:SetPoint("TOPLEFT", 0, 0)
    side:SetPoint("BOTTOMLEFT", 0, 0)
    side:SetWidth(SIDE_W)
    local sideRule = side:CreateTexture(nil, "ARTWORK")
    sideRule:SetWidth(1)
    sideRule:SetPoint("TOPRIGHT", 0, -4)
    sideRule:SetPoint("BOTTOMRIGHT", 0, 4)
    sideRule:SetColorTexture(0.29, 0.25, 0.16, 1)
    panel.side = side

    panel.profTabs = {}
    for i, info in ipairs(ns.RECIPE_PROFS or {}) do
        panel.profTabs[i] = MakeProfTab(side, info, i)
    end

    local measure = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ns.UseQuestFont(measure, 12)
    measure:SetAlpha(0)
    panel.measure = measure

    local scroll = CreateFrame("ScrollFrame", "CrateClerkRecipesScroll", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", SIDE_W + 4, -4)
    scroll:SetPoint("BOTTOMRIGHT", -SCROLL_W, 4)
    scroll:SetClipsChildren(true)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    panel.scroll = scroll
    panel.content = content
    panel.heads, panel.rules, panel.rows = {}, {}, {}

    panel:SetScript("OnShow", function()
        LayoutList()
    end)
    panel:SetScript("OnSizeChanged", function()
        if panel:IsShown() then LayoutList() end
    end)

    sheet = panel
    ns.recipeSheet = panel
    return panel
end

function ns.EnsureRecipeSheet()
    if sheet then return sheet end
    if not ns.frame then ns.BuildWindow() end
    sheet = BuildSheet(ns.frame)
    return sheet
end

function ns.ShowRecipesPage(on)
    local panel = ns.EnsureRecipeSheet()
    if on then
        if ns.db and not ns.db.recipeProf then ns.db.recipeProf = "Alchemy" end
        panel:Show()
        LayoutList()
    else
        panel:Hide()
    end
end

function ns.PaintRecipesFavorFooter()
    local frame = ns.frame
    if not (frame and frame.balance) then return end
    frame.balance:SetText(FavorMarkup(FavorHeld()))
    if frame.ready then frame.ready:Hide() end
end

function ns.RefreshRecipes()
    if sheet and sheet:IsShown() then LayoutList() end
end

function ns.RecipeCatalogHas(itemID)
    itemID = tonumber(itemID)
    if not itemID or not ns.RECIPE_CATALOG then return false end
    for _, rows in pairs(ns.RECIPE_CATALOG) do
        for _, rec in ipairs(rows) do
            if rec.id == itemID then return true end
        end
    end
    return false
end
