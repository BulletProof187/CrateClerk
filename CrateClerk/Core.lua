-- Prices, scores, bag picks, and saved skips. No dependency on any other addon.
local ADDON, ns = ...

local floor, format = math.floor, string.format

-- Keep in sync with CrateClerk.toc ## Version (scripts/verify.ps1 checks both).
ns.ADDON_VERSION = "2.2.0"

-- Major.minor for splash / "significant update" gating (patch z ignored).
function ns.VersionXY(version)
    local text = tostring(version or ns.ADDON_VERSION or "")
    local x, y = text:match("^(%d+)%.(%d+)")
    return tonumber(x), tonumber(y)
end

function ns.VersionXYLabel(version)
    local x, y = ns.VersionXY(version)
    if not x then return nil end
    return tostring(x) .. "." .. tostring(y or 0)
end

-- Forever 1.60.1: global GetAddOnMetadata is missing; use C_AddOns (pcall — raises on bad name).
function ns.AddonVersion()
    local function read(fn)
        if not fn then return nil end
        local ok, value = pcall(fn, ADDON, "Version")
        if ok and value and value ~= "" then return tostring(value) end
    end
    return read(GetAddOnMetadata)
        or read(C_AddOns and C_AddOns.GetAddOnMetadata)
        or ns.ADDON_VERSION
end

local function ItemInfo(id)
    if GetItemInfo then return GetItemInfo(id) end
    if C_Item and C_Item.GetItemInfo then return C_Item.GetItemInfo(id) end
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

