-- Native AH prices when TSM and Auctionator are off.
-- Prefers Auctionator-style full dump: ReplicateItems, else empty browse query,
-- else one-by-one search as a slow fallback.
-- Only CrateClerk catalog items are priced; progress is among those items.
local ADDON, ns = ...

local format, min, max, floor = string.format, math.min, math.max, math.floor
local scanning, scanToken, scanMode = false, 0, nil
local catalogSet, catalogList = {}, {}
local foundMins, scanFound = {}, {}
local currentID, scanIndex, waitingThrottle = nil, 0, false
local RESULT_FALLBACK, STEP_GAP = 2.5, 0.05
-- Saved native prices stay usable for one day, then NativePriceOf ignores them.
-- Long enough to plan from a morning scan through the evening. Short enough that
-- last week's cheap price cannot keep understating a cost.
local NATIVE_PRICE_AGE = 24 * 60 * 60
local BATCH = 250
local AdvanceItemScan

function ns.AuctionHouseOpen()
    return AuctionHouseFrame and AuctionHouseFrame:IsShown() and C_AuctionHouse ~= nil
end

function ns.PriceCatalog()
    local seen, list = {}, {}
    local function add(id)
        id = tonumber(id)
        if id and id > 0 and not seen[id] then
            seen[id] = true
            list[#list + 1] = id
        end
    end
    add(ns.SEALED_WRIT)
    add(ns.RECEIPT_ITEM)
    for _, crate in ipairs(ns.CRATES or {}) do
        add(crate.id)
        for _, bundle in ipairs(crate.bundles or {}) do
            add(bundle.id)
        end
    end
    for _, order in ipairs(ns.WRITS or {}) do
        add(order.item)
        add(ns.WritItemID and ns.WritItemID(order))
    end
    return list
end

local function Now()
    return time and time() or 0
end

-- copper, at, legacy. legacy means the saved value was a bare number and should
-- be rewritten as { copper, at } by the caller. Expired or empty → nil.
local function ReadNativePrice(entry, now)
    local copper, at, legacy
    if type(entry) == "table" then
        copper, at = tonumber(entry.copper), tonumber(entry.at)
    elseif type(entry) == "number" and entry > 0 then
        copper, legacy = entry, true
        at = ns.db and tonumber(ns.db.nativeScanAt) or 0
        if not at or at <= 0 then at = Now() end
    end
    if not copper or copper <= 0 or not at or at <= 0 then return nil end
    now = now or Now()
    if now > 0 and now - at > NATIVE_PRICE_AGE then return nil end
    return copper, at, legacy
end

local function RememberNativePrice(key, entry)
    local copper, at, legacy = ReadNativePrice(entry)
    if not copper or not legacy then return copper end
    ns.db.nativePrices[key] = { copper = copper, at = at }
    return copper
end

function ns.HasNativePrices()
    local bag = ns.db and ns.db.nativePrices
    if not bag then return false end
    for key, value in pairs(bag) do
        if RememberNativePrice(key, value) then return true end
    end
    return false
end

function ns.NativePriceOf(itemID)
    if not itemID or not ns.db or not ns.db.nativePrices then return nil end
    return RememberNativePrice(tostring(itemID), ns.db.nativePrices[tostring(itemID)])
end

function ns.IsNativeScanning()
    return scanning
end

-- Idle footer text for native mode: local stamp of the last finished full scan.
function ns.NativeScanIdleStatus()
    local at = ns.db and ns.db.nativeScanAt
    if type(at) == "number" and at > 0 and date then
        return "Last AH scan: " .. date("%d %b %Y, %H:%M", at)
    end
    if ns.HasNativePrices() then
        return "Last AH scan: unknown time"
    end
    return "No AH scan yet"
end

local function StoreMin(itemID, unit)
    if not (ns.db and itemID and unit and unit > 0 and catalogSet[itemID]) then return end
    ns.db.nativePrices = ns.db.nativePrices or {}
    local key = tostring(itemID)
    local now = Now()
    -- Keep a still-fresh cheaper price. An expired record is ignored, so a
    -- later scan can store today's price even when it is higher. An item this
    -- scan did not see is left alone until its stamp is older than a day.
    local old = RememberNativePrice(key, ns.db.nativePrices[key])
    if not old or unit < old then
        ns.db.nativePrices[key] = { copper = unit, at = now }
    end
    scanFound[itemID] = true
end

local function Status(text)
    if ns.frame and ns.frame.status then ns.frame.status:SetText(text) end
end

local function FoundCount()
    local n = 0
    for _ in pairs(scanFound) do n = n + 1 end
    return n
end

local function CatalogProgress(done, total, prefix)
    total = max(1, total or #catalogList)
    done = max(0, min(done or 0, total))
    Status(format("%s %d/%d (%d%%)...", prefix or "AH scan", done, total, floor(100 * done / total)))
end

local function FinishScan()
    scanning, scanMode, currentID, waitingThrottle = false, nil, nil, false
    wipe(foundMins)
    if ns.db then
        ns.db.nativeScanAt = time and time() or 0
    end
    if ns.UpdateNativeScanUI then ns.UpdateNativeScanUI() end
    if ns.Refresh then ns.Refresh() end
    local priced = FoundCount()
    local total = max(1, #catalogList)
    ns.Say(format("AH scan finished. Priced %d/%d CrateClerk items.", priced, total))
end

local function BuildCatalog()
    catalogList = ns.PriceCatalog()
    wipe(catalogSet)
    wipe(foundMins)
    wipe(scanFound)
    for _, id in ipairs(catalogList) do catalogSet[id] = true end
end

-- --- ReplicateItems (Auctionator full scan) ---------------------------------

local function ApplyCatalogMins(token)
    local total = #catalogList
    local i = 0
    local function step()
        if not scanning or scanToken ~= token or scanMode ~= "replicate" then return end
        i = i + 1
        if i > total then
            FinishScan()
            return
        end
        local id = catalogList[i]
        local unit = foundMins[id]
        if unit then StoreMin(id, unit) end
        CatalogProgress(i, total, "AH scan")
        C_Timer.After(0, step)
    end
    step()
end

-- Walk the dump only to pull CrateClerk catalog rows; progress is among catalog items.
local function ProcessReplicateBatch(startIndex, limit, token)
    if not scanning or scanToken ~= token or scanMode ~= "replicate" then return end
    local total = max(1, #catalogList)
    if startIndex >= limit then
        CatalogProgress(total, total, "Finding items")
        ApplyCatalogMins(token)
        return
    end
    local stop = min(startIndex + BATCH, limit)
    for i = startIndex, stop - 1 do
        local name, texture, count, quality, usable, level, levelColHeader, minBid,
            minIncrement, buyoutPrice, bidAmount, highBidder, bidderFullName,
            owner, ownerFullName, saleStatus, itemID, hasAllInfo = C_AuctionHouse.GetReplicateItemInfo(i)
        if itemID and catalogSet[itemID] and buyoutPrice and buyoutPrice > 0 then
            local qty = count and count > 0 and count or 1
            local unit = buyoutPrice / qty
            local old = foundMins[itemID]
            if not old or unit < old then foundMins[itemID] = unit end
        end
    end
    -- Map dump walk onto catalog size so the footer tracks related-item progress, not AH size.
    local checked = limit > 0 and floor(total * stop / limit) or total
    CatalogProgress(checked, total, "Finding items")
    C_Timer.After(0, function()
        ProcessReplicateBatch(stop, limit, token)
    end)
end

local function StartItemScan()
    scanMode = "items"
    scanIndex = 0
    ns.Say("Falling back to per-item search (slower).")
    AdvanceItemScan()
end

local function StartBrowse()
    scanMode = "browse"
    Status("Browsing AH summary...")
    ns.Say("Scanning via AH browse summary (Auctionator-style)...")
    C_AuctionHouse.SendBrowseQuery({
        searchString = "",
        sorts = {},
        filters = {},
        itemClassFilters = {},
    })
end

local function StartReplicate()
    local last = ns.db and ns.db.nativeReplicateAt or 0
    local now = time and time() or 0
    if last > 0 and now - last < 15 * 60 then
        local wait = 15 * 60 - (now - last)
        ns.Say(format("AH replicate is on cooldown (~%d min). Trying browse summary instead.", math.ceil(wait / 60)))
        if C_AuctionHouse.SendBrowseQuery and C_AuctionHouse.GetBrowseResults then
            StartBrowse()
        else
            StartItemScan()
        end
        return
    end
    scanMode = "replicate"
    -- Cooldown starts when the dump arrives, not when this request is sent.
    -- A timeout or a failed call must not lock replicate for 15 minutes.
    Status("Requesting full AH dump...")
    ns.Say("Scanning via AH replicate (same path as Auctionator full scan)...")
    C_AuctionHouse.ReplicateItems()
    local token = scanToken
    C_Timer.After(30, function()
        if scanning and scanToken == token and scanMode == "replicate" then
            ns.Say("AH replicate timed out. Trying browse summary...")
            if C_AuctionHouse.SendBrowseQuery and C_AuctionHouse.GetBrowseResults then
                StartBrowse()
            else
                StartItemScan()
            end
        end
    end)
end

-- --- Browse summary (Auctionator incremental / summary scan) ----------------

local function IngestBrowse(results)
    if not results then return end
    for _, result in ipairs(results) do
        local key = result.itemKey
        local itemID = key and key.itemID
        local price = result.minPrice
        if itemID and catalogSet[itemID] and price and price > 0 then
            StoreMin(itemID, price)
        end
    end
    CatalogProgress(FoundCount(), #catalogList, "AH browse")
end

local function BrowseNext(token)
    if not scanning or scanToken ~= token or scanMode ~= "browse" then return end
    if C_AuctionHouse.HasFullBrowseResults and C_AuctionHouse.HasFullBrowseResults() then
        CatalogProgress(#catalogList, #catalogList, "AH browse")
        FinishScan()
        return
    end
    if C_AuctionHouse.RequestMoreBrowseResults then
        CatalogProgress(FoundCount(), #catalogList, "AH browse")
        C_AuctionHouse.RequestMoreBrowseResults()
    else
        FinishScan()
    end
end

-- --- Per-item search fallback ----------------------------------------------

local function SortPrice()
    if Enum and Enum.AuctionHouseSortOrder then
        return { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
    end
    return {}
end

local function CheapestCommodity(itemID)
    local best
    for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 0 do
        local info = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
        local unit = info and (info.unitPrice or info.price)
        if unit and unit > 0 and (not best or unit < best) then best = unit end
    end
    return best
end

local function CheapestItem(itemID)
    local key = C_AuctionHouse.MakeItemKey(itemID)
    local best
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(key) or 0 do
        local info = C_AuctionHouse.GetItemSearchResultInfo(key, i)
        local buyout = info and info.buyoutAmount
        local qty = (info and info.quantity) or 1
        if buyout and buyout > 0 and qty > 0 then
            local unit = buyout / qty
            if not best or unit < best then best = unit end
        end
    end
    return best
end

local function CompleteItem(itemID)
    if not scanning or scanMode ~= "items" or itemID ~= currentID then return end
    local unit = CheapestCommodity(itemID) or CheapestItem(itemID)
    if unit then StoreMin(itemID, unit) end
    currentID = nil
    scanToken = scanToken + 1
    C_Timer.After(STEP_GAP, AdvanceItemScan)
end

local function SendItem()
    if not (scanning and currentID and scanMode == "items") then return end
    waitingThrottle = false
    if C_AuctionHouse.IsThrottledMessageSystemReady and not C_AuctionHouse.IsThrottledMessageSystemReady() then
        waitingThrottle = true
        return
    end
    local itemID, token = currentID, scanToken
    C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(itemID), SortPrice(), true)
    C_Timer.After(RESULT_FALLBACK, function()
        if scanning and scanToken == token and currentID == itemID then
            CompleteItem(itemID)
        end
    end)
end

AdvanceItemScan = function()
    if not scanning or scanMode ~= "items" then return end
    scanIndex = scanIndex + 1
    if scanIndex > #catalogList then
        FinishScan()
        return
    end
    currentID = catalogList[scanIndex]
    local total = #catalogList
    CatalogProgress(scanIndex, total, "AH scan")
    if ns.frame and ns.frame.status then
        ns.frame.status:SetText(format("AH scan %d/%d (%d%%): %s...",
            scanIndex, total, floor(100 * scanIndex / max(1, total)),
            ns.ItemLabel(currentID, "item " .. currentID)))
    end
    scanToken = scanToken + 1
    SendItem()
end

-- --- Public API ------------------------------------------------------------

function ns.StartNativeScan()
    if scanning then
        ns.Say("AH scan is already running.")
        return
    end
    if not ns.AuctionHouseOpen() then
        ns.Say("|cffff4040Open the auction house to scan prices.|r")
        return
    end
    if ns.PriceBook() ~= "Native" then
        ns.Say("Native AH scan is only used when TSM and Auctionator are not the price source.")
        return
    end
    BuildCatalog()
    if #catalogList == 0 then
        ns.Say("|cffff4040No catalog items to scan.|r")
        return
    end
    ns.db.nativePrices = ns.db.nativePrices or {}
    scanning, scanToken, currentID, waitingThrottle = true, scanToken + 1, nil, false
    if ns.UpdateNativeScanUI then ns.UpdateNativeScanUI() end
    if C_AuctionHouse.ReplicateItems and C_AuctionHouse.GetNumReplicateItems and C_AuctionHouse.GetReplicateItemInfo then
        StartReplicate()
    elseif C_AuctionHouse.SendBrowseQuery and C_AuctionHouse.GetBrowseResults then
        StartBrowse()
    else
        StartItemScan()
    end
end

function ns.CancelNativeScan(announce)
    if not scanning then return end
    scanning, scanMode, currentID, waitingThrottle = false, nil, nil, false
    scanToken = scanToken + 1
    if announce then ns.Say("Price scan aborted") end
    if ns.UpdateNativeScanUI then ns.UpdateNativeScanUI() end
end

local watch = CreateFrame("Frame")
watch:SetScript("OnEvent", function(_, event, arg1)
    if event == "AUCTION_HOUSE_CLOSED" then
        ns.CancelNativeScan(true)
        if ns.UpdateNativeScanUI then ns.UpdateNativeScanUI() end
        return
    end
    if event == "AUCTION_HOUSE_SHOW" then
        if ns.UpdateNativeScanUI then ns.UpdateNativeScanUI() end
        return
    end
    if not scanning then return end

    if event == "REPLICATE_ITEM_LIST_UPDATE" and scanMode == "replicate" then
        if ns.db then ns.db.nativeReplicateAt = time and time() or 0 end
        local n = C_AuctionHouse.GetNumReplicateItems() or 0
        wipe(foundMins)
        wipe(scanFound)
        CatalogProgress(0, #catalogList, "Finding items")
        local token = scanToken
        ProcessReplicateBatch(0, n, token)
        return
    end

    if scanMode == "browse" then
        if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
            IngestBrowse(C_AuctionHouse.GetBrowseResults())
            BrowseNext(scanToken)
            return
        end
        if event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
            IngestBrowse(arg1)
            BrowseNext(scanToken)
            return
        end
    end

    if scanMode == "items" then
        if event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" and waitingThrottle then
            SendItem()
            return
        end
        if event == "COMMODITY_SEARCH_RESULTS_UPDATED" and arg1 == currentID then
            CompleteItem(currentID)
            return
        end
        if event == "ITEM_SEARCH_RESULTS_UPDATED" then
            local id = type(arg1) == "table" and arg1.itemID or nil
            if currentID and (not id or id == currentID) then CompleteItem(currentID) end
        end
    end
end)

for _, event in ipairs({
    "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_SHOW",
    "REPLICATE_ITEM_LIST_UPDATE",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
    "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
    "AUCTION_HOUSE_THROTTLED_SYSTEM_READY",
}) do
    pcall(watch.RegisterEvent, watch, event)
end
