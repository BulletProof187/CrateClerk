-- Shift/Ctrl row clicks: chat link and/or AH search by itemID. TSM Shopping is the Plan button only.
local ADDON, ns = ...

local HINTS = { ["search the auction house"] = true, ["enter filter"] = true }
local format = string.format

local function IsChatEditBox(edit)
    if not edit then return false end
    local name = edit.GetName and edit:GetName()
    if name and (name:find("ChatFrame", 1, true) or name:find("ChatEdit", 1, true)) then
        return true
    end
    -- Unnamed chat edits still sit under a chat frame.
    local node = edit
    for _ = 1, 6 do
        if not node then break end
        local n = node.GetName and node:GetName()
        if n and n:find("ChatFrame", 1, true) then return true end
        node = node.GetParent and node:GetParent()
    end
    return false
end

-- Only a focused chat compose box counts — not the AH search field.
local function ActiveChatEdit()
    if ChatEdit_GetActiveWindow then
        local edit = ChatEdit_GetActiveWindow()
        if edit and (not edit.IsShown or edit:IsShown()) and IsChatEditBox(edit) then
            if not edit.HasFocus or edit:HasFocus() then return edit end
        end
    end
    if ACTIVE_CHAT_EDIT_BOX and IsChatEditBox(ACTIVE_CHAT_EDIT_BOX)
        and (not ACTIVE_CHAT_EDIT_BOX.IsShown or ACTIVE_CHAT_EDIT_BOX:IsShown())
        and ACTIVE_CHAT_EDIT_BOX.HasFocus and ACTIVE_CHAT_EDIT_BOX:HasFocus() then
        return ACTIVE_CHAT_EDIT_BOX
    end
    local edit = ChatFrame1EditBox
    if edit and edit.IsShown and edit:IsShown() and edit.HasFocus and edit:HasFocus() then
        return edit
    end
end

-- Forever: ChatFrameUtil.InsertLink is the real call. ChatEdit_InsertLink is its alias.
local function InsertChatLink(text)
    if not text or text == "" then return false end
    if ChatFrameUtil and ChatFrameUtil.InsertLink and ChatFrameUtil.InsertLink(text) then
        return true
    end
    if ChatEdit_InsertLink and ChatEdit_InsertLink(text) then return true end
    return false
end

local function PutLinkInEdit(edit, link)
    if not (edit and link) then return false end
    if edit.SetFocus then pcall(edit.SetFocus, edit) end
    if InsertChatLink(link) then return true end
    local bare = link:match("|H(item:[^|]+)|h")
    if bare and InsertChatLink("|H" .. bare .. "|h") then return true end
    if edit.Insert then
        edit:Insert(link)
        return true
    end
    if edit.SetText then
        edit:SetText((edit.GetText and edit:GetText() or "") .. link)
        return true
    end
    return false
end

