-- Recipes tab: Merchant's Favor vendor lists as a scrolling table, grouped by standing.
-- Left profession labels are text buttons (not bottom-tab art). Both factions' exclusive
-- items stay on the list, with Alliance only / Horde only marks.
local ADDON, ns = ...

local SIDE_W = 132
local ROW_H = 22
local HEAD_H = 18
local RULE_H = 10
local COLHEAD_H = 18
local ICON = 18
local SKILL_W = 36
local LEVEL_W = 32
local SLOT_W = 108
local ARMOR_W = 52
local ONLY_W = 92
local SCROLL_W = 28

local REP_ORDER = { "Friendly", "Honored", "Revered", "Exalted" }
local NONE_LABEL = "No standing required"

local ALLIANCE_RGB = { 0.29, 0.64, 1.00 }
local HORDE_RGB = { 1.00, 0.35, 0.35 }
local ALLIANCE_WASH = { 0.16, 0.43, 0.82, 0.18 }
local HORDE_WASH = { 0.75, 0.16, 0.16, 0.18 }
local COL_GOLD = { 1, 0.82, 0 }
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

local function ShowItemTip(row)
    local rec = row and row.record
    if not rec then return end
    tipRow = row
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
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

local function EnsureHead(index)
    local head = sheet.heads[index]
    if head then return head end
    head = sheet.content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    head:SetJustifyH("LEFT")
    ns.UseQuestFont(head, 12)
    head:SetTextColor(COL_GOLD[1], COL_GOLD[2], COL_GOLD[3])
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

local function MakeCell(row, width, justify)
    local font = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    font:SetWidth(width)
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

    local skill = MakeCell(row, SKILL_W, "RIGHT")
    skill:SetPoint("LEFT", 4, 0)
    row.skill = skill

    local level = MakeCell(row, LEVEL_W, "RIGHT")
    level:SetPoint("LEFT", skill, "RIGHT", 6, 0)
    row.level = level

    local slot = MakeCell(row, SLOT_W, "LEFT")
    slot:SetPoint("LEFT", level, "RIGHT", 8, 0)
    row.slot = slot

    local armor = MakeCell(row, ARMOR_W, "LEFT")
    armor:SetPoint("LEFT", slot, "RIGHT", 6, 0)
    row.armor = armor

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON, ICON)
    icon:SetPoint("LEFT", armor, "RIGHT", 6, 0)
    row.icon = icon

    local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    -- Icon and name share the same horizontal center (row midline).
    name:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    name:SetPoint("RIGHT", row, "RIGHT", -(ONLY_W + 6), 0)
    ns.UseQuestFont(name, 12)
    row.name = name

    local only = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    only:SetJustifyH("RIGHT")
    only:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    only:SetWidth(ONLY_W)
    ns.UseQuestFont(only, 11)
    row.only = only

    row:SetScript("OnEnter", function(self) ShowItemTip(self) end)
    row:SetScript("OnLeave", function(self)
        if tipRow == self then tipRow = nil end
        if GameTooltip then GameTooltip:Hide() end
    end)
    row:SetScript("OnClick", function(self)
        LinkRecipe(self.record)
    end)
    sheet.rows[index] = row
    return row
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

local function CellText(value)
    if value == nil or value == "" then return "" end
    return tostring(value)
end

local function LayoutList()
    if not sheet then return end
    local prof = (ns.db and ns.db.recipeProf) or "Alchemy"
    local display = BuildDisplay(prof)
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
            row.skill:SetText(CellText(rec.skill))
            row.level:SetText(CellText(rec.level))
            row.slot:SetText(CellText(rec.slot))
            row.armor:SetText(CellText(rec.armor))
            row.icon:SetTexture(ItemTexture(rec.id))
            row.name:SetText(ns.ItemLabel and ns.ItemLabel(rec.id, rec.name) or rec.name)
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
end

local function MakeColHead(parent, text, width, justify)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetWidth(width)
    label:SetJustifyH(justify or "LEFT")
    label:SetText(text)
    ns.UseQuestFont(label, 11)
    label:SetTextColor(COL_GOLD[1], COL_GOLD[2], COL_GOLD[3])
    return label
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

    local cols = CreateFrame("Frame", nil, panel)
    cols:SetPoint("TOPLEFT", SIDE_W + 4, -4)
    cols:SetPoint("TOPRIGHT", -SCROLL_W, -4)
    cols:SetHeight(COLHEAD_H)
    local skillH = MakeColHead(cols, "Skill", SKILL_W, "RIGHT")
    skillH:SetPoint("LEFT", 4, 0)
    local levelH = MakeColHead(cols, "Lvl", LEVEL_W, "RIGHT")
    levelH:SetPoint("LEFT", skillH, "RIGHT", 6, 0)
    local slotH = MakeColHead(cols, "Slot", SLOT_W, "LEFT")
    slotH:SetPoint("LEFT", levelH, "RIGHT", 8, 0)
    local armorH = MakeColHead(cols, "Armor", ARMOR_W, "LEFT")
    armorH:SetPoint("LEFT", slotH, "RIGHT", 6, 0)
    local itemH = MakeColHead(cols, "Item", 80, "LEFT")
    itemH:SetPoint("LEFT", armorH, "RIGHT", ICON + 12, 0)
    panel.colHead = cols

    local scroll = CreateFrame("ScrollFrame", "CrateClerkRecipesScroll", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", SIDE_W + 4, -(COLHEAD_H + 6))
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
