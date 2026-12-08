-- Prices, scores, bag picks, and saved skips. No dependency on any other addon.
local ADDON, ns = ...

local floor, format = math.floor, string.format

local function ItemInfo(id)
    if GetItemInfo then return GetItemInfo(id) end
    if C_Item and C_Item.GetItemInfo then return C_Item.GetItemInfo(id) end
end

local function ItemCount(id)
    if not id then return 0 end
    if GetItemCount then return GetItemCount(id) or 0 end
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id) or 0 end
    return 0
end

-- Forever/mainline player bags: backpack 0, bag slots 1..NUM_BAG_SLOTS, then reagent bag.
-- Do not stop at NUM_BAG_SLOTS alone — that misses the reagent bag (often index 5).
local function ReagentBagCount()
    if type(NUM_REAGENTBAG_SLOTS) == "number" and NUM_REAGENTBAG_SLOTS > 0 then
        return NUM_REAGENTBAG_SLOTS
    end
    if Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag ~= nil then
        return 1
    end
    return 0
end

local function SlotCount(bag)
    if GetContainerNumSlots then
        local ok, n = pcall(GetContainerNumSlots, bag)
        if ok and type(n) == "number" then return n end
    end
    if C_Container and C_Container.GetContainerNumSlots then
        local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
        if ok and type(n) == "number" then return n end
    end
    return 0
end