local function AuctionSorts()
    if Enum and Enum.AuctionHouseSortOrder then
        return { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
    end
    return {}
end

local function FindAHSearchBox()
    local frame = AuctionHouseFrame
    if not frame then return nil end
    if frame.SearchBar and frame.SearchBar.SearchBox then return frame.SearchBar.SearchBox end
    if frame.BrowseFrame and frame.BrowseFrame.SearchBox then return frame.BrowseFrame.SearchBox end
    if frame.searchBox then return frame.searchBox end
    return nil
end

local function FillAHSearchBox(text)
    if not text or text == "" then return false end
    local box = FindAHSearchBox()
    if not (box and box.SetText) then return false end
    pcall(box.SetText, box, text)
    if box.SetFocus then pcall(box.SetFocus, box) end
    local bar = AuctionHouseFrame and AuctionHouseFrame.SearchBar
    if bar and bar.StartSearch then
        local ok = pcall(bar.StartSearch, bar)
        if ok then return true end
    end
    local entered = box.GetScript and box:GetScript("OnEnterPressed")
    if entered then
        local ok = pcall(entered, box)
        if ok then return true end
    end
    return true
end

-- Forever-confirmed: ChatEdit_InsertLink while the AH is open feeds AH search.
-- Then try the AH search box, SendSearchQuery, and a named browse query.
local function SearchAuctionForItem(itemID, link, fallbackName)
    itemID = tonumber(itemID)
    if not itemID then return false end
    if not (ns.AuctionHouseOpen and ns.AuctionHouseOpen()) then return false end

    if link then
        if InsertChatLink(link) then return true end
        local bare = link:match("|H(item:[^|]+)|h")
        if bare and InsertChatLink("|H" .. bare .. "|h") then return true end
    end

    local name = (ns.ItemLabel and ns.ItemLabel(itemID, fallbackName)) or fallbackName
    if name and tostring(name):match("^item:") then name = fallbackName end
    if FillAHSearchBox(name) then return true end

    if C_AuctionHouse and C_AuctionHouse.MakeItemKey and C_AuctionHouse.SendSearchQuery then
        local ok = pcall(C_AuctionHouse.SendSearchQuery, C_AuctionHouse.MakeItemKey(itemID), AuctionSorts(), true)
        if ok then return true end
    end

    if name and C_AuctionHouse and C_AuctionHouse.SendBrowseQuery then
        local ok = pcall(C_AuctionHouse.SendBrowseQuery, {
            searchString = name,
            sorts = AuctionSorts(),
            filters = {},
            itemClassFilters = {},
        })
        if ok then return true end
    end
    return false
end

-- Plain text only. A raw |Hitem in an addon edit box did not copy on Forever.
-- Never calls ChatFrame_OpenChat or ChatFrameUtil.OpenChat.
local function PlainCopyLine(itemID, link, fallbackName)
    local name = link and link:match("%[(.-)%]")
    if not name or name == "" then name = fallbackName end
    if name then name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
    if name and (name == "" or tostring(name):match("^item:")) then name = nil end
    itemID = tonumber(itemID)
    if name and itemID then return format("%s (%d)", name, itemID) end
    if itemID then return format("i:%d", itemID) end
    return name
end

local function CopyPopup()
    if ns.copyPopup then return ns.copyPopup end
    local frame = CreateFrame("Frame", "CrateClerkCopyPopup", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(400, 124)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    tinsert(UISpecialFrames, "CrateClerkCopyPopup")
    if frame.TitleText then
        frame.TitleText:SetText("Copy")
        if ns.UseQuestFont then ns.UseQuestFont(frame.TitleText, 16) end
    end
    if ns.PaintBorder then ns.PaintBorder(frame) end

    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", 16, -36)
    hint:SetText("Not a chat link. Ctrl+C copies this. Esc closes.")
    if ns.UseQuestFont then ns.UseQuestFont(hint, 12) end

    local shown = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    shown:SetPoint("TOPLEFT", 16, -54)
    shown:SetWidth(368)
    shown:SetJustifyH("LEFT")
    if ns.UseQuestFont then ns.UseQuestFont(shown, 13) end
    frame.shown = shown

    local edit = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    edit:SetAutoFocus(false)
    edit:SetPoint("TOPLEFT", 20, -76)
    edit:SetSize(356, 22)
    if edit.SetMaxLetters then edit:SetMaxLetters(180) end
    edit:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        frame:Hide()
    end)
    edit:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        frame:Hide()
    end)
    frame.edit = edit
    frame:Hide()
    ns.copyPopup = frame
    return frame
end

local function ShowPlainCopy(itemID, link, fallbackName)
    local text = PlainCopyLine(itemID, link, fallbackName)
    if not text or text == "" then return false end
    text = text:gsub("|", "")
    if text == "" then return false end
    local frame = CopyPopup()
    frame.shown:SetText(text)
    frame.edit:SetText(text)
    local got = frame.edit:GetText() or ""
    if itemID and not got:find(tostring(itemID), 1, true) then
        frame.edit:SetText(text)
    end
    frame:Show()
    frame.edit:SetFocus()
    frame.edit:HighlightText()
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function()
            if frame:IsShown() and frame.edit then
                frame.edit:SetFocus()
                frame.edit:HighlightText()
            end
        end)
    end
    return true
end

local function ReadItemInfo(key)
    if GetItemInfo then return GetItemInfo(key) end
    if C_Item and C_Item.GetItemInfo then return C_Item.GetItemInfo(key) end
