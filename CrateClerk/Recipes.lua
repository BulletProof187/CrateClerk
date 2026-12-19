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
local FILTER_H = 22
local FILTER_BAR = 26
local NUM_W = 34
local NAME_W = 167
local DROP_W = 86
local CLEAR_W = 52
local BLANK = ""

local REP_ORDER = { "Friendly", "Honored", "Revered", "Exalted" }
local NONE_LABEL = "No standing required"

local ALLIANCE_RGB = { 0.29, 0.64, 1.00 }
local HORDE_RGB = { 1.00, 0.35, 0.35 }
local ALLIANCE_WASH = { 0.16, 0.43, 0.82, 0.18 }
local HORDE_WASH = { 0.75, 0.16, 0.16, 0.18 }
local CELL_DIM = { 0.78, 0.71, 0.54 }

local sheet
local tipRow
local openMenu
local LayoutList
local RefreshDropOptions
local CloseMenus
local FillMenu
local syncingFilters
local filters = {
    skillLo = "",
    skillHi = "",
    name = "",
    levelLo = "",
    levelHi = "",
    favorLo = "",
    favorHi = "",
    slots = nil,
    kinds = nil,
}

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

local function Trim(text)
    return (tostring(text or ""):match("^%s*(.-)%s*$")) or ""
end

local function Bound(text)
    text = Trim(text)
    if text == "" then return nil end
    return tonumber(text)
end

local function InRange(value, loText, hiText)
    local lo, hi = Bound(loText), Bound(hiText)
    if not lo and not hi then return true end
    if value == nil then return false end
    if lo and value < lo then return false end
    if hi and value > hi then return false end
    return true
end

local function FieldKey(value)
    if not value or value == "" then return BLANK end
    return value
end

local function FieldLabel(value)
    if not value or value == "" then return "(Blank)" end
    return value
end

local function TextHas(haystack, needle)
    if not haystack or haystack == "" or not needle or needle == "" then return false end
    return tostring(haystack):lower():find(needle, 1, true) ~= nil
end