-- Bag indices for backpack + equipped bags + reagent bag (not bank).
function ns.PlayerBagList()
    local list = {}
    local seen = {}
    local function add(bag)
        bag = tonumber(bag)
        if bag == nil or seen[bag] then return end
        seen[bag] = true
        list[#list + 1] = bag
    end
    local numBags = NUM_BAG_SLOTS or 4
    for bag = 0, numBags do add(bag) end
    local reagents = ReagentBagCount()
    if reagents > 0 then
        for i = 1, reagents do
            add(numBags + i)
        end
    else
        -- Forever quirk: reagent bag may exist at numBags+1 even when NUM_REAGENTBAG_SLOTS is unset.
        local probe = numBags + 1
        if SlotCount(probe) > 0 then add(probe) end
    end
    if Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag ~= nil then
        add(Enum.BagIndex.ReagentBag)
    end
    return list
end

local function SlotItem(bag, slot)
    if GetContainerItemID then
        local ok, itemID = pcall(GetContainerItemID, bag, slot)
        if ok and itemID then return itemID end
    end
    if C_Container and C_Container.GetContainerItemID then
        local ok, itemID = pcall(C_Container.GetContainerItemID, bag, slot)
        if ok and itemID then return itemID end
    end
    if GetContainerItemInfo then
        local ok, texture, count, locked, quality, readable, lootable, link, isFiltered, hasNoValue, itemID =
            pcall(GetContainerItemInfo, bag, slot)
        if ok and itemID then return itemID end
    end
    if C_Container and C_Container.GetContainerItemInfo then
        local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        if ok and info and info.itemID then return info.itemID end
    end
end

local function SlotStack(bag, slot)
    if GetContainerItemInfo then
        local ok, texture, count = pcall(GetContainerItemInfo, bag, slot)
        if ok and count then return count end
    end
    if C_Container and C_Container.GetContainerItemInfo then
        local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        if ok and info then return info.stackCount or 1 end
    end
    return 1
end

function ns.Say(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cffc4a15aCrateClerk|r: " .. tostring(text))
end

function ns.UseQuestFont(fs, size)
    if not fs then return end
    local file = "Fonts\\FRIZQT__.TTF"
    if GameFontHighlight and GameFontHighlight.GetFont then
        local path = GameFontHighlight:GetFont()
        if path and path ~= "" then file = path end
    end
    fs:SetFont(file, size or 12, "")
    fs:SetTextColor(1, 0.965, 0.878)
end

function ns.UseButtonFont(fs, size)
    ns.UseQuestFont(fs, size)
    if fs then fs:SetTextColor(1, 0.82, 0) end
end

function ns.ApplyScale()
    local scale = (ns.db and tonumber(ns.db.scale)) or 1
    if scale < 0.5 then scale = 0.5 elseif scale > 1.5 then scale = 1.5 end
    if ns.frame then ns.frame:SetScale(scale) end
    -- The fill button is a child of the window while it is docked, so the window scale already applies.
    if ns.useButton then
        if ns.frame and ns.useButton:GetParent() == ns.frame then
            ns.useButton:SetScale(1)
        else
            ns.useButton:SetScale(scale)
        end
    end
    if ns.auctionSheet then ns.auctionSheet:SetScale(scale) end
end

function ns.Coins(copper, onSheet)
    local dash = onSheet and "|cff1a1208-|r" or "|cff808080-|r"
    if copper == nil then return dash end
    local goldLetter = onSheet and "|cff6b4e0a" or "|cffffd700"
    local silverLetter = onSheet and "|cff1a1208" or "|cffc7c7cf"
    local copperLetter = onSheet and "|cff7a3e12" or "|cffeda55f"
    local sign = copper < 0
    copper = floor(math.abs(copper) + 0.5)
    local gold = floor(copper / 10000)
    local silver = floor((copper % 10000) / 100)
    local copperLeft = copper % 100
    local text
    if gold > 0 then
        text = format("%d%sg|r %02d%ss|r %02d%sc|r", gold, goldLetter, silver, silverLetter, copperLeft, copperLetter)
    elseif silver > 0 then
        text = format("%d%ss|r %02d%sc|r", silver, silverLetter, copperLeft, copperLetter)
    else
        text = format("%d%sc|r", copperLeft, copperLetter)
    end
    if sign then return (onSheet and "|cff1a1208-|r" or "|cff00ff00-|r") .. text end
    return text
end

function ns.Grouped(n)
    local s = tostring(floor((tonumber(n) or 0) + 0.5))
    local out, i = "", #s
    while i > 3 do
        out = "," .. s:sub(i - 2, i) .. out
        i = i - 3
    end
    return s:sub(1, i) .. out
end

function ns.DB()
    return ns.db
end

local function HalfEven(value)
    local whole = floor(value)
    local frac = value - whole
    if frac > 0.5 or (frac == 0.5 and whole % 2 == 1) then return whole + 1 end
    return whole
end

function ns.RepOf(base)
    local db = ns.db
    if db and db.legacyRep then return HalfEven(base * 1.1) end
    return base
end

function ns.UsingTSM()
    return TSM_API ~= nil and TSM_API.GetCustomPriceValue ~= nil
end

local function UsingAuctionator()
    return Auctionator and Auctionator.API and Auctionator.API.v1
        and Auctionator.API.v1.GetAuctionPriceByItemID ~= nil
end

function ns.PriceBook()
    if ns.UsingTSM() then return "TSM" end
    if UsingAuctionator() then return "Auctionator" end
    return "Native"
end

function ns.PriceOf(itemID)
    if not itemID or not ns.db then return nil end
    local book = ns.PriceBook()
    local ok, value
    if book == "TSM" then
        ok, value = pcall(TSM_API.GetCustomPriceValue, ns.db.priceSource, "i:" .. itemID)
    elseif book == "Auctionator" then
        ok, value = pcall(Auctionator.API.v1.GetAuctionPriceByItemID, ADDON, itemID)
    elseif book == "Native" then
        return ns.NativePriceOf(itemID)
    end
    if ok and type(value) == "number" and value > 0 then return value end
end

-- Bags always. Bank when withBank and the client can count bank items (bank closed is fine).
function ns.CountStock(itemID, withBank)
    if not itemID then return 0, 0, 0 end
    local bags = ItemCount(itemID)
    if not withBank then return bags, 0, 0 end
    local all = bags
    if GetItemCount then
        all = GetItemCount(itemID, true) or bags
    elseif C_Item and C_Item.GetItemCount then
        all = C_Item.GetItemCount(itemID, true) or bags
    else
        return bags, 0, 0
    end
    local bank = math.max(0, all - bags)
    return bags, bank, 0
end

function ns.ItemLabel(itemID, fallback)
    itemID = tonumber(itemID)
    local name = itemID and ItemInfo(itemID)
    if name then return name end
    if itemID then ns.RequestLoad(itemID) end
    return fallback or (itemID and ("item:" .. itemID)) or nil
end

function ns.CountItem(itemID)
    return ItemCount(itemID)
end

function ns.FavorOnHand()
    if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
        local info = C_CurrencyInfo.GetCurrencyInfo(ns.FAVOR_CURRENCY)
        return info and info.quantity
    end
    if GetCurrencyInfo then
        local _, amount = GetCurrencyInfo(ns.FAVOR_CURRENCY)
        return amount
    end
end

function ns.SupplyStanding()
    local faction = UnitFactionGroup("player")
    local id = faction and ns.SUPPLY_FACTION[faction]
    if not id then return nil end
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local data = C_Reputation.GetFactionDataByID(id)
        return data and data.reaction or 0
    end
    if GetFactionInfoByID then
        local name, _, standing = GetFactionInfoByID(id)
        return name and standing or 0
    end
end

function ns.CanBuyReceipts()
    local standing = ns.SupplyStanding()
    if standing == nil then return true end
    return standing >= ns.FRIENDLY
end

function ns.Vendor(which)
    local side = ns.VENDORS[UnitFactionGroup("player") or ""] or ns.VENDORS.Horde
    return side[which]
end

function ns.IsSkipped(page, key)
    local db = ns.db
    local bag = db and db.skip and db.skip[page]
    return bag and bag[key] and true or false
end

function ns.SetSkipped(page, key, on)
    local db = ns.db
    db.skip[page] = db.skip[page] or {}
    db.skip[page][key] = on and true or nil
end

function ns.ClearPageSkips(page)
    if ns.db and ns.db.skip then ns.db.skip[page] = {} end
end

function ns.SortRising(page)
    local flag = ns.db and ns.db.sortAsc and ns.db.sortAsc[page]
    if flag == nil then return true end
    return flag and true or false
end

function ns.ChooseSort(page, key)
    local db = ns.db
    if db.sort[page] == key then
        db.sortAsc[page] = not ns.SortRising(page)
    else
        db.sort[page] = key
        db.sortAsc[page] = true
    end
end

function ns.OrderRows(rows, page, key, labelOf)
    local rising = ns.SortRising(page)
    table.sort(rows, function(a, b)
        local left, right
        if key == "name" then
            left, right = labelOf(a), labelOf(b)
        else
            left, right = a[key], b[key]
        end
        if left == nil and right == nil then return labelOf(a) < labelOf(b) end
        if left == nil then return false end
        if right == nil then return true end
        if left == right then return labelOf(a) < labelOf(b) end
        if rising then return left < right end
        return left > right
    end)
end

local function Payout(crate)
    local base = ns.PAYOUT[crate.tier][crate.kind]
    local fixes = ns.db.rewardFixes
    local fix = fixes[crate.tier] and fixes[crate.tier][crate.kind]
    if fix then return fix.favor or base.favor, fix.coin or base.coin end
    return base.favor, base.coin
end
ns.Payout = Payout

local function CheaperFirst(a, b)
    if a.cost and b.cost then return a.cost < b.cost end
    return a.cost ~= nil
end

function ns.ScoreCrate(crate)
    local row = { crate = crate, choices = {} }
    local favor, coin = Payout(crate)
    row.favor, row.coin = favor, coin
    row.level = ns.RANK[crate.tier].level
    row.rankOrder = ns.RANK[crate.tier].order
    row.bags = ItemCount(crate.id)
    row.empty = ns.PriceOf(crate.id)
    row.nameKey = (crate.name or ""):lower()
    for _, bundle in ipairs(crate.bundles) do
        local unit = ns.PriceOf(bundle.id)
        row.choices[#row.choices + 1] = {
            id = bundle.id,
            count = bundle.count,
            label = bundle.label,
            unit = unit,
            cost = unit and unit * bundle.count,
        }
    end
    table.sort(row.choices, CheaperFirst)
    local top = row.choices[1]
    if top and top.cost then
        row.best = top
        row.fill = top.cost
        row.fillName = top.label:lower()
        local crateCost = row.empty
        if crateCost then
            row.spent = row.fill + crateCost
            row.net = row.spent - (coin or 0)
            if favor and favor > 0 then row.each = row.net / favor end
        end
    end
    if ns.IsSkipped("crates", crate.id) then
        row.skipped = true
        row.each, row.net, row.spent = nil, nil, nil
    end
    return row
end

function ns.CrateRows()
    local rows = {}
    for _, crate in ipairs(ns.CRATES) do
        rows[#rows + 1] = ns.ScoreCrate(crate)
    end
    ns.OrderRows(rows, "crates", ns.db.sort.crates or "each", function(row) return row.nameKey end)
    return rows
end

function ns.CheapestFavor()
    local best, from
    for _, crate in ipairs(ns.CRATES) do
        local row = ns.ScoreCrate(crate)
        if row.each and (not best or row.each < best) then
            best, from = row.each, row
        end
    end
    return best, from
end

ns.seenWritName = {}

local function RememberWritItem(itemID)
    local order = ns.writByItemID[itemID]
    local name = ItemInfo(itemID)
    if name then ns.seenWritName[itemID] = name end
    if order then
        order.foundID = itemID
        return order
    end
    if not name then return end
    order = ns.writByTitle[name]
    if order then
        order.foundID = itemID
        if not order.staticID then
            order.staticID = itemID
            ns.writByItemID[itemID] = order
        end
    end
    return order
end

function ns.ScanWritItems()
    for _, order in ipairs(ns.WRITS) do
        local id = order.staticID
        if id and not ns.seenWritName[id] then
            if not RememberWritItem(id) then ns.RequestLoad(id) end
        end
    end
    for itemID = ns.WRIT_SCAN_MIN, ns.WRIT_SCAN_MAX do
        if not ns.seenWritName[itemID] and not ns.writByItemID[itemID] then
            if not RememberWritItem(itemID) then ns.RequestLoad(itemID) end
        end
    end
end

function ns.NoteWritItem(itemID)
    if not itemID then return end
    if itemID < ns.WRIT_SCAN_MIN or itemID > ns.WRIT_SCAN_MAX then
        if not ns.writByItemID[itemID] then return end
    end
    if ns.seenWritName[itemID] and ns.writByItemID[itemID] then return end
    return RememberWritItem(itemID)
end

function ns.WritItemID(order)
    return ns.WritKey(order)
end

function ns.ScoreWrit(order)
    local row = { order = order, rep = ns.RepOf(order.rep) }
    row.writID = ns.WritItemID(order)
    row.writ = ns.PriceOf(row.writID)
    row.unit = ns.PriceOf(order.item)
    row.materials = row.unit and row.unit * order.count
    row.writs = row.writID and ItemCount(row.writID) or 0
    row.items = ItemCount(order.item)
    row.nameKey = (order.label or ""):lower()
    row.trade = (order.trade or ""):lower()
    row.rankOrder = ns.WRIT_RANK[order.rank]
    if row.writ and row.materials then
        row.sum = row.writ + row.materials
        row.each = row.sum / row.rep
    end
    local skipKey = ns.WritKey(order)
    if skipKey and ns.IsSkipped("writs", skipKey) then
        row.skipped = true
        row.sum, row.each = nil, nil
    end
    return row
end

function ns.WritRows()
    local rows, priced = {}, false
    for _, order in ipairs(ns.WRITS) do
        local row = ns.ScoreWrit(order)
        if row.writ or row.unit then priced = true end
        if not ns.db.listedOnly or row.writ then rows[#rows + 1] = row end
    end
    ns.OrderRows(rows, "writs", ns.db.sort.writs or "each", function(row) return row.nameKey end)
    return rows, priced
end

function ns.ScoreReceipt(crate, favorEach, favorFrom)
    local row = {
        crate = crate,
        rep = ns.RepOf(ns.RECEIPT_REP),
        coin = ns.RECEIPT_COIN,
        favorEach = favorEach,
        favorFrom = favorFrom,
    }
    row.receipt = favorEach and favorEach * ns.RECEIPT_FAVOR
    if crate then
        row.rankOrder = ns.RANK[crate.tier].order
        row.bags = ItemCount(crate.id)
        row.empty = ns.PriceOf(crate.id)
        row.nameKey = (crate.name or ""):lower()
    end
    if row.empty and row.receipt then
        row.spent = row.empty + row.receipt
        row.net = row.spent - row.coin
        row.each = row.net / row.rep
    end
    if crate and ns.IsSkipped("receipts", crate.id) then
        row.skipped = true
        row.spent, row.net, row.each = nil, nil, nil
    end
    return row
end

function ns.ReceiptRows()
    local favorEach, favorFrom = ns.CheapestFavor()
    local rows, priced = {}, false
    for _, crate in ipairs(ns.CRATES) do
        local row = ns.ScoreReceipt(crate, favorEach, favorFrom)
        if row.empty then priced = true end
        if row.empty or row.bags > 0 then rows[#rows + 1] = row end
    end
    ns.OrderRows(rows, "receipts", ns.db.sort.receipts or "each", function(row) return row.nameKey end)
    return rows, priced, favorEach, favorFrom
end

function ns.WalkBags()
    local held = {}
    for _, bag in ipairs(ns.PlayerBagList()) do
        for slot = 1, SlotCount(bag) do
            local itemID = SlotItem(bag, slot)
            if itemID then
                local stack = SlotStack(bag, slot)
                local entry = held[itemID]
                if not entry then
                    entry = { count = 0, stack = 0 }
                    held[itemID] = entry
                end
                entry.count = entry.count + stack
                if stack > entry.stack then
                    entry.stack, entry.bag, entry.slot = stack, bag, slot
                end
            end
        end
    end
    return held
end

-- Same copper-per-Favor math as Crates tab ScoreCrate.each (lowest is best).
-- Does not apply the Crates-tab Skip wipe — Stamp uses Receipts skips only.
local function HeldCrateEach(crate)
    local favor, coin = Payout(crate)
    local empty = ns.PriceOf(crate.id)
    if not empty or not favor or favor <= 0 then return nil, empty end
    local fillCost
    for _, bundle in ipairs(crate.bundles) do
        local unit = ns.PriceOf(bundle.id)
        if unit then
            local cost = unit * bundle.count
            if not fillCost or cost < fillCost then fillCost = cost end
        end
    end
    if not fillCost then return nil, empty end
    return (empty + fillCost - (coin or 0)) / favor, empty
end

-- Stamp receipt target: held empty crate with the lowest Crates-tab "Each".
-- Prefers priced each; ties → lower empty price, then first bag/slot found.
-- If no held crate has Each, falls back to lowest empty AH price (never treats missing price as 0).
function ns.CheapestHeldCrate()
    local best, bag, slot, bestEach, bestEmpty
    local fall, fallBag, fallSlot, fallEmpty
    for _, container in ipairs(ns.PlayerBagList()) do
        for slotIndex = 1, SlotCount(container) do
            local itemID = SlotItem(container, slotIndex)
            local crate = itemID and ns.crateByID[itemID]
            if crate and not ns.IsSkipped("receipts", crate.id) then
                local each, empty = HeldCrateEach(crate)
                if each then
                    if not bestEach
                        or each < bestEach
                        or (each == bestEach and empty and bestEmpty and empty < bestEmpty) then
                        best, bag, slot, bestEach, bestEmpty = crate, container, slotIndex, each, empty
                    end
                elseif not best then
                    -- Unpriced / incomplete Each: only used if nothing with Each is held.
                    if empty then
                        if not fallEmpty or empty < fallEmpty then
                            fall, fallBag, fallSlot, fallEmpty = crate, container, slotIndex, empty
                        end
                    elseif not fall then
                        fall, fallBag, fallSlot = crate, container, slotIndex
                    end
                end
            end
        end
    end
    if best then return best, bag, slot, bestEach end
    return fall, fallBag, fallSlot, fallEmpty
end

function ns.BestHeldFill()
    ns.fillReason = nil
    local held = ns.WalkBags()
    local level = UnitLevel("player") or 1
    local best, sawCrate, sawLevel
    for itemID, entry in pairs(held) do
        local crate = ns.crateByID[itemID]
        if crate and not ns.IsSkipped("crates", crate.id) then
            sawCrate = true
            if level >= ns.RANK[crate.tier].level then
                sawLevel = true
                local favor, coin = Payout(crate)
                local crateCost = ns.PriceOf(itemID) or 0
                for _, bundle in ipairs(crate.bundles) do
                    local have = held[bundle.id]
                    if have and have.count >= bundle.count and favor and favor > 0 then
                        local unit = ns.PriceOf(bundle.id) or 0
                        local each = (crateCost + unit * bundle.count - (coin or 0)) / favor
                        if not best or each < best.each then
                            best = {
                                crate = crate,
                                crateBag = entry.bag,
                                crateSlot = entry.slot,
                                bundle = bundle,
                                fillBag = have.bag,
                                fillSlot = have.slot,
                                each = each,
                            }
                        end
                    end
                end
            end
        end
    end
    if not best then
        if not sawCrate then
            ns.fillReason = "No empty crate in your bags."
        elseif not sawLevel then
            ns.fillReason = "Your empty crates are above your level."
        else
            ns.fillReason = "You are short the materials to fill a crate."
        end
        return nil
    end
    local market = ns.CheapestFavor()
    if market and market > 0 then
        best.market = market
        best.ratio = best.each / market
        best.warn = best.ratio > 3
    end
    return best
end

function ns.RequestLoad(itemID)
    if C_Item and C_Item.RequestLoadItemDataByID then
        C_Item.RequestLoadItemDataByID(itemID)
    end
end
