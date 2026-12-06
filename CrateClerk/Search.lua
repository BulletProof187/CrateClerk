-- Shift-click: TSM Shopping list, or under Auctionator/native a chat/AH item link.
local ADDON, ns = ...

local HINTS = { ["search the auction house"] = true, ["enter filter"] = true }
local format = string.format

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

-- Same path as shift-clicking an item from a bag: chat insert, or AH/Auctionator search when that UI wants it.
function ns.InsertItemLink(itemID, fallbackName)
    local link = ns.ItemLink(itemID, fallbackName)
    if not link then
        RequestItem(tonumber(itemID))
        ns.Say("|cffff4040Item link is not loaded yet. Try once more in a second.|r")
        return false
    end
    if ChatEdit_InsertLink and ChatEdit_InsertLink(link) then return true end
    -- Some Forever builds accept the bare hyperlink payload better without a color wrap.
    local bare = link:match("|H(item:[^|]+)|h")
    if bare and ChatEdit_InsertLink and ChatEdit_InsertLink("|H" .. bare .. "|h") then return true end
    local edit = ChatEdit_ChooseBoxForSend and ChatEdit_ChooseBoxForSend()
        or (ChatFrame1EditBox and ChatFrame1EditBox)
    if edit then
        if ChatFrame_OpenChat and not edit:IsShown() then ChatFrame_OpenChat("") end
        if edit.Insert then
            edit:Insert(link)
        else
            edit:SetText((edit:GetText() or "") .. link)
        end
        return true
    end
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
        if name and name ~= "" then names[#names + 1] = name end
    end
    if page == "crates" then
        add(ns.ItemLabel(row.crate.id, row.crate.fullName))
        local fill = row.best or row.choices[1]
        if fill then add(ns.ItemLabel(fill.id, fill.label)) end
    elseif page == "writs" then
        add(ns.ItemLabel(row.writID, row.order.title))
        add(ns.ItemLabel(row.order.item, row.order.label))
    else
        add(ns.ItemLabel(row.crate.id, row.crate.fullName))
    end
    return names
end

-- names may be strings, or { name = "...", qty = n } tables for plan Search in TSM.
function ns.RunShopping(names)
    if #names == 0 then return end
    -- Shopping search is TSM only. Auctionator is used for prices when TSM is absent, not for this click.
    if not ns.UsingTSM() then
        ns.Say("Shift-click searches TSM Shopping. Enable TradeSkillMaster, then /reload.")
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
            names[#names + 1] = { name = line.name, qty = buy }
        end
    end
    return names
end