end

local function RequestItem(itemID)
    if C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, itemID)
    elseif Item and Item.CreateFromItemID then
        local ok, item = pcall(Item.CreateFromItemID, Item, itemID)
        if ok and item and item.ContinueOnItemLoad then pcall(item.ContinueOnItemLoad, item, function() end) end
    else
        ReadItemInfo(itemID)
        ReadItemInfo("item:" .. itemID)
    end
end

-- Prefer the client's real link. Never invent bracket text like [item:12345].
function ns.ItemLink(itemID, fallbackName)
    itemID = tonumber(itemID)
    if not itemID then return nil end

    if Item and Item.CreateFromItemID then
        local ok, item = pcall(Item.CreateFromItemID, Item, itemID)
        if ok and item and item.IsItemDataCached and item:IsItemDataCached() and item.GetItemLink then
            local link = item:GetItemLink()
            if link and link ~= "" then return link end
        end
    end

    local name, link = ReadItemInfo(itemID)
    if not (link and link ~= "") then
        name, link = ReadItemInfo("item:" .. itemID)
    end
    if link and link ~= "" then return link end

    RequestItem(itemID)
    name, link = ReadItemInfo(itemID)
    if not (link and link ~= "") then
        name, link = ReadItemInfo("item:" .. itemID)
    end
    if link and link ~= "" then return link end

    local label = name or fallbackName or (ns.ItemLabel and ns.ItemLabel(itemID, fallbackName))
    if not label or label == "" or tostring(label):match("^item:") then
        return nil
    end
    -- Last resort when the client has a name but no link object yet.
    return format("|cffffffff|Hitem:%d::::::::::::::::::::|h[%s]|h|r", itemID, label)
end

function ns.ChatEditFocused()
    return ActiveChatEdit() ~= nil
end

-- Chat only (no AH search). Used for TSM Ctrl-click and TSM Shift when chat is focused.
-- Focused chat gets a real link. Otherwise a plain name and item id to copy.
function ns.LinkItemInChat(itemID, fallbackName)
    itemID = tonumber(itemID)
    local link = ns.ItemLink(itemID, fallbackName)
    if not link then
        RequestItem(itemID)
        ns.Say("|cffff4040Item link is not loaded yet. Try once more in a second.|r")
        return false
    end
    local active = ActiveChatEdit()
    if active and PutLinkInEdit(active, link) then return true end
    return ShowPlainCopy(itemID, link, fallbackName)
end

-- Priority: (1) focused chat → insert link, (2) AH open → insert-link / AH search, (3) plain copy.
function ns.InsertItemLink(itemID, fallbackName)
    itemID = tonumber(itemID)
    local link = ns.ItemLink(itemID, fallbackName)
    if not link then
        RequestItem(itemID)
        ns.Say("|cffff4040Item link is not loaded yet. Try once more in a second.|r")
        return false
    end

    local active = ActiveChatEdit()
    if active and PutLinkInEdit(active, link) then return true end

    if SearchAuctionForItem(itemID, link, fallbackName) then return true end

    if ShowPlainCopy(itemID, link, fallbackName) then return true end
    return false
end

local function NamedAncestor(frame)
    local node = frame
    while node do
        local name = node.GetName and node:GetName()
        if name then return name:find("^TSM") ~= nil end
        local parent = node:GetParent()
        if parent == UIParent then return true end
        node = parent
    end
    return false
end