local function UniqueValues(prof, field)
    local seen, list, hasBlank = {}, {}, false
    for _, rec in ipairs((ns.RECIPE_CATALOG and ns.RECIPE_CATALOG[prof]) or {}) do
        local key = FieldKey(rec[field])
        if key == BLANK then
            hasBlank = true
        elseif not seen[key] then
            seen[key] = true
            list[#list + 1] = key
        end
    end
    table.sort(list)
    if hasBlank then list[#list + 1] = BLANK end
    return list
end

local function AllSelected(values)
    local sel = {}
    for _, value in ipairs(values) do
        sel[value] = true
    end
    return sel
end

local function SelectedCount(sel, values)
    local n = 0
    for _, value in ipairs(values) do
        if sel and sel[value] then n = n + 1 end
    end
    return n
end

local function EnsureMulti(prof)
    local slots = UniqueValues(prof, "slot")
    local kinds = UniqueValues(prof, "armor")
    if not filters.slots then filters.slots = AllSelected(slots) end
    if not filters.kinds then filters.kinds = AllSelected(kinds) end
    return slots, kinds
end

local function MultiAllows(sel, values, value)
    if not sel then return true end
    if SelectedCount(sel, values) == #values then return true end
    return sel[FieldKey(value)] and true or false
end

local function RecipeMatches(rec, slots, kinds)
    if not InRange(rec.skill, filters.skillLo, filters.skillHi) then return false end
    if not InRange(rec.level, filters.levelLo, filters.levelHi) then return false end
    if not InRange(rec.favor, filters.favorLo, filters.favorHi) then return false end
    local needle = Trim(filters.name):lower()
    if needle ~= "" then
        if not (TextHas(RecipeName(rec), needle) or TextHas(rec.name, needle)) then
            return false
        end
    end
    if not MultiAllows(filters.slots, slots, rec.slot) then return false end
    if not MultiAllows(filters.kinds, kinds, rec.armor) then return false end
    return true
end

local function BuildDisplay(prof)
    local catalog = ns.RECIPE_CATALOG and ns.RECIPE_CATALOG[prof]
    local slots, kinds = EnsureMulti(prof)
    local none, byRep = {}, {}
    for _, rec in ipairs(catalog or {}) do
        if RecipeMatches(rec, slots, kinds) then
            if rec.rep and rec.rep ~= "" then
                byRep[rec.rep] = byRep[rec.rep] or {}
                byRep[rec.rep][#byRep[rec.rep] + 1] = rec
            else
                none[#none + 1] = rec
            end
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

function LayoutList()
    if not sheet then return end
    local prof = (ns.db and ns.db.recipeProf) or "Alchemy"
    if RefreshDropOptions then RefreshDropOptions() end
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

function CloseMenus()
    if sheet and sheet.filterMenu then sheet.filterMenu:Hide() end
    openMenu = nil
    if sheet and sheet.menuCatcher then sheet.menuCatcher:Hide() end
end

local function ApplyFilters()
    if sheet and sheet.scroll then sheet.scroll:SetVerticalScroll(0) end
    LayoutList()
end

local function SyncHint(box)
    if box and box.hint then
        box.hint:SetShown(Trim(box:GetText()) == "")
    end
end

local function BindFilterBox(box)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnTextChanged", function(self)
        SyncHint(self)
        if self.store then filters[self.store] = self:GetText() or "" end
        if not syncingFilters then ApplyFilters() end
    end)
    box:SetScript("OnEditFocusGained", function(self) SyncHint(self) end)
    box:SetScript("OnEditFocusLost", function(self) SyncHint(self) end)
end

local function MakeFilterBox(parent, width, hint, numeric)
    local box = CreateFrame("EditBox", nil, parent, numeric and "NumericInputBoxTemplate" or "InputBoxTemplate")
    box:SetSize(width, FILTER_H)
    box:SetMaxLetters(numeric and 6 or 64)
    box:SetTextInsets(6, 6, 0, 0)
    if numeric then box:SetNumeric(true) end
    BindFilterBox(box)
    if hint and hint ~= "" then
        local label = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        label:SetPoint("LEFT", 8, 0)
        label:SetPoint("RIGHT", -6, 0)
        label:SetJustifyH("LEFT")
        label:SetText(hint)
        ns.UseQuestFont(label, 10)
        label:SetTextColor(0.55, 0.55, 0.6)
        box.hint = label
        SyncHint(box)
    end
    return box
end

local function MakeFilterLabel(parent, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetText(text)
    ns.UseQuestFont(fs, 11)
    fs:SetTextColor(1, 0.82, 0)
    return fs
end

local function MakeRangeDash(parent)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetText("-")
    ns.UseQuestFont(fs, 12)
    return fs
end

local function ChainFilterTab(boxes)
    local n = #boxes
    for i, box in ipairs(boxes) do
        box.nextEditBox = boxes[i + 1] or boxes[1]
        box.previousEditBox = boxes[i - 1] or boxes[n]
        if box.HasScript and box:HasScript("OnTabPressed") then
            box:SetScript("OnTabPressed", function(self)
                if EditBox_OnTabPressed then
                    EditBox_OnTabPressed(self)
                elseif IsShiftKeyDown() and self.previousEditBox then
                    self.previousEditBox:SetFocus()
                elseif self.nextEditBox then
                    self.nextEditBox:SetFocus()
                end
            end)
        end
    end
end

local function PaintDropLabel(drop)
    if not drop then return end
    local values = drop.values or {}
    local sel = drop.store and filters[drop.store]
    local n = SelectedCount(sel, values)
    if n == #values then
        drop.label:SetText(drop.title)
    elseif n == 0 then
        drop.label:SetText("None")
    elseif n == 1 then
        for _, value in ipairs(values) do
            if sel[value] then
                drop.label:SetText(FieldLabel(value))
                break
            end
        end
    else
        drop.label:SetText(drop.title .. " (" .. n .. ")")
    end
end

local function MakeMenuCheck(menu)
    local row = CreateFrame("CheckButton", nil, menu, "UICheckButtonTemplate")
    row:SetSize(20, 20)
    local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", row, "RIGHT", 2, 0)
    text:SetJustifyH("LEFT")
    ns.UseQuestFont(text, 11)
    row.text = text
    return row
end

local function RefreshOpenMenu(drop)
    if drop and openMenu == drop.menuFor then FillMenu(drop) end
end

function FillMenu(drop)
    local menu = sheet.filterMenu
    local values = drop.values or {}
    local sel = filters[drop.store] or {}
    local rowH = 20
    local n = SelectedCount(sel, values)
    if not menu.selectAll then
        menu.selectAll = MakeMenuCheck(menu)
        menu.selectAll.text:SetText("Select all")
    end
    menu.selectAll:ClearAllPoints()
    menu.selectAll:SetPoint("TOPLEFT", 6, -4)
    menu.selectAll.store = drop.store
    menu.selectAll.drop = drop
    menu.selectAll:SetChecked(n == #values and #values > 0)
    menu.selectAll:SetScript("OnClick", function(self)
        local dropRef = self.drop
        local list = dropRef.values or {}
        if SelectedCount(filters[self.store], list) == #list then
            filters[self.store] = {}
        else
            filters[self.store] = AllSelected(list)
        end
        PaintDropLabel(sheet.slotDrop)
        PaintDropLabel(sheet.kindDrop)
        ApplyFilters()
        RefreshOpenMenu(dropRef)
    end)
    menu.selectAll:Show()
    if not menu.rule then
        local rule = menu:CreateTexture(nil, "ARTWORK")
        rule:SetHeight(1)
        rule:SetColorTexture(0.43, 0.36, 0.21, 0.9)
        menu.rule = rule
    end
    menu.rule:ClearAllPoints()
    menu.rule:SetPoint("TOPLEFT", 8, -26)
    menu.rule:SetPoint("TOPRIGHT", -8, -26)
    menu.rule:Show()
    for i, value in ipairs(values) do
        local row = menu.rows[i]
        if not row then
            row = MakeMenuCheck(menu)
            menu.rows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 6, -30 - (i - 1) * rowH)
        row.value = value
        row.store = drop.store
        row.drop = drop
        row:SetChecked(sel[value] and true or false)
        row.text:SetText(FieldLabel(value))
        row:SetScript("OnClick", function(self)
            local map = filters[self.store] or {}
            map[self.value] = self:GetChecked() and true or false
            filters[self.store] = map
            PaintDropLabel(sheet.slotDrop)
            PaintDropLabel(sheet.kindDrop)
            ApplyFilters()
            RefreshOpenMenu(self.drop)
        end)
        row:Show()
    end
    for i = #values + 1, #menu.rows do menu.rows[i]:Hide() end
    menu:SetSize(160, math.max(34 + #values * rowH, 48))
end

local function OpenMenu(drop)
    if openMenu == drop.menuFor then
        CloseMenus()
        return
    end
    CloseMenus()
    FillMenu(drop)
    local menu = sheet.filterMenu
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", drop, "BOTTOMLEFT", 0, -2)
    menu:Show()
    sheet.menuCatcher:Show()
    openMenu = drop.menuFor
end

local function MakeDrop(parent, title, store)
    local drop = CreateFrame("Button", nil, parent)
    drop:SetSize(DROP_W, FILTER_H)
    local chrome = CreateFrame("EditBox", nil, drop, "InputBoxTemplate")
    chrome:SetAllPoints()
    chrome:EnableMouse(false)
    chrome:SetAutoFocus(false)
    if chrome.EnableKeyboard then chrome:EnableKeyboard(false) end
    chrome:SetFrameLevel(drop:GetFrameLevel() + 1)
    drop.chrome = chrome
    local face = CreateFrame("Frame", nil, drop)
    face:SetAllPoints()
    face:SetFrameLevel(drop:GetFrameLevel() + 2)
    face:EnableMouse(false)
    drop:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    local label = face:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", 8, 0)
    label:SetPoint("RIGHT", -16, 0)
    label:SetJustifyH("LEFT")
    ns.UseQuestFont(label, 11)
    drop.label = label
    local arrow = face:CreateTexture(nil, "OVERLAY")
    arrow:SetAtlas("common-dropdown-a-button")
    arrow:SetSize(12, 12)
    arrow:SetPoint("RIGHT", -4, -1)
    drop.arrow = arrow
    drop.title = title
    drop.store = store
    drop.menuFor = store
    drop:SetScript("OnClick", function(self)
        OpenMenu(self)
    end)
    PaintDropLabel(drop)
    return drop
end

local function ClearFilters()
    CloseMenus()
    filters.skillLo, filters.skillHi = "", ""
    filters.name = ""
    filters.levelLo, filters.levelHi = "", ""
    filters.favorLo, filters.favorHi = "", ""
    local prof = (ns.db and ns.db.recipeProf) or "Alchemy"
    filters.slots = AllSelected(UniqueValues(prof, "slot"))
    filters.kinds = AllSelected(UniqueValues(prof, "armor"))
    if sheet then
        local boxes = {
            sheet.skillLo, sheet.skillHi, sheet.nameBox,
            sheet.levelLo, sheet.levelHi, sheet.favorLo, sheet.favorHi,
        }
        syncingFilters = true
        for _, box in ipairs(boxes) do
            if box then
                box:SetText("")
                SyncHint(box)
            end
        end
        syncingFilters = false
        PaintDropLabel(sheet.slotDrop)
        PaintDropLabel(sheet.kindDrop)
    end
    ApplyFilters()
end

function RefreshDropOptions()
    if not sheet then return end
    local prof = (ns.db and ns.db.recipeProf) or "Alchemy"
    local slots, kinds = EnsureMulti(prof)
    if sheet.slotDrop then
        sheet.slotDrop.values = slots
        PaintDropLabel(sheet.slotDrop)
    end
    if sheet.kindDrop then
        sheet.kindDrop.values = kinds
        PaintDropLabel(sheet.kindDrop)
    end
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
        filters.slots = AllSelected(UniqueValues(self.prof, "slot"))
        filters.kinds = AllSelected(UniqueValues(self.prof, "armor"))
        CloseMenus()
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

    local bar = CreateFrame("Frame", nil, panel)
    bar:SetPoint("TOPLEFT", SIDE_W + 4, -2)
    bar:SetPoint("TOPRIGHT", -4, -2)
    bar:SetHeight(FILTER_BAR)
    panel.filterBar = bar

    local skillLabel = MakeFilterLabel(bar, "Skill")
    skillLabel:SetPoint("LEFT", 0, 0)
    local skillLo = MakeFilterBox(bar, NUM_W, nil, true)
    skillLo:SetPoint("LEFT", skillLabel, "RIGHT", 4, 0)
    skillLo.store = "skillLo"
    local skillDash = MakeRangeDash(bar)
    skillDash:SetPoint("LEFT", skillLo, "RIGHT", 3, 0)
    local skillHi = MakeFilterBox(bar, NUM_W, nil, true)
    skillHi:SetPoint("LEFT", skillDash, "RIGHT", 3, 0)
    skillHi.store = "skillHi"

    local nameBox = MakeFilterBox(bar, NAME_W, "Name", false)
    nameBox:SetPoint("LEFT", skillHi, "RIGHT", 8, 0)
    nameBox.store = "name"

    local levelLabel = MakeFilterLabel(bar, "Level")
    levelLabel:SetPoint("LEFT", nameBox, "RIGHT", 8, 0)
    local levelLo = MakeFilterBox(bar, NUM_W, nil, true)
    levelLo:SetPoint("LEFT", levelLabel, "RIGHT", 4, 0)
    levelLo.store = "levelLo"
    local levelDash = MakeRangeDash(bar)
    levelDash:SetPoint("LEFT", levelLo, "RIGHT", 3, 0)
    local levelHi = MakeFilterBox(bar, NUM_W, nil, true)
    levelHi:SetPoint("LEFT", levelDash, "RIGHT", 3, 0)
    levelHi.store = "levelHi"

    local slotLabel = MakeFilterLabel(bar, "Slot")
    slotLabel:SetPoint("LEFT", levelHi, "RIGHT", 8, 0)
    local slotDrop = MakeDrop(bar, "Slot", "slots")
    slotDrop:SetPoint("LEFT", slotLabel, "RIGHT", 4, 0)
    local kindLabel = MakeFilterLabel(bar, "Type")
    kindLabel:SetPoint("LEFT", slotDrop, "RIGHT", 8, 0)
    local kindDrop = MakeDrop(bar, "Type", "kinds")
    kindDrop:SetPoint("LEFT", kindLabel, "RIGHT", 4, 0)

    local favorLabel = MakeFilterLabel(bar, "Favor")
    favorLabel:SetPoint("LEFT", kindDrop, "RIGHT", 8, 0)
    local favorLo = MakeFilterBox(bar, NUM_W, nil, true)
    favorLo:SetPoint("LEFT", favorLabel, "RIGHT", 4, 0)
    favorLo.store = "favorLo"
    local favorDash = MakeRangeDash(bar)
    favorDash:SetPoint("LEFT", favorLo, "RIGHT", 3, 0)
    local favorHi = MakeFilterBox(bar, NUM_W, nil, true)
    favorHi:SetPoint("LEFT", favorDash, "RIGHT", 3, 0)
    favorHi.store = "favorHi"

    local clear = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    clear:SetSize(CLEAR_W, FILTER_H)
    clear:SetPoint("RIGHT", 0, 0)
    clear:SetText("Clear")
    clear:SetScript("OnClick", ClearFilters)

    ChainFilterTab({ skillLo, skillHi, nameBox, levelLo, levelHi, favorLo, favorHi })

    panel.skillLo, panel.skillHi = skillLo, skillHi
    panel.nameBox = nameBox
    panel.levelLo, panel.levelHi = levelLo, levelHi
    panel.slotDrop, panel.kindDrop = slotDrop, kindDrop
    panel.favorLo, panel.favorHi = favorLo, favorHi
    panel.clearBtn = clear

    local catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("DIALOG")
    catcher:Hide()
    catcher:SetScript("OnClick", CloseMenus)
    panel.menuCatcher = catcher

    local menu = CreateFrame("Frame", nil, UIParent)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:EnableMouse(true)
    menu:Hide()
    local menuBg = menu:CreateTexture(nil, "BACKGROUND")
    menuBg:SetAllPoints()
    menuBg:SetColorTexture(0.08, 0.07, 0.05, 0.96)
    menu.rows = {}
    panel.filterMenu = menu

    local scroll = CreateFrame("ScrollFrame", "CrateClerkRecipesScroll", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", SIDE_W + 4, -(FILTER_BAR + 2))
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
        CloseMenus()
        panel:Hide()
    end
end

function ns.PaintRecipesFavorFooter()
    local frame = ns.frame
    if not frame then return end
    if frame.balance then frame.balance:SetText("") end
    if frame.ready then frame.ready:Hide() end
    if frame.recipeFavor then
        frame.recipeFavor:SetText("Total Merchant's Favor: " .. FavorMarkup(FavorHeld()))
        frame.recipeFavor:Show()
    end
end

function ns.HideRecipesFavorFooter()
    local frame = ns.frame
    if frame and frame.recipeFavor then frame.recipeFavor:Hide() end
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