-- Forever character bank tabs are Enum.BagIndex 6-14. BANK_CONTAINER is nil on
-- 71542, so BANK_CONTAINER or -1 is the keyring. BankBag_1 is not on this enum.
function ns.BankBagList()
    local list = {}
    local first, last = 6, 14
    if Enum and Enum.BagIndex then
        if Enum.BagIndex.CharacterBankTab_1 ~= nil then
            first = Enum.BagIndex.CharacterBankTab_1
        end
        if Enum.BagIndex.CharacterBankTab_9 ~= nil then
            last = Enum.BagIndex.CharacterBankTab_9
        end
    end
    if last < first then last = first end
    for bag = first, last do
        list[#list + 1] = bag
    end
    return list
end

local function BagInventorySlot(bagIndex)
    if C_Container and C_Container.ContainerIDToInventoryID then
        local ok, inv = pcall(C_Container.ContainerIDToInventoryID, bagIndex)
        if ok and inv then return inv end
    end
    if ContainerIDToInventoryID then
        local ok, inv = pcall(ContainerIDToInventoryID, bagIndex)
        if ok and inv then return inv end
    end
end

local function InventoryItemID(slot)
    if slot == nil or not GetInventoryItemID then return nil end
    return GetInventoryItemID("player", slot)
end

local function InventoryStack(slot)
    if slot == 0 and GetInventoryItemCount then
        local n = GetInventoryItemCount("player", 0)
        if type(n) == "number" and n > 0 then return n end
    end
    return 1
end

-- Writ papers, sealed writs, receipt, crate items, crate fillings, and writ deliveries.
function ns.IsWritOwnedCatalogID(itemID)
    itemID = tonumber(itemID)
    if not itemID then return false end
    if ns.writByItemID and ns.writByItemID[itemID] then return true end
    if ns.crateByID and ns.crateByID[itemID] then return true end
    if itemID == ns.SEALED_WRIT or itemID == ns.RECEIPT_ITEM then return true end
    if ns.SEALED_WRIT_BY_RANK then
        for _, info in pairs(ns.SEALED_WRIT_BY_RANK) do
            if info and info.id == itemID then return true end
        end
    end
    for _, order in ipairs(ns.WRITS or {}) do
        if order.item == itemID then return true end
    end
    for _, crate in ipairs(ns.CRATES or {}) do
        for _, bundle in ipairs(crate.bundles or {}) do
            if bundle.id == itemID then return true end
        end
    end
    return false
end

local function NoteSlottedBag(rows, counts, bagIndex, kind)
    local inv = BagInventorySlot(bagIndex)
    if not inv then return end
    -- Tab 6 inventory slot 64 is Character Bank Tab Bag (DNT), not a player bag.
    if inv == 64 then return end
    local id = InventoryItemID(inv)
    if not id then return end
    counts[id] = (counts[id] or 0) + 1
    rows[#rows + 1] = { kind = kind, bag = bagIndex, inv = inv, id = id, count = 1 }
end

-- Equipped bag items, bank-tab bags, and worn catalog gear. Contents stay in the grids.
function ns.EquippedOwnedRows()
    local rows, counts = {}, {}
    for bag = 1, NUM_BAG_SLOTS or 4 do
        NoteSlottedBag(rows, counts, bag, "bag")
    end
    if Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag ~= nil then
        NoteSlottedBag(rows, counts, Enum.BagIndex.ReagentBag, "reagent")
    else
        local probe = (NUM_BAG_SLOTS or 4) + ReagentBagCount()
        if probe > (NUM_BAG_SLOTS or 4) then
            NoteSlottedBag(rows, counts, probe, "reagent")
        end
    end
    for _, bag in ipairs(ns.BankBagList()) do
        NoteSlottedBag(rows, counts, bag, "bankbag")
    end
    for slot = 0, 19 do
        local id = InventoryItemID(slot)
        if id and ns.IsWritOwnedCatalogID(id) then
            rows[#rows + 1] = {
                kind = "gear",
                inv = slot,
                id = id,
                count = InventoryStack(slot),
            }
        end
    end
    return rows, counts
end

-- Bag items equipped in player/bank container slots (not stacks inside those containers).
function ns.SlottedContainerItemCounts()
    local _, counts = ns.EquippedOwnedRows()
    return counts
end

local function SlotItem(bag, slot)
    if C_Container and C_Container.GetContainerItemID then
        local ok, itemID = pcall(C_Container.GetContainerItemID, bag, slot)
        if ok and itemID then return itemID end
    end
    if GetContainerItemID then
        local ok, itemID = pcall(GetContainerItemID, bag, slot)
        if ok and itemID then return itemID end
    end
    if C_Container and C_Container.GetContainerItemInfo then
        local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        if ok and info and info.itemID then return info.itemID end
    end
    if GetContainerItemInfo then
        local ok, texture, count, locked, quality, readable, lootable, link, isFiltered, hasNoValue, itemID =
            pcall(GetContainerItemInfo, bag, slot)
        if ok and itemID then return itemID end
    end
end

local function SlotStack(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        if ok and info then return info.stackCount or 1 end
    end
    if GetContainerItemInfo then
        local ok, texture, count = pcall(GetContainerItemInfo, bag, slot)
        if ok and count then return count end
    end
    return 1
end

-- Soulbound writ deliveries cannot be handed in (Forever writ rule, reported).
-- A missing or secret isBound flag still counts the stack.
function ns.ContainerSlotBound(bag, slot)
    if not (C_Container and C_Container.GetContainerItemInfo) then return false end
    local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
    if not ok or type(info) ~= "table" then return false end
    local bound = info.isBound
    if issecretvalue and issecretvalue(bound) then return false end
    return bound and true or false
end

local function SkipBoundDelivery(bag, slot, itemID)
    return ns.writDeliveryByID and ns.writDeliveryByID[itemID] and ns.ContainerSlotBound(bag, slot)
end

local function CountInContainers(bagList, itemID)
    itemID = tonumber(itemID)
    if not itemID or not bagList then return 0 end
    local total = 0
    for _, bag in ipairs(bagList) do
        for slot = 1, SlotCount(bag) do
            if SlotItem(bag, slot) == itemID and not SkipBoundDelivery(bag, slot, itemID) then
                total = total + SlotStack(bag, slot)
            end
        end
    end
    return total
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
    -- News/splash is parented to UIParent (like Options); apply the same scale as the main window.
    if ns.splashFrame then ns.splashFrame:SetScale(scale) end
end

-- asProfit net/profit colors (UI vs auction sheet). Mild green / mild red —
-- same softness either way so Net reward / Net profit tips and columns match.
local PROFIT_POS = "|cff6dff9a"
local PROFIT_NEG = "|cffff7373" -- ~1, 0.45, 0.45
local PROFIT_POS_SHEET = "|cff2a6b2a"
local PROFIT_NEG_SHEET = "|cffb05050"

local COPPER_PER_SILVER = 100
local COPPER_PER_GOLD = 10000

-- Parse player money text → copper. Empty / whitespace → nil (callers treat as “no limit”
-- or “use default”). Based on TSM MoneyFormatter.FromString (g/s/c, strip colors /
-- thousands separators, reject leftover junk), extended with gold/silver/copper words
-- and optional spaces. Bare digits = gold. Blizzard MoneyInputFrame has no string parser.
-- Returns nil when the text is empty or invalid.
function ns.ParseMoney(text)
    if text == nil then return nil end
    text = tostring(text):match("^%s*(.-)%s*$") or ""
    if text == "" then return nil end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    text = text:gsub(",", "")
    text = text:lower()
    text = text:gsub("golds?", "g"):gsub("silvers?", "s"):gsub("coppers?", "c")

    local gold = tonumber(text:match("(%d+)%s*g"))
    local silver = tonumber(text:match("(%d+)%s*s"))
    local copper = tonumber(text:match("(%d+)%s*c"))
    if not gold and not silver and not copper then
        local bare = tonumber(text:match("^(%d+)$"))
        if bare then return bare * COPPER_PER_GOLD end
        return nil
    end

    local test = text
    if gold then test = test:gsub("(%d+)%s*g", "", 1) end
    if silver then test = test:gsub("(%d+)%s*s", "", 1) end
    if copper then test = test:gsub("(%d+)%s*c", "", 1) end
    if (test:match("^%s*(.-)%s*$") or "") ~= "" then return nil end

    return (gold or 0) * COPPER_PER_GOLD + (silver or 0) * COPPER_PER_SILVER + (copper or 0)
end

-- Plain edit-box form (no colors): "5g 30s 12c". Empty string when nil/≤0.
function ns.FormatMoneyInput(copper)
    if copper == nil then return "" end
    copper = floor(copper + 0.5)
    if copper <= 0 then return "" end
    local gold = floor(copper / COPPER_PER_GOLD)
    local silver = floor((copper % COPPER_PER_GOLD) / COPPER_PER_SILVER)
    local copperLeft = copper % COPPER_PER_SILVER
    local parts = {}
    if gold > 0 then parts[#parts + 1] = gold .. "g" end
    if silver > 0 then parts[#parts + 1] = silver .. "s" end
    if copperLeft > 0 or #parts == 0 then parts[#parts + 1] = copperLeft .. "c" end
    return table.concat(parts, " ")
end

-- asProfit: digits and spaces stay mild green (gain) or mild red (loss).
-- Each g/s/c letter uses its coin color, then the profit color is opened again
-- so a later |r cannot drop the tint. Default/cost mode: negative uses a green minus only.
function ns.Coins(copper, onSheet, asProfit)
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
    local profitTint
    if asProfit then
        if sign then
            profitTint = onSheet and PROFIT_NEG_SHEET or PROFIT_NEG
        elseif copper > 0 then
            profitTint = onSheet and PROFIT_POS_SHEET or PROFIT_POS
        end
    end
    -- Letter color, then |r, then the profit color again so the next digits stay tinted.
    local function chunk(digits, letterColor, letter)
        local text = tostring(digits) .. letterColor .. letter .. "|r"
        if profitTint then text = text .. profitTint end
        return text
    end
    local text
    if gold > 0 then
        text = chunk(gold, goldLetter, "g") .. " " .. chunk(format("%02d", silver), silverLetter, "s")
            .. " " .. chunk(format("%02d", copperLeft), copperLetter, "c")
    elseif silver > 0 then
        text = chunk(silver, silverLetter, "s") .. " " .. chunk(format("%02d", copperLeft), copperLetter, "c")
    else
        text = chunk(copperLeft, copperLetter, "c")
    end
    if sign then
        if profitTint then return profitTint .. "-" .. text end
        local minus = onSheet and "|cff1a1208-|r" or "|cff00ff00-|r"
        return minus .. text
    end
    if profitTint then return profitTint .. text end
    return text
end

-- "{qty} {unit}" ± profit-signed money (Writs Net reward / material tip lines).
-- profit nil → qty/unit only, plus an optional missing-AH note (writ tips).
-- Explicit "+" when profit > 0. A note is ignored when profit is present.
function ns.NetRewardText(qty, unit, profit, gap)
    qty = qty or "?"
    unit = unit or "rep"
    if profit == nil then
        if gap and gap ~= "" then
            return format("%s %s, %s", qty, unit, gap)
        end
        return format("%s %s", qty, unit)
    end
    local money = ns.Coins(profit, nil, true)
    if profit > 0 then
        return format("%s %s +%s", qty, unit, money)
    end
    return format("%s %s %s", qty, unit, money)
end

-- Same "{qty} {unit} ± money" shape as NetRewardText.
-- approximate inserts ", approx. " between the unit and the signed money (no money → no prefix).
function ns.ExpectedValueText(qty, unit, profit, approximate)
    qty = qty or "?"
    unit = unit or "rep"
    if profit == nil then
        return format("%s %s", qty, unit)
    end
    local money = ns.Coins(profit, nil, true)
    if profit > 0 then
        money = "+" .. money
    end
    if approximate then
        return format("%s %s, approx. %s", qty, unit, money)
    end
    return format("%s %s %s", qty, unit, money)
end

-- Standard item-name quality ids used for rank bands (Poor gray … Legendary orange).
-- Live RGB from C_Item.GetItemQualityColor; hex fallback matches the usual name colors.
local RANK_QUALITY_HEX = {
    [0] = "9d9d9d",
    [1] = "ffffff",
    [2] = "1eff00",
    [3] = "0070dd",
    [4] = "a335ee",
    [5] = "ff8000",
}
-- Best band first: orange, purple, blue, green, white, gray.
local RANK_BAND_QUALITY = { 5, 4, 3, 2, 1, 0 }

local function QualityMarkup(quality)
    quality = tonumber(quality)
    if not quality then return "|cffffffff" end
    if C_Item and C_Item.GetItemQualityColor then
        local r, g, b = C_Item.GetItemQualityColor(quality)
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then
            return format("|cff%02x%02x%02x",
                floor(r * 255 + 0.5), floor(g * 255 + 0.5), floor(b * 255 + 0.5))
        end
    end
    local hex = RANK_QUALITY_HEX[quality]
    if hex then return "|cff" .. hex end
    local data = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if data and data.hex then return data.hex end
    return "|cffffffff"
end

local function OrdinalBest(n)
    n = tonumber(n) or 0
    local mod100 = n % 100
    if mod100 >= 11 and mod100 <= 13 then return tostring(n) .. "th" end
    local mod10 = n % 10
    if mod10 == 1 then return tostring(n) .. "st" end
    if mod10 == 2 then return tostring(n) .. "nd" end
    if mod10 == 3 then return tostring(n) .. "rd" end
    return tostring(n) .. "th"
end

-- Split n ranked rows as evenly as possible into six bands. Position 1 is best.
local function RankBandQuality(pos, n)
    if not pos or not n or n < 1 then return 1 end
    local base = floor(n / 6)
    local extra = n % 6
    local cursor = 0
    for band = 1, 6 do
        local size = base + ((band <= extra) and 1 or 0)
        cursor = cursor + size
        if pos <= cursor then return RANK_BAND_QUALITY[band] end
    end
    return 0
end

local function BuildRankMap(entries)
    table.sort(entries, function(a, b)
        if a.each ~= b.each then return a.each < b.each end
        return a.key < b.key
    end)
    local n = #entries
    local map = {}
    local rank = 1
    local firstPos = 1
    for i = 1, n do
        if i > 1 and entries[i].each ~= entries[i - 1].each then
            rank = i
            firstPos = i
        end
        map[entries[i].key] = {
            rank = rank,
            quality = RankBandQuality(firstPos, n),
        }
    end
    return map
end

local function ShowRankOn()
    return not ns.db or ns.db.tipRank ~= false
end

-- Competition rank by Per favor (crates) or Cost per rep (writs), lowest = 1st.
-- Skip-ticked rows already have each = nil and stay out of the pool.
function ns.RankSuffix(kind, key)
    if not ShowRankOn() or key == nil then return "" end
    local entries = {}
    if kind == "crate" then
        if not ns.CRATES then return "" end
        for _, crate in ipairs(ns.CRATES) do
            local row = ns.ScoreCrate(crate)
            if row.each then
                entries[#entries + 1] = { key = crate.id, each = row.each }
            end
        end
    elseif kind == "writ" then
        if not ns.WRITS then return "" end
        for _, order in ipairs(ns.WRITS) do
            local row = ns.ScoreWrit(order)
            local writKey = ns.WritKey(order)
            if row.each and writKey then
                entries[#entries + 1] = { key = writKey, each = row.each }
            end
        end
    else
        return ""
    end
    if #entries == 0 then return "" end
    local info = BuildRankMap(entries)[key]
    if not info then return "" end
    return " " .. QualityMarkup(info.quality) .. "(" .. OrdinalBest(info.rank) .. " best)|r"
end

function ns.WithRank(text, kind, key)
    text = text or ""
    return text .. ns.RankSuffix(kind, key)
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

local function HalfEven(value)
    local whole = floor(value)
    local frac = value - whole
    if frac > 0.5 or (frac == 0.5 and whole % 2 == 1) then return whole + 1 end
    return whole
end

-- Forever-confirmed: Diplomat Legacy talent tree 1189 node 110314; each rank = +2% rep.
local DIPLOMAT_TREE = 1189
local DIPLOMAT_NODE = 110314

function ns.ReadDiplomatRank()
    local T = C_Traits
    if not (T and T.GetConfigIDByTreeID and T.GetNodeInfo) then return nil end
    local okCfg, configID = pcall(T.GetConfigIDByTreeID, DIPLOMAT_TREE)
    if not (okCfg and configID) then return nil end
    local okInfo, info = pcall(T.GetNodeInfo, configID, DIPLOMAT_NODE)
    if not (okInfo and type(info) == "table") then return nil end
    local rank = tonumber(info.activeRank)
    if not rank then return nil end
    rank = math.floor(rank + 0.5)
    if rank < 0 then rank = 0 end
    if rank > 5 then rank = 5 end
    return rank
end

function ns.DiplomatRank()
    local db = ns.db
    if not db then return 0 end
    local key = ns.CharKey and ns.CharKey() or "?"
    db.diplomatRanks = db.diplomatRanks or {}
    local rank = tonumber(db.diplomatRanks[key])
    if not rank then return 0 end
    rank = math.floor(rank + 0.5)
    if rank < 0 then return 0 end
    if rank > 5 then return 5 end
    return rank
end

function ns.SetDiplomatRank(rank)
    local db = ns.db
    if not db then return end
    rank = tonumber(rank)
    if not rank then return end
    rank = math.floor(rank + 0.5)
    if rank < 0 then rank = 0 end
    if rank > 5 then rank = 5 end
    local key = ns.CharKey and ns.CharKey() or "?"
    db.diplomatRanks = db.diplomatRanks or {}
    db.diplomatRanks[key] = rank
end

-- First login per character only: seed Options field from C_Traits; never overwrite after.
function ns.EnsureDiplomatRankSeeded()
    local db = ns.db
    if not db then return end
    local key = ns.CharKey and ns.CharKey() or "?"
    db.diplomatRankSeeded = db.diplomatRankSeeded or {}
    if db.diplomatRankSeeded[key] then return end
    db.diplomatRanks = db.diplomatRanks or {}
    local rank = ns.ReadDiplomatRank()
    if rank == nil then
        -- Traits unread: migrate old flat +10% checkbox once; else retry next call/login.
        if db.legacyRep == nil then return end
        rank = db.legacyRep and 5 or 0
    end
    db.diplomatRanks[key] = rank
    db.diplomatRankSeeded[key] = true
    db.legacyRep = nil
end

-- Re-read live Diplomat rank; if Options field differs, update it. announce → chat line.
function ns.SyncDiplomatRankFromTraits(announce)
    local live = ns.ReadDiplomatRank()
    if live == nil then return false end
    -- Ensure a seeded slot exists so SetDiplomatRank owns this character.
    local db = ns.db
    if db then
        local key = ns.CharKey and ns.CharKey() or "?"
        db.diplomatRankSeeded = db.diplomatRankSeeded or {}
        db.diplomatRanks = db.diplomatRanks or {}
        if not db.diplomatRankSeeded[key] then
            db.diplomatRanks[key] = live
            db.diplomatRankSeeded[key] = true
            db.legacyRep = nil
            if ns.SyncOptions then ns.SyncOptions() end
            ns.Refresh()
            if announce then
                ns.Say("Diplomat talent setting updated. New rank: " .. live)
            end
            return true
        end
    end
    local current = ns.DiplomatRank()
    if live == current then return false end
    ns.SetDiplomatRank(live)
    if ns.SyncOptions then ns.SyncOptions() end
    ns.Refresh()
    if announce then
        ns.Say("Diplomat talent setting updated. New rank: " .. live)
    end
    return true
end

function ns.RepOf(base)
    local rank = ns.DiplomatRank()
    if rank > 0 then return HalfEven(base * (1 + rank * 0.02)) end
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
        -- Custom-price string: default DBRecent (`dbrecent`); never min buyout / DBMarket unless chosen.
        local source = ns.db.priceSource or ns.DEFAULT_PRICE_SOURCE or "dbrecent"
        ok, value = pcall(TSM_API.GetCustomPriceValue, source, "i:" .. itemID)
    elseif book == "Auctionator" then
        ok, value = pcall(Auctionator.API.v1.GetAuctionPriceByItemID, ADDON, itemID)
    elseif book == "Native" then
        return ns.NativePriceOf(itemID)
    end
    if ok and type(value) == "number" and value > 0 then return value end
end

-- Unit copper for Plan Real net after live AH ladder (Planner prefers ladders first).
-- Fixed order, stop at first hit: TSM Recent (`dbrecent`) → Auctionator scan → native saved scan.
-- Independent of Options market/recent for Estimate; Real net always prefers Recent when TSM exists.
function ns.RealNetPriceOf(itemID)
    itemID = tonumber(itemID)
    if not itemID or not ns.db then return nil end
    if ns.UsingTSM and ns.UsingTSM() then
        local ok, value = pcall(TSM_API.GetCustomPriceValue, "dbrecent", "i:" .. itemID)
        if ok and type(value) == "number" and value > 0 then return value end
    end
    if UsingAuctionator() then
        local ok, value = pcall(Auctionator.API.v1.GetAuctionPriceByItemID, ADDON, itemID)
        if ok and type(value) == "number" and value > 0 then return value end
    end
    return ns.NativePriceOf(itemID)
end

-- Back-compat alias used by Plan Real net path.
function ns.ScannedPriceOf(itemID)
    return ns.RealNetPriceOf(itemID)
end

-- Count item stacks inside container slots only. Equipped bags, bank-tab bags,
-- and worn gear are inventory slots, so they stay out of this sum.
-- Soulbound writ delivery stacks stay out: those copies cannot be handed in.
-- Bank tab grids return 0 slots while the banker is closed (in game 19 Dec 2026).
function ns.CountStock(itemID, withBank)
    if not itemID then return 0, 0, 0 end
    local bags = CountInContainers(ns.PlayerBagList(), itemID)
    if not withBank then return bags, 0, 0 end
    local bank = CountInContainers(ns.BankBagList(), itemID)
    return bags, bank, 0
end

function ns.CountOwned(itemID)
    local bags, bank = ns.CountStock(itemID, true)
    return (bags or 0) + (bank or 0)
end

function ns.ItemLabel(itemID, fallback)
    itemID = tonumber(itemID)
    local name = itemID and ItemInfo(itemID)
    if name then return name end
    if itemID then ns.RequestLoad(itemID) end
    return fallback or (itemID and ("item:" .. itemID)) or nil
end

function ns.CountItem(itemID)
    itemID = tonumber(itemID)
    if not itemID then return 0 end
    local ok, walked = pcall(CountInContainers, ns.PlayerBagList(), itemID)
    if ok and type(walked) == "number" then return walked end
    -- Do not fall back to GetItemCount: that call counts the equipped bag and worn gear.
    return 0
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

-- Last column on every sheet tab is "each" (Per favor / Cost per rep*); default ascending (lowest cost best).
local DEFAULT_SORT_KEY = "each"

function ns.SortRising(page)
    local flag = ns.db and ns.db.sortAsc and ns.db.sortAsc[page]
    if flag == nil then return true end
    return flag and true or false
end

-- Session-only: header click on this page. Until then, EnsureDefaultSort re-applies defaults.
ns.sortTouched = ns.sortTouched or {}

function ns.ChooseSort(page, key)
    local db = ns.db
    ns.sortTouched[page] = true
    if db.sort[page] == key then
        db.sortAsc[page] = not ns.SortRising(page)
    else
        db.sort[page] = key
        -- Writs Net profit: highest-first. Cost per rep / other tabs: ascending.
        if page == "writs" and key == "sum" then
            db.sortAsc[page] = false
        else
            db.sortAsc[page] = true
        end
    end
end

-- Call on tab show / Refresh while the user has not clicked a header this session.
function ns.EnsureDefaultSort(page)
    if not (ns.db and page and page ~= "plan" and page ~= "recipes") then return end
    if ns.sortTouched[page] then return end
    ns.db.sort = ns.db.sort or {}
    ns.db.sortAsc = ns.db.sortAsc or {}
    ns.db.sort[page] = DEFAULT_SORT_KEY
    ns.db.sortAsc[page] = true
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
    row.bags = ns.CountItem(crate.id)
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
        ns.writByItemID[itemID] = order
        return order
    end
    if not name then return end
    order = ns.writByTitle[name]
    if order then
        order.foundID = itemID
        if not order.staticID then
            order.staticID = itemID
        end
        ns.writByItemID[itemID] = order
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
    -- Single gate for writ reputation (+Diplomat via RepOf). Sheets, tips, Plan, Ready footer all use row.rep.
    local base = order.rep or (order.rank and ns.WRIT_REP and ns.WRIT_REP[order.rank]) or 0
    local row = { order = order, rep = ns.RepOf(base) }
    row.writID = ns.WritItemID(order)
    row.writ = ns.PriceOf(row.writID)
    row.unit = ns.PriceOf(order.item)
    row.materials = row.unit and row.unit * order.count
    -- Pouch copper comes only from ns.WritCoin (ns.WRIT_COIN). Plan and tips use row.coin.
    row.coin = ns.WritCoin(order.rank)
    row.writs = row.writID and ns.CountItem(row.writID) or 0
    row.items = ns.CountItem(order.item)
    row.nameKey = (order.label or ""):lower()
    row.trade = (order.trade or ""):lower()
    row.rankOrder = ns.WRIT_RANK[order.rank]
    if row.writ and row.materials then
        local coin = row.coin or 0
        local spent = row.writ + row.materials
        -- Net profit (column): coin − writ − materials. Cost per rep stays cost-signed.
        row.sum = coin - spent
        row.each = (spent - coin) / row.rep
    end
    -- PriceOf already drops 0. Both priced leaves these nil so the money line stays.
    -- Writ tips (ahGap) name the missing side. Required-item tips (ahGapItem) say the
    -- writ is missing unless both prices are missing.
    local writPriced = row.writ and row.writ > 0
    local itemPriced = row.unit and row.unit > 0
    if not writPriced and not itemPriced then
        row.ahGap = "neither writ or item found on AH"
        row.ahGapItem = row.ahGap
    elseif not writPriced or not itemPriced then
        if not itemPriced then
            row.ahGap = "no item found on AH"
        else
            row.ahGap = "no writ found on AH"
        end
        row.ahGapItem = "no writ found on AH"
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
    local showDone = ns.db and ns.db.showCompletedWrits
    local byWrit = ns.QuestsForWrits and ns.QuestsForWrits() or nil
    for _, order in ipairs(ns.WRITS) do
        if showDone or not ns.WritDone(order, byWrit) then
            local row = ns.ScoreWrit(order)
            if row.writ or row.unit then priced = true end
            if not ns.db.listedOnly or row.writ then rows[#rows + 1] = row end
        end
    end
    ns.OrderRows(rows, "writs", ns.db.sort.writs or "each", function(row) return row.nameKey end)
    return rows, priced
end

-- Ranked sealed writ item → "Journeyman" / "Expert" / "Artisan".
-- Legacy generic sealed writs have no rank and return nil.
function ns.SealedWritRank(itemID)
    itemID = tonumber(itemID)
    local bag = ns.SEALED_WRIT_BY_RANK
    if not itemID or not bag then return nil end
    for rank, info in pairs(bag) do
        if type(info) == "table" and info.id == itemID then return rank end
    end
end

-- Expected value for a sealed rank writ. Not a writ order: Plan and Buy never see it.
-- Incomplete writs keep the current treatment: ScoreWrit net (coin − writ − materials)
-- and that rank's writ rep through RepOf. Completed writs stay in the mean: money is
-- the writ paper's market price only, reputation is 0. Skip-ticked writs stay out.
-- A writ missing the price that treatment needs stays out of the money mean and sets
-- approximate so the tip can insert ", approx. ". Reputation is the mean of the
-- non-skipped writs of that rank (0 for completed). Returns rep, profit (nil when
-- none are priced), approximate. Unknown item → nil.
function ns.SealedWritExpected(itemID)
    local rank = ns.SealedWritRank(itemID)
    if not rank or not ns.WRITS then return nil end
    local base = ns.WRIT_REP and ns.WRIT_REP[rank]
    if not base then return nil end
    local rankRep = ns.RepOf(base)
    local moneyTotal, moneyN = 0, 0
    local repTotal, repN = 0, 0
    local approximate = false
    local byWrit = ns.QuestsForWrits and ns.QuestsForWrits() or nil
    for _, order in ipairs(ns.WRITS) do
        if order.rank == rank then
            -- One bad score must not drop the whole line. Artisan hits items the
            -- other ranks do not (for example Distilled Firewater).
            local ok, row = pcall(ns.ScoreWrit, order)
            if not ok or type(row) ~= "table" then
                approximate = true
            elseif not row.skipped then
                local done = ns.WritDone and ns.WritDone(order, byWrit)
                if done then
                    -- Completed: the opened writ cannot be turned in. Count the
                    -- paper at its AH price; no coin, materials, or reputation.
                    if row.writ and row.writ > 0 then
                        moneyTotal = moneyTotal + row.writ
                        moneyN = moneyN + 1
                    else
                        approximate = true
                    end
                    repN = repN + 1
                else
                    if row.sum ~= nil then
                        moneyTotal = moneyTotal + row.sum
                        moneyN = moneyN + 1
                    else
                        approximate = true
                    end
                    repTotal = repTotal + (row.rep or rankRep)
                    repN = repN + 1
                end
            end
        end
    end
    local rep = rankRep
    if repN > 0 then
        rep = HalfEven(repTotal / repN)
    end
    if moneyN == 0 then return rep, nil, approximate end
    return rep, moneyTotal / moneyN, approximate
end

-- Average Writs-tab Cost per rep for incomplete writs of a sealed-writ rank.
-- Returns average copper-per-rep cost, or nil when no priced row exists for that rank.
function ns.SealedWritAvgEach(rank)
    if not rank or not ns.WRITS then return nil end
    local sum, n = 0, 0
    for _, order in ipairs(ns.WRITS) do
        if order.rank == rank and not ns.WritDone(order) then
            local row = ns.ScoreWrit(order)
            if row.each then
                sum = sum + row.each
                n = n + 1
            end
        end
    end
    if n == 0 then return nil end
    return sum / n, n
end

-- Best Special Deliveries sealed-writ choice from live Writs-tab Cost per rep averages.
-- Cost per rep is copper cost per reputation; the best free reward is the rank with the
-- *lowest* average among incomplete priced writs of that rank.
-- Returns label, rank, avgEach — or nil when no choice has prices.
function ns.BestSealedWritChoice()
    local bag = ns.SEALED_WRIT_BY_RANK
    local ranks = (ns.SPECIAL_DELIVERIES and ns.SPECIAL_DELIVERIES.sealedRanks)
        or { "Journeyman", "Expert", "Artisan" }
    local bestLabel, bestRank, bestAvg
    for _, rank in ipairs(ranks) do
        local info = bag and bag[rank]
        local avg = ns.SealedWritAvgEach(rank)
        if info and avg and (not bestAvg or avg < bestAvg) then
            bestAvg, bestRank, bestLabel = avg, rank, info.label
        end
    end
    if not bestLabel then return nil end
    return bestLabel, bestRank, bestAvg
end

local PRICE_STALE_SECONDS = 2 * 86400

-- Auctionator public age is whole days via GetAuctionAgeByItemID (nil if never seen or >21 days).
local function AuctionatorMaxWritAgeDays()
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
        and Auctionator.API.v1.GetAuctionAgeByItemID
    if type(api) ~= "function" or not ns.WRITS then return nil end
    local maxAge
    for _, order in ipairs(ns.WRITS) do
        if not ns.WritDone(order) then
            local row = ns.ScoreWrit(order)
            if row.each then
                for _, itemID in ipairs({ order.item, row.writID }) do
                    if itemID then
                        local ok, age = pcall(api, ADDON, itemID)
                        if ok and type(age) == "number" then
                            if not maxAge or age > maxAge then maxAge = age end
                        end
                    end
                end
            end
        end
    end
    return maxAge
end

-- Freshness of the active price book for sealed-writ tips.
-- Returns: fresh (bool), detail (string for debug/report).
-- Native: CrateClerkDB.nativeScanAt (unix). Missing stamp → not fresh.
-- Auctionator: max GetAuctionAgeByItemID days among priced incomplete writ materials/writs; ≥2 → stale; no ages → not fresh.
-- TSM: TSM_API exposes no scan timestamp → age check skipped (fresh=true when prices exist).
function ns.PriceBookIsFresh()
    local book = ns.PriceBook()
    if book == "Native" then
        local at = ns.db and ns.db.nativeScanAt
        if type(at) ~= "number" or at <= 0 then
            return false, "native:no-nativeScanAt"
        end
        local now = time and time() or 0
        if now <= 0 then return false, "native:no-clock" end
        if (now - at) >= PRICE_STALE_SECONDS then
            return false, "native:nativeScanAt-stale"
        end
        return true, "native:nativeScanAt"
    elseif book == "Auctionator" then
        local ageDays = AuctionatorMaxWritAgeDays()
        if ageDays == nil then
            return false, "auctionator:no-GetAuctionAgeByItemID"
        end
        if ageDays >= 2 then
            return false, "auctionator:GetAuctionAgeByItemID-stale"
        end
        return true, "auctionator:GetAuctionAgeByItemID"
    end
    -- TSM (or unknown): no public timestamp on TSM_API.
    return true, "tsm:no-public-stamp"
end

-- Label for tip when prices+freshness OK; otherwise nil (use fallback copy).
function ns.SealedWritTipLabel()
    local label = ns.BestSealedWritChoice()
    if not label then return nil, "no-prices" end
    local fresh = ns.PriceBookIsFresh()
    if not fresh then return nil, "stale-or-no-stamp" end
    return label, "ok"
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
        row.bags = ns.CountItem(crate.id)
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
            if itemID and not SkipBoundDelivery(bag, slot, itemID) then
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

-- Same comparator as OrderRows for key "each" with ascending (best / lowest Each).
-- Nil Each sorts after priced; equal Each → nameKey. Used by Stamp, not Crates fill math.
local function ReceiptEachBefore(a, b)
    local left, right = a.each, b.each
    if left == nil and right == nil then return a.nameKey < b.nameKey end
    if left == nil then return false end
    if right == nil then return true end
    if left == right then return a.nameKey < b.nameKey end
    return left < right
end

-- Stamp receipt target: held empty crate with the best Receipts-tab Each (ScoreReceipt).
-- Bags / reagent only (PlayerBagList); Receipts skips excluded. Same Each formula and
-- ascending OrderRows tie-breaks (nameKey). First bag/slot kept when the row ties itself.
function ns.CheapestHeldCrate()
    local favorEach, favorFrom = ns.CheapestFavor()
    local bestRow, bestCrate, bag, slot
    for _, container in ipairs(ns.PlayerBagList()) do
        for slotIndex = 1, SlotCount(container) do
            local itemID = SlotItem(container, slotIndex)
            local crate = itemID and ns.crateByID[itemID]
            if crate and not ns.IsSkipped("receipts", crate.id) then
                local row = ns.ScoreReceipt(crate, favorEach, favorFrom)
                if not bestRow or ReceiptEachBefore(row, bestRow) then
                    bestRow, bestCrate, bag, slot = row, crate, container, slotIndex
                end
            end
        end
    end
    if bestCrate then return bestCrate, bag, slot, bestRow and bestRow.each end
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