local function CollectText(object, out)
    if not (object and object.GetRegions) then return end
    for _, region in ipairs({ object:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "FontString" then
            local text = region:GetText()
            if text and text ~= "" then out[#out + 1] = text end
        end
    end
end

local function NearSearchHint(edit)
    local texts = {}
    CollectText(edit, texts)
    for _, child in ipairs({ edit:GetChildren() }) do CollectText(child, texts) end
    local parent = edit:GetParent()
    if parent then
        CollectText(parent, texts)
        for _, child in ipairs({ parent:GetChildren() }) do CollectText(child, texts) end
    end
    for _, text in ipairs(texts) do
        if HINTS[text:lower()] then return true end
    end
end

local function Chain(frame)
    local parts, node = {}, frame
    while node and #parts < 6 do
        parts[#parts + 1] = (node.GetName and node:GetName()) or "?"
        node = node:GetParent()
    end
    return table.concat(parts, " < ")
end

function ns.FindShoppingBox()
    local forced = ns.db.tsmBox and _G[ns.db.tsmBox]
    if forced and forced.IsVisible and forced:IsVisible() then return forced end
    local best, score
    local frame = EnumerateFrames()
    while frame do
        if frame:GetObjectType() == "EditBox" and frame:IsVisible() and NamedAncestor(frame) then
            local rank = (frame:GetWidth() or 0) + (NearSearchHint(frame) and 10000 or 0)
            if not best or rank > score then best, score = frame, rank end
        end
        frame = EnumerateFrames(frame)
    end
    return best
end

function ns.ListShoppingBoxes()
    local frame = EnumerateFrames()
    local found = 0
    while frame do
        if frame:GetObjectType() == "EditBox" and frame:IsVisible() and NamedAncestor(frame) then
            found = found + 1
            ns.Say(string.format("%s  width %d  %s", frame:GetName() or "(unnamed)",
                frame:GetWidth() or 0, Chain(frame)))
        end
        frame = EnumerateFrames(frame)
    end
    if found == 0 then ns.Say("No TSM edit box is visible. Open Shopping first.") end
end

function ns.ShoppingNames(page, row)
    local names = {}
    local function add(name)
        if name and name ~= "" and not tostring(name):match("^item:") then
            names[#names + 1] = name
        end
    end
    if page == "crates" and row.crate then
        add(ns.ItemLabel(row.crate.id, row.crate.fullName or row.crate.name))
        local fill = row.best or (row.choices and row.choices[1])
        if fill then add(ns.ItemLabel(fill.id, fill.label)) end
    elseif page == "writs" and row.order then
        local writID = row.writID or (ns.WritItemID and ns.WritItemID(row.order))
        add(ns.ItemLabel(writID, row.order.title))
        add(ns.ItemLabel(row.order.item, row.order.label))
    elseif page == "receipts" and row.crate then
        add(ns.ItemLabel(row.crate.id, row.crate.fullName or row.crate.name))
        add(ns.ItemLabel(ns.RECEIPT_ITEM, ns.RECEIPT_LABEL))
    end
    return names
end

-- names may be strings, or { name = "...", qty = n } tables for plan Search in TSM.
function ns.RunShopping(names)
    if #names == 0 then return end
    -- Shopping search is TSM only. Auctionator is used for prices when TSM is absent, not for this click.
    if not ns.UsingTSM() then
        ns.Say("Search all in TSM needs TradeSkillMaster. Enable it, then /reload.")
        return
    end
    local parts = {}
    for i, entry in ipairs(names) do
        local name, qty = entry, nil
        if type(entry) == "table" then
            name, qty = entry.name, entry.qty
        end
        if name and name ~= "" then
            local part = name .. "/exact"
            if qty and qty > 0 then part = part .. "/x" .. qty end
            parts[#parts + 1] = part
        end
    end
    if #parts == 0 then return end
    local text = table.concat(parts, ";")
    local box = ns.FindShoppingBox()
    if not box then
        ns.Say("|cffff4040Open TSM Shopping, then try again.|r")
        return
    end
    pcall(box.SetFocus, box)
    box:SetText(text)
    local changed = box:GetScript("OnTextChanged")
    if changed then pcall(changed, box, true) end
    local entered = box:GetScript("OnEnterPressed")
    if entered then pcall(entered, box) end
    pcall(box.ClearFocus, box)
end

function ns.PlanShoppingList(plan)
    local names = {}
    if not plan then return names end
    for _, line in ipairs(plan.lines or {}) do
        local buy = line.buy or 0
        if buy > 0 and not line.skipped then
            -- Resolve display/catalog fallback to a live name only at the TSM fill boundary.
            local label = ns.ItemLabel(line.id, line.name)
            if label and label ~= "" and not tostring(label):match("^item:") then
                names[#names + 1] = { name = label, qty = buy }
            end
        end
    end
    return names
end
