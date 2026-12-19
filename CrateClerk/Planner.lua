-- Auction house shopping list. Prices come from ns.PriceOf (TSM, else Auctionator).
local ADDON, ns = ...

local floor, ceil, max, min, abs, format = math.floor, math.ceil, math.max, math.min, math.abs, string.format
local DIM = "|cffb4b4bc-|r"
local stock, ladders = {}, {}
local sheet, plan
local buy = { phase = "idle", token = 0 }
local survey = { on = false, token = 0 }
local SEARCH_WAIT, PRICE_WAIT, BUY_WAIT, SURVEY_WAIT = 8, 4, 10, 2.5
local MAX_PASSES = 5
local RefreshBuy, RefreshBankButton, Status
local bankOpen = false
local withdraw = { on = false, token = 0, moved = {}, waiting = false, fails = 0 }
local StepWithdraw, FinishWithdraw

-- Forever may expose C_Timer or not; never call a missing timer API.
local function SafeAfter(seconds, fn)
    if C_Timer and C_Timer.After then
        C_Timer.After(seconds, fn)
        return
    end
    if fn then fn() end
end

local function SetStatus(text)
    if Status then
        Status(text)
    elseif sheet and sheet.status then
        sheet.status:SetText(text or "")
    end
end

function ns.BankMoveActive()
    return withdraw.on
end

local function BankIsOpen()
    if bankOpen then return true end
    local frame = _G.BankFrame
    return frame and frame.IsShown and frame:IsShown()
end

local function PlanBankNeed()
    if not plan or not plan.lines then return 0 end
    local n = 0
    for _, line in ipairs(plan.lines) do
        if (line.fromBank or 0) > 0 then n = n + 1 end
    end
    return n
end

-- Live bag shortfall capped by bank stock (itemID only). Ignore-bags does not inflate pulls.
local function LinePullNeed(line)
    if not line or not line.id or ns.db.planIgnoreBank then return 0 end
    local bags, bank = ns.CountStock(line.id, true)
    local short = max(0, (line.need or 0) - (bags or 0))
    return min(short, bank or 0)
end

local function BagSlotCount(bag)
    if GetContainerNumSlots then return GetContainerNumSlots(bag) or 0 end
    if C_Container and C_Container.GetContainerNumSlots then
        return C_Container.GetContainerNumSlots(bag) or 0
    end
    return 0
end

-- Option A: classic container APIs first, then C_Container. Every call is existence-checked / pcall'd.
local function SlotDetail(bag, slot)
    if GetContainerItemInfo then
        local ok, texture, count, locked, _, _, _, _, _, _, itemID = pcall(GetContainerItemInfo, bag, slot)
        if ok then
            if not itemID and GetContainerItemID then
                local idOk, id = pcall(GetContainerItemID, bag, slot)
                if idOk then itemID = id end
            end
            if itemID then return itemID, count or 1, locked and true or false end
            -- Empty slot (or classic API without itemID); try modern API before giving up.
        end
    end
    if C_Container and C_Container.GetContainerItemInfo then
        local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        if ok and info then
            local itemID = info.itemID
            if not itemID and C_Container.GetContainerItemID then
                local idOk, id = pcall(C_Container.GetContainerItemID, bag, slot)
                if idOk then itemID = id end
            end
            if not itemID and GetContainerItemID then
                local idOk, id = pcall(GetContainerItemID, bag, slot)
                if idOk then itemID = id end
            end
            if itemID then return itemID, info.stackCount or 1, info.isLocked and true or false end
        end
    end
    if GetContainerItemID then
        local ok, itemID = pcall(GetContainerItemID, bag, slot)
        if ok and itemID then return itemID, 1, false end
    end
    if C_Container and C_Container.GetContainerItemID then
        local ok, itemID = pcall(C_Container.GetContainerItemID, bag, slot)
        if ok and itemID then return itemID, 1, false end
    end
end

local function PickupSlot(bag, slot)
    if PickupContainerItem then
        local ok = pcall(PickupContainerItem, bag, slot)
        if ok then return true end
    end
    if C_Container and C_Container.PickupContainerItem then
        local ok = pcall(C_Container.PickupContainerItem, bag, slot)
        if ok then return true end
    end
    return false
end

local function SplitSlot(bag, slot, count)
    if SplitContainerItem then
        local ok = pcall(SplitContainerItem, bag, slot, count)
        if ok then return true end
    end
    if C_Container and C_Container.SplitContainerItem then
        local ok = pcall(C_Container.SplitContainerItem, bag, slot, count)
        if ok then return true end
    end
    return false
end

local function ClearHeld()
    if ClearCursor then pcall(ClearCursor) end
end

local function HoldingItem()
    if CursorHasItem then
        local ok, held = pcall(CursorHasItem)
        if ok then return held and true or false end
    end
    if GetCursorInfo then
        local ok, kind = pcall(GetCursorInfo)
        if ok then return kind == "item" end
    end
    return false
end

-- Bank-slot fit only. A missing cap uses 20 so a withdraw can still look for room.
-- Favor "stacks to buy" does not call this.
local function MaxStack(itemID)
    if GetItemInfo then
        local _, _, _, _, _, _, _, stack = GetItemInfo(itemID)
        if stack and stack > 0 then return stack end
    end
    if C_Item and C_Item.GetItemInfo then
        local _, _, _, _, _, _, _, stack = C_Item.GetItemInfo(itemID)
        if stack and stack > 0 then return stack end
    end
    return 20
end

-- Item cap for the Favor stacks line. A missing read stays missing.
local stackLoadAsked = {}

local function ReadItemStack(getter, itemID)
    if type(getter) ~= "function" then return nil end
    local ok, stack = pcall(function()
        return select(8, getter(itemID))
    end)
    if ok and type(stack) == "number" and stack >= 1 then return stack end
    return nil
end

local function ItemMaxStack(itemID)
    if not itemID then return nil end
    local stack
    if C_Item and C_Item.GetItemMaxStackSizeByID then
        local ok, value = pcall(C_Item.GetItemMaxStackSizeByID, itemID)
        if ok then stack = value end
    end
    if type(stack) ~= "number" or stack < 1 then
        stack = ReadItemStack(GetItemInfo, itemID)
    end
    if type(stack) ~= "number" or stack < 1 then
        stack = ReadItemStack(C_Item and C_Item.GetItemInfo, itemID)
    end
    if type(stack) ~= "number" or stack < 1 then
        if not stackLoadAsked[itemID] and C_Item and C_Item.RequestLoadItemDataByID then
            stackLoadAsked[itemID] = true
            pcall(C_Item.RequestLoadItemDataByID, itemID)
        end
        return nil
    end
    return floor(stack)
end

local function StacksForCount(count, maxStack)
    count = floor(tonumber(count) or 0)
    if count <= 0 then return 0 end
    if type(maxStack) ~= "number" or maxStack < 1 then return nil end
    return ceil(count / floor(maxStack))
end

-- Nil when any item still to buy has no stack cap. Does not use the bank fallback of 20.
local function StacksToBuy(list)
    if not (list and list.lines) then return 0 end
    local total, missing = 0, false
    for _, line in ipairs(list.lines) do
        if not line.skipped and not line.priceGap then
            local qty = line.buy or 0
            if qty > 0 then
                local stacks = StacksForCount(qty, ItemMaxStack(line.id))
                if stacks == nil then
                    missing = true
                else
                    total = total + stacks
                end
            end
        end
    end
    if missing then return nil end
    return total
end

local function BankBagList()
    if ns.BankBagList then return ns.BankBagList() end
    local list = {}
    for bag = 6, 14 do list[#list + 1] = bag end
    return list
end

local function PlayerBagList()
    if ns.PlayerBagList then return ns.PlayerBagList() end
    local list = {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do list[#list + 1] = bag end
    return list
end

local function FindBankStack(itemID)
    for _, bag in ipairs(BankBagList()) do
        for slot = 1, BagSlotCount(bag) do
            local id, count, locked = SlotDetail(bag, slot)
            if id == itemID and count and count > 0 and not locked then
                local skipBound = ns.writDeliveryByID and ns.writDeliveryByID[itemID]
                    and ns.ContainerSlotBound and ns.ContainerSlotBound(bag, slot)
                if not skipBound then
                    return bag, slot, count
                end
            end
        end
    end
end

local function FindBagDest(itemID, take)
    local maxStack = MaxStack(itemID)
    -- Prefer an incomplete stack of the same item.
    for _, bag in ipairs(PlayerBagList()) do
        for slot = 1, BagSlotCount(bag) do
            local id, count, locked = SlotDetail(bag, slot)
            if id == itemID and not locked and count and (count + take) <= maxStack then
                local skipBound = ns.writDeliveryByID and ns.writDeliveryByID[itemID]
                    and ns.ContainerSlotBound and ns.ContainerSlotBound(bag, slot)
                if not skipBound then
                    return bag, slot
                end
            end
        end
    end
    for _, bag in ipairs(PlayerBagList()) do
        for slot = 1, BagSlotCount(bag) do
            if not SlotDetail(bag, slot) then
                return bag, slot
            end
        end
    end
end

local function ShowInvFull()
    local msg = _G.ERR_INV_FULL or "Inventory is full."
    if UIErrorsFrame and UIErrorsFrame.AddMessage then
        UIErrorsFrame:AddMessage(msg, 1.0, 0.1, 0.1, 1.0)
    end
end

local planBagQueued

local function RefreshPlanCounts()
    if plan then ns.FinishPlan(plan) end
    if sheet and sheet.Refresh then sheet:Refresh() end
    if RefreshBankButton then RefreshBankButton() end
end

local stacksBuyQueued
local RefreshStacksBuyStatus

local function ScheduleStacksBuyRefresh()
    if stacksBuyQueued then return end
    if not (plan and sheet and sheet.IsShown and sheet:IsShown()) then return end
    stacksBuyQueued = true
    SafeAfter(0.2, function()
        stacksBuyQueued = false
        if RefreshStacksBuyStatus then RefreshStacksBuyStatus() end
    end)
end

-- Coalesce BAG_UPDATE + BAG_UPDATE_DELAYED into one plan count pass.
local function SchedulePlanBagRefresh()
    if planBagQueued then return end
    if withdraw.on or not (plan and sheet and sheet:IsShown()) then return end
    planBagQueued = true
    SafeAfter(0.3, function()
        planBagQueued = false
        if withdraw.on or not (plan and sheet and sheet:IsShown()) then return end
        RefreshPlanCounts()
    end)
end

local function WithdrawSummary(reason)
    local parts, movedN, movedKinds = {}, 0, 0
    for itemID, qty in pairs(withdraw.moved) do
        if qty and qty > 0 then
            movedKinds = movedKinds + 1
            movedN = movedN + qty
            parts[#parts + 1] = format("%s x%d", ns.ItemLabel(itemID, "item:" .. itemID), qty)
        end
    end
    -- "Still short" is bag shortfall only (not bank remaining), so a successful pull is not flagged.
    local short = {}
    if plan then
        for _, line in ipairs(plan.lines) do
            if line and line.id then
                local bags = select(1, ns.CountStock(line.id, false)) or 0
                local left = max(0, (line.need or 0) - bags)
                if left > 0 then
                    short[#short + 1] = format("%s x%d", ns.ItemLabel(line.id, line.name), left)
                end
            end
        end
    end
    local movedText = movedN > 0 and table.concat(parts, ", ") or "nothing"
    local head
    if reason == "full" then
        head = "Stopped: inventory full."
    elseif reason == "bank" then
        head = "Stopped: bank closed."
    elseif reason == "combat" then
        head = "Stopped: combat."
    elseif reason == "api" then
        head = "Stopped: bag API unavailable."
    elseif #short == 0 then
        head = format("Withdrew from bank (%d item%s).", movedKinds, movedKinds == 1 and "" or "s")
    else
        head = format("Bank withdraw finished (%d moved).", movedN)
    end
    if movedN > 0 and reason ~= "done" and reason ~= nil and #short > 0 then
        return format("%s Moved: %s. Still short: %s.", head, movedText, table.concat(short, ", "))
    elseif movedN > 0 and #short > 0 then
        return format("%s Moved: %s. Still short: %s.", head, movedText, table.concat(short, ", "))
    elseif movedN > 0 then
        return format("%s Moved: %s.", head, movedText)
    elseif #short > 0 then
        return format("%s Still short: %s.", head, table.concat(short, ", "))
    end
    return head
end

FinishWithdraw = function(reason)
    if not withdraw.on then return end
    withdraw.on = false
    withdraw.waiting = false
    local doneToken = withdraw.token + 1
    withdraw.token = doneToken
    ClearHeld()
    -- Bag/bank counts often lag one frame after a move; refresh UI now, publish summary shortly.
    pcall(RefreshPlanCounts)
    if ns.Refresh then pcall(ns.Refresh) end
    if RefreshBankButton then pcall(RefreshBankButton) end
    SetStatus("Updating bag counts...")
    SafeAfter(0.2, function()
        if withdraw.token ~= doneToken then return end
        pcall(RefreshPlanCounts)
        if ns.Refresh then pcall(ns.Refresh) end
        local summary = WithdrawSummary(reason or "done")
        SetStatus(summary)
        if ns.Say then ns.Say(summary) end
        if RefreshBankButton then pcall(RefreshBankButton) end
    end)
end

-- wantHeld=true: wait until the cursor has an item (after bank pickup/split).
-- wantHeld=false: wait until the cursor is clear (after placing into bags).
local function AfterSettle(token, wantHeld, fn, failFn)
    local tries, maxTries = 0, 12
    local function tick()
        if withdraw.token ~= token or not withdraw.on then return end
        tries = tries + 1
        local held = HoldingItem()
        if held == wantHeld then
            fn()
            return
        end
        if tries >= maxTries then
            if failFn then failFn() else fn() end
            return
        end
        SafeAfter(0.03, tick)
    end
    SafeAfter(0.03, tick)
end

local function RunStepWithdraw()
    if not withdraw.on then return end
    local token = withdraw.token
    if InCombatLockdown and InCombatLockdown() then
        FinishWithdraw("combat")
        return
    end
    if not BankIsOpen() then
        FinishWithdraw("bank")
        return
    end
    if not plan then
        FinishWithdraw("done")
        return
    end

    local line, need
    for _, entry in ipairs(plan.lines) do
        local pull = LinePullNeed(entry)
        if pull > 0 then
            line, need = entry, pull
            break
        end
    end
    if not line then
        FinishWithdraw("done")
        return
    end

    local bag, slot, stack = FindBankStack(line.id)
    if not bag then
        -- Bank count / slot scan may lag after a move — brief retry then finish.
        SafeAfter(0.15, function()
            if withdraw.token ~= token or not withdraw.on then return end
            pcall(RefreshPlanCounts)
            if LinePullNeed(line) <= 0 or not FindBankStack(line.id) then
                FinishWithdraw("done")
            else
                StepWithdraw()
            end
        end)
        return
    end

    local take = min(need, stack)
    local destBag, destSlot = FindBagDest(line.id, take)
    if not destBag then
        ShowInvFull()
        FinishWithdraw("full")
        return
    end

    withdraw.waiting = true
    SetStatus(format("Withdrawing %s x%d...", ns.ItemLabel(line.id, line.name), take))
    ClearHeld()
    local ok
    if take < stack then
        ok = SplitSlot(bag, slot, take)
    else
        ok = PickupSlot(bag, slot)
    end
    if not ok then
        withdraw.waiting = false
        FinishWithdraw("api")
        return
    end

    AfterSettle(token, true, function()
        if withdraw.token ~= token or not withdraw.on then return end
        if not HoldingItem() then
            withdraw.waiting = false
            withdraw.fails = (withdraw.fails or 0) + 1
            if withdraw.fails >= 5 then
                FinishWithdraw("api")
                return
            end
            SafeAfter(0.05, function()
                if withdraw.token == token and withdraw.on then StepWithdraw() end
            end)
            return
        end
        if not BankIsOpen() then
            ClearHeld()
            FinishWithdraw("bank")
            return
        end
        if InCombatLockdown and InCombatLockdown() then
            ClearHeld()
            FinishWithdraw("combat")
            return
        end
        if not PickupSlot(destBag, destSlot) then
            ClearHeld()
            FinishWithdraw("api")
            return
        end
        AfterSettle(token, false, function()
            if withdraw.token ~= token or not withdraw.on then return end
            if HoldingItem() then
                -- Destination refused the stack (full / locked). Treat as inventory full.
                ClearHeld()
                ShowInvFull()
                FinishWithdraw("full")
                return
            end
            withdraw.moved[line.id] = (withdraw.moved[line.id] or 0) + take
            withdraw.waiting = false
            withdraw.fails = 0
            -- Brief pause so GetItemCount sees bags before the next pull check.
            SafeAfter(0.12, function()
                if withdraw.token ~= token or not withdraw.on then return end
                pcall(RefreshPlanCounts)
                StepWithdraw()
            end)
        end, function()
            -- Cursor API never cleared; assume the place succeeded if the bank stack shrank / bags grew.
            if withdraw.token ~= token or not withdraw.on then return end
            ClearHeld()
            withdraw.moved[line.id] = (withdraw.moved[line.id] or 0) + take
            withdraw.waiting = false
            withdraw.fails = 0
            SafeAfter(0.12, function()
                if withdraw.token ~= token or not withdraw.on then return end
                pcall(RefreshPlanCounts)
                StepWithdraw()
            end)
        end)
    end, function()
        -- Never saw the item on the cursor — retry or stop.
        if withdraw.token ~= token or not withdraw.on then return end
        withdraw.waiting = false
        withdraw.fails = (withdraw.fails or 0) + 1
        ClearHeld()
        if withdraw.fails >= 5 then
            FinishWithdraw("api")
            return
        end
        SafeAfter(0.05, function()
            if withdraw.token == token and withdraw.on then StepWithdraw() end
        end)
    end)
end

-- pcall every step so a missing Forever API never becomes a raw Lua error in chat.
StepWithdraw = function()
    local ok, err = pcall(RunStepWithdraw)
    if not ok then
        ClearHeld()
        if withdraw.on then FinishWithdraw("api") end
        SetStatus("|cffff4040Bank withdraw stopped.|r")
        if ns.Say then ns.Say("|cffff4040Bank withdraw failed:|r " .. tostring(err)) end
    end
end

local function StartWithdraw()
    if withdraw.on then return end
    if InCombatLockdown and InCombatLockdown() then
        SetStatus("|cffff4040Leave combat before withdrawing from the bank.|r")
        return
    end
    if not BankIsOpen() then
        SetStatus("|cffff4040Open your bank to withdraw items.|r")
        if RefreshBankButton then RefreshBankButton() end
        return
    end
    if not plan or PlanBankNeed() <= 0 then
        SetStatus("No plan materials need withdrawing from the bank.")
        if RefreshBankButton then RefreshBankButton() end
        return
    end
    if wipe then wipe(withdraw.moved) else withdraw.moved = {} end
    withdraw.on = true
    withdraw.waiting = false
    withdraw.fails = 0
    withdraw.token = withdraw.token + 1
    if sheet and sheet.bankButton then sheet.bankButton:Disable() end
    SetStatus("Withdrawing from bank...")
    StepWithdraw()
end

local function Guard(fn)
    local ok, err = pcall(fn)
    if not ok then
        ns.Say("|cffff4040List error:|r " .. tostring(err))
        if sheet and sheet.status then sheet.status:SetText("|cffff4040The list failed. Details are in chat.|r") end
    end
end

local function Blank(kind, goal)
    return { kind = kind, goal = goal, lines = {}, byID = {}, warnings = {}, outcomes = {} }
end

local function AddOutcome(list, outcome)
    list.outcomes = list.outcomes or {}
    list.outcomes[#list.outcomes + 1] = outcome
    return outcome
end

local function AddLine(list, itemID, count, name, why, unit)
    if not itemID or count <= 0 then return end
    local line = list.byID[itemID]
    if not line then
        -- Catalog/fallback text kept; live GetItemInfo name resolved at UI / TSM boundary.
        line = { id = itemID, name = ns.ItemLabel(itemID, name) or name, need = 0, unit = unit, purposes = {}, seen = {} }
        list.byID[itemID] = line
        list.lines[#list.lines + 1] = line
    elseif name and (not line.name or tostring(line.name):match("^item:")) then
        line.name = ns.ItemLabel(itemID, name) or name
    end
    line.need = line.need + count
    if unit and not line.unit then line.unit = unit end
    if not line.seen[why] then
        line.seen[why] = true
        line.purposes[#line.purposes + 1] = why
    end
    return line
end

-- Display-only writ side. Not in byID, so budget, buffer, and stock room ignore it.
local function AddGapLine(list, itemID, count, name, why, gap)
    if not itemID or count <= 0 then return end
    local line = {
        id = itemID,
        name = ns.ItemLabel(itemID, name) or name,
        need = count,
        purposes = { why },
        priceGap = true,
        gap = gap,
    }
    list.lines[#list.lines + 1] = line
    return line
end

local function Owned(itemID)
    -- Match FinishPlan: bank counts whenever Ignore bank is off, for every price book.
    local withBank = not ns.db.planIgnoreBank
    local bags, bank = ns.CountStock(itemID, withBank)
    if ns.db.planIgnoreBags then bags = 0 end
    if ns.db.planIgnoreBank then bank = 0 end
    return bags + bank
end

local function Room(list, itemID)
    local listed = stock[itemID]
    if listed == nil then return math.huge end
    local used = list.byID[itemID] and list.byID[itemID].need or 0
    return max(0, listed + Owned(itemID) - used)
end

-- Forward: live ladder helpers assigned after AH survey locals exist.
local HasLadder, LiveCost
-- Permanent Plan rule: scan cost-efficiency to goal×1.20, then pick by Real net to goal.
local PLAN_SCAN_BUFFER = 1.20

-- After the AH survey, Plan and Buy money uses live ladders only (no saved book prices).
local livePricesOnly = false

local function NoteLaddersCleared()
    livePricesOnly = false
end

-- One unit from the live scan. Nil when that item has no positive listing.
local function LiveUnit(itemID)
    if not (HasLadder and HasLadder(itemID) and LiveCost) then return nil end
    local got, total = LiveCost(itemID, 1)
    if got >= 1 and total and total > 0 then return total end
    local entries = ladders[itemID]
    if entries and entries[1] and entries[1].unit and entries[1].unit > 0 then
        return entries[1].unit
    end
end

local function SavedUnit(itemID)
    if ns.RealNetPriceOf then
        local unit = ns.RealNetPriceOf(itemID)
        if unit and unit > 0 then return unit end
    end
    if ns.ScannedPriceOf then
        local unit = ns.ScannedPriceOf(itemID)
        if unit and unit > 0 then return unit end
    end
end

-- Live listing when the scan has one. Saved book only before that scan, so the
-- first list still has rows to query. Never a saved price once livePricesOnly is set.
local function PlanUnit(itemID)
    local live = LiveUnit(itemID)
    if live and live > 0 then return live end
    if livePricesOnly then return nil end
    return SavedUnit(itemID)
end

-- Gap labels: a side is priced if the live scan or the saved book has a positive quote.
local function PricedUnit(itemID)
    local live = LiveUnit(itemID)
    if live and live > 0 then return live end
    return SavedUnit(itemID)
end

local function FavorChoices()
    local level = UnitLevel("player") or 1
    local choices = {}
    for _, crate in ipairs(ns.CRATES) do
        if level >= ns.RANK[crate.tier].level and not ns.IsSkipped("crates", crate.id) then
            local favor, coin = ns.Payout(crate)
            local cratePrice = ns.PriceOf(crate.id)
            if favor and favor > 0 and cratePrice then
                for _, bundle in ipairs(crate.bundles) do
                    local unit = ns.PriceOf(bundle.id)
                    if unit then
                        choices[#choices + 1] = {
                            crate = crate, favor = favor, coin = coin or 0, cratePrice = cratePrice,
                            bundle = bundle, unit = unit,
                            each = (cratePrice + unit * bundle.count - (coin or 0)) / favor,
                        }
                    end
                end
            end
        end
    end
    table.sort(choices, function(a, b) return a.each < b.each end)
    return choices
end

-- Listed count for Favor crate and filling rows. After a live scan, a queried
-- item with no ladder is none on the AH. Unqueried stays unknown so the next
-- crate can still be chosen and then scanned.
local function FavorListed(itemID)
    local listed = stock[itemID]
    if listed ~= nil then return listed end
    if livePricesOnly and survey.tried and survey.tried[itemID] then
        return 0
    end
    return nil
end

local function FavorRoom(list, itemID)
    local listed = FavorListed(itemID)
    if listed == nil then return math.huge end
    local used = list.byID[itemID] and list.byID[itemID].need or 0
    return max(0, listed + Owned(itemID) - used)
end

local function FavorPoolRoom(used, itemID)
    local listed = FavorListed(itemID)
    if listed == nil then return math.huge end
    return max(0, listed + Owned(itemID) - (used[itemID] or 0))
end

local function Fits(list, choice)
    return min(FavorRoom(list, choice.crate.id), floor(FavorRoom(list, choice.bundle.id) / choice.bundle.count))
end

-- Virtual stock room while building a scan pool (before committing AddLine).
local function PoolRoom(used, itemID)
    local listed = stock[itemID]
    if listed == nil then return math.huge end
    return max(0, listed + Owned(itemID) - (used[itemID] or 0))
end

local function PoolFits(used, choice)
    return min(FavorPoolRoom(used, choice.crate.id), floor(FavorPoolRoom(used, choice.bundle.id) / choice.bundle.count))
end

local function PoolTake(used, choice, count)
    used[choice.crate.id] = (used[choice.crate.id] or 0) + count
    local bid = choice.bundle.id
    used[bid] = (used[bid] or 0) + choice.bundle.count * count
end

local function CommitCrateFills(list, choice, count)
    if count <= 0 then return end
    local bundle = choice.bundle
    local crateLine = AddLine(list, choice.crate.id, count, choice.crate.fullName, "fill for Favor", choice.cratePrice)
    AddLine(list, bundle.id, bundle.count * count, bundle.label, "crate filling", choice.unit)
    if crateLine then
        crateLine.outcomes = crateLine.outcomes or {}
        crateLine.outcomes[#crateLine.outcomes + 1] = AddOutcome(list, {
            kind = "crate",
            coin = (choice.coin or 0) * count,
            parts = {
                { id = choice.crate.id, count = count },
                { id = bundle.id, count = bundle.count * count },
            },
        })
    end
end

-- Favor: (1) scan Per-favor order to goal×1.20 (2) re-rank by Real net (3) pick to goal only.
local function AddFavor(list, favorNeeded)
    if favorNeeded <= 0 then return true end
    local choices = FavorChoices()
    if #choices == 0 then
        list.warnings[#list.warnings + 1] = "No crate has both a crate price and a fill price yet."
        return false
    end
    local scanTarget = favorNeeded * PLAN_SCAN_BUFFER
    local used, pool, got = {}, {}, 0
    for _, choice in ipairs(choices) do
        if got >= scanTarget then break end
        local n = min(ceil((scanTarget - got) / choice.favor), PoolFits(used, choice))
        if n > 0 then
            local crateLive = PlanUnit(choice.crate.id)
            local fillLive = PlanUnit(choice.bundle.id)
            -- Real net money side needs scanned prices; skip ranking entry if missing.
            local realNetEach = (crateLive and fillLive)
                and ((choice.coin or 0) - crateLive - fillLive * choice.bundle.count)
                or -math.huge
            pool[#pool + 1] = { choice = choice, count = n, realNetEach = realNetEach }
            PoolTake(used, choice, n)
            got = got + choice.favor * n
        end
    end
    table.sort(pool, function(a, b)
        if a.realNetEach ~= b.realNetEach then return a.realNetEach > b.realNetEach end
        return a.choice.each < b.choice.each
    end)
    local left = favorNeeded
    for _, entry in ipairs(pool) do
        if left <= 0 then break end
        local n = min(entry.count, ceil(left / entry.choice.favor), Fits(list, entry.choice))
        if n > 0 then
            CommitCrateFills(list, entry.choice, n)
            left = left - entry.choice.favor * n
        end
    end
    -- Chosen crate or filling ran out: keep going with the next best crate.
    if left > 0 then
        local rest = {}
        for _, choice in ipairs(choices) do
            local crateLive = PlanUnit(choice.crate.id)
            local fillLive = PlanUnit(choice.bundle.id)
            local realNetEach = (crateLive and fillLive)
                and ((choice.coin or 0) - crateLive - fillLive * choice.bundle.count)
                or -math.huge
            rest[#rest + 1] = { choice = choice, realNetEach = realNetEach }
        end
        table.sort(rest, function(a, b)
            if a.realNetEach ~= b.realNetEach then return a.realNetEach > b.realNetEach end
            return a.choice.each < b.choice.each
        end)
        for _, entry in ipairs(rest) do
            if left <= 0 then break end
            local n = min(ceil(left / entry.choice.favor), Fits(list, entry.choice))
            if n > 0 then
                CommitCrateFills(list, entry.choice, n)
                left = left - entry.choice.favor * n
            end
        end
    end
    if left > 0 then
        list.warnings[#list.warnings + 1] = format("The AH is %d Favor short.", left)
        return false
    end
    return true
end

function ns.PlanFavor(goal)
    local list = Blank("favor", goal)
    AddFavor(list, goal)
    return list
end

-- Shopping Estimate (copper) if extras were added to need — same rules as FinishPlan.
local function PreviewEstimate(list, extras, extraUnits)
    local ignoreBags = ns.db.planIgnoreBags
    local useBank = not ns.db.planIgnoreBank
    local total = 0
    local seen = {}
    local function costFor(itemID, need, unit)
        if need <= 0 then return 0 end
        local bags, bank = ns.CountStock(itemID, useBank)
        local base = ignoreBags and bags or 0
        local have = bags - base
        local bankAmt = useBank and bank or 0
        local short = max(0, need - have)
        local fromBank = useBank and min(short, bankAmt) or 0
        local buy = max(0, short - fromBank)
        if buy <= 0 then return 0 end
        if not unit or unit <= 0 then return 0 end
        return unit * buy
    end
    for _, line in ipairs(list.lines) do
        seen[line.id] = true
        local need = line.need + (extras and extras[line.id] or 0)
        total = total + costFor(line.id, need, line.unit or (extraUnits and extraUnits[line.id]))
    end
    if extras then
        for itemID, add in pairs(extras) do
            if not seen[itemID] and add > 0 then
                total = total + costFor(itemID, add, extraUnits and extraUnits[itemID])
            end
        end
    end
    return total
end

-- Buy quantity after bags and bank — same split as PreviewEstimate / FinishPlan.
local function PlanBuyQty(itemID, need)
    need = need or 0
    if need <= 0 then return 0 end
    local ignoreBags = ns.db.planIgnoreBags
    local useBank = not ns.db.planIgnoreBank
    local bags, bank = ns.CountStock(itemID, useBank)
    local base = ignoreBags and bags or 0
    local have = bags - base
    local bankAmt = useBank and bank or 0
    local short = max(0, need - have)
    local fromBank = useBank and min(short, bankAmt) or 0
    return max(0, short - fromBank)
end

-- Listed-now copper for the shopping list plus extras. Nil if any buy qty
-- is not fully covered by the live scan (do not fill the gap with Estimate).
local function PreviewListed(list, extras)
    local total = 0
    local seen = {}
    local function add(itemID, need)
        local buy = PlanBuyQty(itemID, need)
        if buy <= 0 then return 0 end
        if not (HasLadder and HasLadder(itemID) and LiveCost) then return nil end
        local got, cost = LiveCost(itemID, buy)
        if not got or got < buy or not cost or cost <= 0 then return nil end
        return cost
    end
    for _, line in ipairs(list.lines) do
        if not line.priceGap then
            seen[line.id] = true
            local need = line.need + (extras and extras[line.id] or 0)
            local cost = add(line.id, need)
            if cost == nil then return nil end
            total = total + cost
        end
    end
    if extras then
        for itemID, extra in pairs(extras) do
            if not seen[itemID] and extra > 0 then
                local cost = add(itemID, extra)
                if cost == nil then return nil end
                total = total + cost
            end
        end
    end
    return total
end

-- Reputation / Profit only. Favor and Owned writs ignore these flags.
-- "force" and "ignore" cannot both be on.
local function OwnedWritPlanMode()
    local db = ns.db
    if not db then return "default" end
    local kind = db.goalKind
    if kind ~= "rep" and kind ~= "profit" then return "default" end
    if db.planForceOwnedWrits then return "force" end
    if db.planIgnoreOwnedWrits then return "ignore" end
    return "default"
end

local function WritOwnedUnfinished(order, byWrit)
    return order and ns.OwnsIncompleteWrit and ns.OwnsIncompleteWrit(order, byWrit) or false
end

-- Incomplete Craftsman's Writs only (permanent quest flag). Used by Rep / Everything profitable.
local function IncompleteWritRows()
    local byWrit = ns.QuestsForWrits and ns.QuestsForWrits() or nil
    local ignoreOwned = OwnedWritPlanMode() == "ignore"
    local rows = {}
    for _, order in ipairs(ns.WRITS or {}) do
        if not ns.WritDone(order, byWrit) then
            if not (ignoreOwned and WritOwnedUnfinished(order, byWrit)) then
                local row = ns.ScoreWrit(order)
                if row.writID then
                    rows[#rows + 1] = row
                end
            end
        end
    end
    return rows
end

local function CommitWrit(list, row)
    local order = row.order
    -- Belt-and-suspenders: completed writs never enter the buy list.
    if ns.WritDone(order) then return end
    local writLine = AddLine(list, row.writID, 1, order.title, "writ", row.writ)
    AddLine(list, order.item, order.count, order.label, "writ delivery", row.unit)
    if writLine then
        writLine.outcomes = writLine.outcomes or {}
        writLine.outcomes[#writLine.outcomes + 1] = AddOutcome(list, {
            kind = "writ",
            coin = row.coin or 0,
            parts = {
                { id = row.writID, count = 1 },
                { id = order.item, count = order.count },
            },
        })
    end
    list.writs = (list.writs or 0) + 1
    list.repTotal = (list.repTotal or 0) + (row.rep or 0)
end

-- Writ or required item has no positive auction price. Show both sides; do not
-- count cost, coin, or rep toward the budget cap or the 20% buffer.
local function CommitGapWrit(list, row)
    local order = row.order
    if not order or ns.WritDone(order) then return end
    local function side(unit)
        if unit and unit > 0 then return "excluded" end
        return "notfound"
    end
    local writUnit = PricedUnit(row.writID)
    local itemUnit = PricedUnit(order.item)
    AddGapLine(list, row.writID, 1, order.title, "writ", side(writUnit))
    AddGapLine(list, order.item, order.count, order.label, "writ delivery", side(itemUnit))
end

local function AppendGapWrits(list, rows)
    for _, row in ipairs(rows or {}) do
        if not (list.forcedOwned and row.writID and list.forcedOwned[row.writID]) then
            CommitGapWrit(list, row)
        end
    end
end

-- Owned unfinished writs, cheapest Cost per rep first.
local function OwnedUnfinishedRows()
    local byWrit = ns.QuestsForWrits and ns.QuestsForWrits() or nil
    local rows, seen = {}, {}
    for _, order in ipairs(ns.WRITS or {}) do
        local writID = ns.WritItemID and ns.WritItemID(order) or ns.WritKey(order)
        if writID and not seen[writID] and not ns.WritDone(order, byWrit)
            and not (ns.IsSkipped and ns.IsSkipped("writs", writID))
            and WritOwnedUnfinished(order, byWrit) then
            seen[writID] = true
            local row = ns.ScoreWrit and ns.ScoreWrit(order)
            if row and row.writID and not row.skipped then
                rows[#rows + 1] = row
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.each and b.each and a.each ~= b.each then return a.each < b.each end
        if a.each ~= nil and b.each == nil then return true end
        if a.each == nil and b.each ~= nil then return false end
        return (a.nameKey or "") < (b.nameKey or "")
    end)
    return rows
end

local function MarkForcedOwned(list, writID)
    list.forcedOwned = list.forcedOwned or {}
    list.forcedOwned[writID] = true
end

local function WritPriceMissing(row)
    local order = row.order
    local writKnown = PricedUnit(row.writID)
    local matKnown = order and order.item and PricedUnit(order.item)
    return not writKnown or writKnown <= 0 or not matKnown or matKnown <= 0
end

-- Force owned writs: prefer owned unfinished writs until the Reputation aim is met.
-- Returns the reputation those priced writs add.
local function CommitForcedOwnedWrits(list, goal)
    if OwnedWritPlanMode() ~= "force" or not list then return 0 end
    local addedRep = 0
    for _, row in ipairs(OwnedUnfinishedRows()) do
        if goal and addedRep >= goal then break end
        if WritPriceMissing(row) then
            CommitGapWrit(list, row)
            MarkForcedOwned(list, row.writID)
        else
            CommitWrit(list, row)
            MarkForcedOwned(list, row.writID)
            addedRep = addedRep + (row.rep or 0)
        end
    end
    return addedRep
end

-- Profit: prefer owned unfinished writs until the budget is filled.
local function CommitForcedOwnedProfit(list)
    if OwnedWritPlanMode() ~= "force" or not list then return end
    local budget = list.budget
    for _, row in ipairs(OwnedUnfinishedRows()) do
        local order = row.order
        if WritPriceMissing(row) then
            CommitGapWrit(list, row)
            MarkForcedOwned(list, row.writID)
        elseif budget and livePricesOnly then
            local extras = { [row.writID] = 1, [order.item] = order.count }
            local nextListed = PreviewListed(list, extras)
            if nextListed and nextListed <= budget then
                CommitWrit(list, row)
                MarkForcedOwned(list, row.writID)
            end
        elseif budget then
            local extras = { [row.writID] = 1, [order.item] = order.count }
            local units = { [row.writID] = row.writ, [order.item] = row.unit }
            local nextEst = PreviewEstimate(list, extras, units)
            if nextEst <= budget then
                CommitWrit(list, row)
                MarkForcedOwned(list, row.writID)
            end
        else
            CommitWrit(list, row)
            MarkForcedOwned(list, row.writID)
        end
    end
end

local function CommitReceipts(list, row, count)
    if count <= 0 then return end
    local crate = row.crate
    local emptyLine = AddLine(list, crate.id, count, crate.fullName, "receipt, leave empty", row.empty)
    if emptyLine then
        emptyLine.outcomes = emptyLine.outcomes or {}
        emptyLine.outcomes[#emptyLine.outcomes + 1] = AddOutcome(list, {
            kind = "receipt",
            coin = (ns.RECEIPT_COIN or 0) * count,
            parts = {
                { id = crate.id, count = count },
            },
        })
    end
    list.receipts = (list.receipts or 0) + count
    list.repTotal = (list.repTotal or 0) + (row.rep or ns.RepOf(ns.RECEIPT_REP) or 0) * count
end

-- Pool for Everything profitable: positive Real net, plus the next-cheapest Cost-per-rep
-- writs (count × 1.20). Nil pool means nothing profitable. `gapped` is display-only.
local function ProfitPool()
    local scored, gapped = {}, {}
    for _, row in ipairs(IncompleteWritRows()) do
        local order = row.order
        local writKnown = PricedUnit(row.writID)
        local matKnown = PricedUnit(order.item)
        local missing = (not writKnown or writKnown <= 0 or not matKnown or matKnown <= 0)
        -- No auction price: show the row, but keep it out of profitable/buffer/budget.
        if missing then
            if not row.skipped then
                gapped[#gapped + 1] = row
            end
        else
            local writLive = livePricesOnly and LiveUnit(row.writID) or PlanUnit(row.writID)
            local matLive = livePricesOnly and LiveUnit(order.item) or PlanUnit(order.item)
            -- Real net is the live scan once that scan exists; saved prices are only the pre-scan rank.
            if writLive and matLive and writLive > 0 and matLive > 0 then
                scored[#scored + 1] = {
                    row = row,
                    realNet = (row.coin or 0) - writLive - matLive * order.count,
                    each = row.each,
                }
            end
        end
    end

    local profitable, rest = {}, {}
    for _, entry in ipairs(scored) do
        if entry.realNet > 0 then
            profitable[#profitable + 1] = entry
        else
            rest[#rest + 1] = entry
        end
    end
    if #profitable == 0 then return nil, gapped end

    -- +20% count buffer: next-cheapest Cost per rep among non-profitable (not delivered).
    table.sort(rest, function(a, b)
        if a.each and b.each and a.each ~= b.each then return a.each < b.each end
        if a.each ~= nil and b.each == nil then return true end
        if a.each == nil and b.each ~= nil then return false end
        return (a.row.nameKey or "") < (b.row.nameKey or "")
    end)
    local bufferN = max(0, ceil(#profitable * PLAN_SCAN_BUFFER) - #profitable)
    local pool = {}
    for _, entry in ipairs(profitable) do
        pool[#pool + 1] = entry
    end
    for i = 1, min(bufferN, #rest) do
        pool[#pool + 1] = rest[i]
    end
    table.sort(pool, function(a, b)
        if a.realNet ~= b.realNet then return a.realNet > b.realNet end
        if a.each and b.each and a.each ~= b.each then return a.each < b.each end
        return (a.row.nameKey or "") < (b.row.nameKey or "")
    end)
    return pool, gapped
end

-- Everything profitable: all positive-Real-net writs + 20% more by Cost per rep, then Real-net pick (buffer not delivered).
-- budgetCopper nil/≤0 = no spend cap. With a budget, commit while the running estimate stays
-- within the budget, and stop once it would pass budget × 1.20. That first list can finish
-- with Listed now under the budget; later scans add writs against the same original cap.
function ns.PlanProfit(budgetCopper)
    local list = Blank("profit", 0)
    list.budget = (budgetCopper and budgetCopper > 0) and budgetCopper or nil
    CommitForcedOwnedProfit(list)
    local pool, gapped = ProfitPool()
    if not pool then
        if (list.writs or 0) == 0 then
            list.warnings[#list.warnings + 1] = "No profitable writs"
        end
        AppendGapWrits(list, gapped)
        return list
    end

    local budget = list.budget
    local overBudget = false
    for _, entry in ipairs(pool) do
        if entry.realNet > 0 then
            local row = entry.row
            local order = row.order
            if list.byID[row.writID] or (list.forcedOwned and list.forcedOwned[row.writID]) then
                -- Already forced onto the list.
            elseif Room(list, row.writID) >= 1 and Room(list, order.item) >= order.count then
                if budget and livePricesOnly then
                    local extras = { [row.writID] = 1, [order.item] = order.count }
                    local nextListed = PreviewListed(list, extras)
                    -- Missing live price: skip this writ and keep the budget for the next ones.
                    if nextListed and nextListed <= budget then
                        CommitWrit(list, row)
                    elseif nextListed and nextListed > budget then
                        overBudget = true
                    end
                elseif budget then
                    local extras = { [row.writID] = 1, [order.item] = order.count }
                    local units = { [row.writID] = row.writ, [order.item] = row.unit }
                    local nextEst = PreviewEstimate(list, extras, units)
                    -- Original cap: budget × 1.20. Later writs past that cap wait for another scan.
                    if nextEst > budget * PLAN_SCAN_BUFFER then
                        break
                    elseif nextEst <= budget then
                        CommitWrit(list, row)
                    end
                else
                    CommitWrit(list, row)
                end
            end
        end
    end

    if (list.writs or 0) == 0 and budget and (not livePricesOnly or overBudget) then
        list.warnings[#list.warnings + 1] = "Budget is too low for any profitable writ."
    end
    AppendGapWrits(list, gapped)
    return list
end

-- Rep: one pool of writs + receipts, Cost per rep ascending → scan goal×1.20 → Real net pick to goal.
function ns.PlanRep(goal)
    local db = ns.db
    local list = Blank("rep", goal)
    local forcedRep = CommitForcedOwnedWrits(list, goal)
    local left = goal - forcedRep
    local candidates, gapped = {}, {}

    -- Force / Ignore owned writs only make sense with writs on the list.
    if db.planForceOwnedWrits or db.planIgnoreOwnedWrits then
        db.planWrits = true
    end
    if db.planWrits then
        for _, row in ipairs(IncompleteWritRows()) do
            if not list.byID[row.writID] and not (list.forcedOwned and list.forcedOwned[row.writID]) then
                local order = row.order
                local writKnown = PricedUnit(row.writID)
                local matKnown = PricedUnit(order.item)
                local missing = (not writKnown or writKnown <= 0 or not matKnown or matKnown <= 0)
                if missing then
                    -- Rep reward must not fill the goal or the goal×1.20 scan buffer.
                    if not row.skipped then gapped[#gapped + 1] = row end
                elseif row.each then
                    candidates[#candidates + 1] = { kind = "writ", each = row.each, rep = row.rep, row = row }
                end
            end
        end
    end

    if db.planReceipts then
        if ns.CanBuyReceipts() then
            local favorEach, favorFrom = ns.CheapestFavor()
            if not favorEach then
                list.warnings[#list.warnings + 1] = "No priced Favor path for receipts yet."
            end
            local anyEmpty = false
            for _, crate in ipairs(ns.CRATES) do
                local row = ns.ScoreReceipt(crate, favorEach, favorFrom)
                if row.empty then anyEmpty = true end
                if row.each and row.crate then
                    candidates[#candidates + 1] = { kind = "receipt", each = row.each, rep = row.rep, row = row }
                end
            end
            if not anyEmpty then
                list.warnings[#list.warnings + 1] = "No priced empty crate for receipts yet."
            end
        else
            list.warnings[#list.warnings + 1] = "Receipts need Friendly, so this list uses writs only."
        end
    end

    table.sort(candidates, function(a, b)
        if a.each ~= b.each then return a.each < b.each end
        if a.kind ~= b.kind then return a.kind < b.kind end
        return (a.row.nameKey or "") < (b.row.nameKey or "")
    end)

    local scanTarget = goal * PLAN_SCAN_BUFFER
    local pool, got, used = {}, forcedRep, {}
    for _, cand in ipairs(candidates) do
        if got >= scanTarget then break end
        if cand.kind == "writ" then
            local row = cand.row
            local order = row.order
            if PoolRoom(used, row.writID) >= 1 and PoolRoom(used, order.item) >= order.count then
                local writLive = PlanUnit(row.writID)
                local matLive = PlanUnit(order.item)
                local realNet = (writLive and matLive)
                    and ((row.coin or 0) - writLive - matLive * order.count)
                    or -math.huge
                pool[#pool + 1] = {
                    kind = "writ", each = cand.each, rep = cand.rep, count = 1,
                    row = row, realNetEach = realNet,
                }
                used[row.writID] = (used[row.writID] or 0) + 1
                used[order.item] = (used[order.item] or 0) + order.count
                got = got + cand.rep
            end
        else
            local row = cand.row
            local n = min(ceil((scanTarget - got) / cand.rep), PoolRoom(used, row.crate.id))
            if n > 0 then
                local emptyLive = PlanUnit(row.crate.id)
                local realNetEach = emptyLive and ((ns.RECEIPT_COIN or 0) - emptyLive) or -math.huge
                pool[#pool + 1] = {
                    kind = "receipt", each = cand.each, rep = cand.rep, count = n,
                    row = row, realNetEach = realNetEach,
                }
                used[row.crate.id] = (used[row.crate.id] or 0) + n
                got = got + cand.rep * n
            end
        end
    end

    table.sort(pool, function(a, b)
        if a.realNetEach ~= b.realNetEach then return a.realNetEach > b.realNetEach end
        if a.each ~= b.each then return a.each < b.each end
        return a.kind < b.kind
    end)

    for _, entry in ipairs(pool) do
        if left <= 0 then break end
        if entry.kind == "writ" then
            local row = entry.row
            local order = row.order
            if Room(list, row.writID) >= 1 and Room(list, order.item) >= order.count then
                CommitWrit(list, row)
                left = left - entry.rep
            end
        else
            local row = entry.row
            local n = min(entry.count, ceil(left / entry.rep), Room(list, row.crate.id))
            if n > 0 then
                CommitReceipts(list, row, n)
                left = left - entry.rep * n
            end
        end
    end

    local receipts = list.receipts or 0
    if receipts > 0 then
        local favorNeeded = receipts * ns.RECEIPT_FAVOR
        local have = db.planBalance and (ns.FavorOnHand() or 0) or 0
        AddFavor(list, favorNeeded - have)
    end

    if left > 0 then
        list.warnings[#list.warnings + 1] = format("This list is %d reputation short.", left)
    end
    AppendGapWrits(list, gapped)
    return list
end

function ns.FinishPlan(list)
    list.total, list.unpriced = 0, 0
    local ignoreBags = ns.db.planIgnoreBags
    local useBank = not ns.db.planIgnoreBank
    for _, line in ipairs(list.lines) do
        local bags, bank = ns.CountStock(line.id, useBank)
        line.startCount = bags
        line.base = ignoreBags and bags or 0
        line.have = bags - line.base
        line.bank = useBank and bank or 0
        local short = max(0, line.need - line.have)
        line.fromBank = useBank and min(short, bank) or 0
        if line.priceGap then
            -- Display only. Cost is not part of Estimate, Listed now, or the budget.
            line.buy = 0
            line.fromBank = 0
            line.est = nil
        else
            line.buy = max(0, short - line.fromBank)
            line.est = line.unit and line.unit * line.buy
            if line.buy > 0 then
                if line.est then list.total = list.total + line.est else list.unpriced = list.unpriced + 1 end
            end
        end
        line.bought = line.bought or 0
    end
    local priced = {}
    for _, outcome in ipairs(list.outcomes or {}) do
        for _, part in ipairs(outcome.parts or {}) do
            if part.id then priced[part.id] = true end
        end
    end
    for _, line in ipairs(list.lines) do
        if priced[line.id] and not line.priceGap then line.forRealNet = true end
    end
    return list
end

-- Same scoring and commit path as the old owned-writs button.
local function OwnedWritList()
    local list = Blank("writs", 0)
    local seen = {}
    for _, order in ipairs(ns.WRITS or {}) do
        local writID = ns.WritItemID(order)
        if writID and not seen[writID] and not ns.IsSkipped("writs", writID) and not ns.WritDone(order) then
            local owned = ns.CountOwned and ns.CountOwned(writID) or ns.CountItem(writID) or 0
            if owned > 0 then
                seen[writID] = true
                local row = ns.ScoreWrit and ns.ScoreWrit(order)
                if row and row.writID then
                    local writOrder = row.order
                    local writLive = PlanUnit(row.writID)
                    local matLive = writOrder and PlanUnit(writOrder.item)
                    if not writLive or writLive <= 0 or not matLive or matLive <= 0 then
                        CommitGapWrit(list, row)
                    else
                        CommitWrit(list, row)
                    end
                end
            end
        end
    end
    return list
end

function ns.BuildPlan()
    local db = ns.db
    local list
    if db.goalKind == "rep" then
        list = ns.PlanRep(tonumber(db.planRepAim))
    elseif db.goalKind == "profit" then
        local budget = tonumber(db.planBudgetCopper)
        if not budget or budget <= 0 then budget = nil end
        list = ns.PlanProfit(budget)
    elseif db.goalKind == "owned" then
        list = OwnedWritList()
    else
        list = ns.PlanFavor(tonumber(db.planFavorAim))
    end
    return ns.FinishPlan(list)
end

-- Assign the forward-declared Status (do not use `local function` here — that would shadow it as nil).
Status = function(text)
    if not (sheet and sheet.status) then return end
    sheet.status:SetText(text or "")
    if sheet.LayoutStatus then sheet:LayoutStatus() end
end

-- Plan status stack, top to bottom:
-- Before the scan: the open-AH line.
-- Once the AH-open scan starts: that line is replaced by "AH scan started."
-- Then "N stacks to buy." and Lowest, or the current scan line.
local statusScanStarted = false
local statusAhOpen = false
local statusTail = ""
local AH_OPEN_LINE = "|cffb4b4bcOpen the AH. The scan starts when it opens.|r"

local function PaintStatus(tail)
    if tail ~= nil then statusTail = tail end
    local lines = {}
    if statusScanStarted then
        lines[#lines + 1] = "|cffb4b4bcAH scan started.|r"
    end
    if statusAhOpen then
        lines[#lines + 1] = AH_OPEN_LINE
    end
    if statusTail and statusTail ~= "" then
        lines[#lines + 1] = statusTail
    end
    Status(table.concat(lines, "\n"))
end

-- Exact buy-count status for every Plan and Buy mode. Nil cap does not become a number.
local function PaintStacksBuyStatus(extra)
    local n = StacksToBuy(plan)
    if n == nil then return false end
    local line = format("%d stacks to buy.", n)
    if extra and extra ~= "" then
        PaintStatus(line .. "\n" .. extra)
    elseif n > 0 then
        PaintStatus(line)
    else
        PaintStatus("List ready: you already have everything.")
    end
    return true
end

RefreshStacksBuyStatus = function()
    if not (plan and sheet and sheet.Refresh and sheet.IsShown and sheet:IsShown()) then return end
    sheet:Refresh()
end

local function Still(line)
    local short = line.need - ((ns.CountItem(line.id) or 0) - (line.base or 0))
    return max(0, min(line.buy - line.bought, short))
end

local function Current()
    if not plan then return nil end
    for _, line in ipairs(plan.lines) do
        if not line.skipped and Still(line) > 0 then return line end
    end
end

local function ResetBuy(cancel)
    if cancel and (buy.phase == "confirm" or buy.phase == "pricing") and not buy.auctionID
        and C_AuctionHouse and C_AuctionHouse.CancelCommoditiesPurchase then
        pcall(C_AuctionHouse.CancelCommoditiesPurchase)
    end
    buy.token = buy.token + 1
    buy.phase, buy.line, buy.qty, buy.total, buy.unit, buy.auctionID, buy.key, buy.order, buy.auto, buy.note = "idle"
end

local function Later(seconds, phase, message, nextPhase)
    local token = buy.token
    C_Timer.After(seconds, function()
        if buy.token ~= token or buy.phase ~= phase then return end
        if nextPhase then buy.phase = nextPhase else ResetBuy() end
        Status(message)
        if RefreshBuy then RefreshBuy() end
    end)
end

local function SortPrice()
    if Enum and Enum.AuctionHouseSortOrder then
        return { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
    end
    return {}
end

local function PriceLine(total, unit)
    local line = buy.line
    local text = format("%dx %s: %s (%s each).", buy.qty, line.name, ns.Coins(total), ns.Coins(unit))
    if line.unit and unit > line.unit * 1.25 then
        text = text .. "\n|cffff4040(above the estimate)|r"
    end
    return text
end

local function AskCommodity(prefix)
    buy.token = buy.token + 1
    buy.phase = "pricing"
    C_AuctionHouse.StartCommoditiesPurchase(buy.line.id, buy.qty)
    Status((prefix or "") .. " Asking for the final price...")
    Later(PRICE_WAIT, "pricing", (prefix or "") .. " No final price. Click Check price to ask again.", "ready")
end

-- Plan rows are 18px so the 14px number face outline is not clipped.
-- Proceed scrolls this row to the top of the list when it is off screen.
local PLAN_ROW_H = 18

local function ScrollBuyLineIntoView(line)
    local scroll = sheet and sheet.listScroll
    if not (scroll and plan and line) then return end
    local index
    for i = 1, #plan.lines do
        if plan.lines[i] == line then
            index = i
            break
        end
    end
    if not index then return end
    local top = (index - 1) * PLAN_ROW_H
    local view = scroll:GetHeight() or 0
    if view < PLAN_ROW_H then return end
    if scroll.SyncBar then scroll:SyncBar() end
    local offset = scroll:GetVerticalScroll() or 0
    if top >= offset and top + PLAN_ROW_H <= offset + view then return end
    local range = scroll:GetVerticalScrollRange() or 0
    local nextOffset = top
    if nextOffset < 0 then nextOffset = 0 end
    if nextOffset > range then nextOffset = range end
    if scroll.scrollBar then scroll.scrollBar:SetValue(nextOffset) end
    scroll:SetVerticalScroll(nextOffset)
end

local function SearchLine(line)
    ResetBuy()
    buy.line, buy.qty = line, Still(line)
    buy.key = C_AuctionHouse.MakeItemKey(line.id)
    buy.phase = "searching"
    C_AuctionHouse.SendSearchQuery(buy.key, SortPrice(), true)
    Status("Searching for " .. line.name .. "...")
    ScrollBuyLineIntoView(line)
    Later(SEARCH_WAIT, "searching", "|cffff4040No answer for " .. line.name .. ". Click to search again.|r")
end

local function SearchNext()
    if survey.on or buy.phase ~= "idle" or not (sheet and sheet:IsShown()) then return end
    local line = Current()
    if line then SearchLine(line) end
    if RefreshBuy then RefreshBuy() end
end

HasLadder = function(itemID)
    local entries = itemID and ladders[itemID]
    return entries ~= nil and #entries > 0
end

-- Walk cheapest lots first. Commodities can take partial stacks.
-- Whole (item) auctions must be bought entire: a lot larger than need still counts as
-- available (fills `remaining`) at the full buyout — otherwise writ papers listed only
-- in oversized stacks showed Listed "none".
LiveCost = function(itemID, want)
    local got, total = 0, 0
    for _, entry in ipairs(ladders[itemID] or {}) do
        if got >= want then break end
        local remaining = want - got
        local take, cost = 0, 0
        if entry.whole then
            if entry.qty > 0 and remaining > 0 then
                if entry.qty <= remaining then
                    take = entry.qty
                else
                    take = remaining
                end
                cost = entry.buyout or (entry.unit * entry.qty)
            end
        else
            take = min(entry.qty, remaining)
            cost = take * entry.unit
        end
        if take > 0 then
            got, total = got + take, total + cost
        end
    end
    return min(got, want), total
end

local function ApplyLive(list)
    if not list then return end
    for _, line in ipairs(list.lines) do
        if line.buy > 0 and HasLadder(line.id) then
            local got, cost = LiveCost(line.id, line.buy)
            line.liveAvail = got
            -- Always keep a listed total when any lot priced the need (one tier or many).
            if got > 0 and cost and cost > 0 then
                line.liveTotal = cost
            else
                line.liveTotal = nil
            end
        end
    end
    if list.scanned and ns.ComputePlanRealNets then ns.ComputePlanRealNets(list) end
end

-- Real net prefers the live scan. A row that already has a saved price still counts
-- when that item has no listing, so one missing ladder does not blank the footer.
local function RealNetUnit(list, itemID)
    local live = LiveUnit(itemID)
    if live and live > 0 then return live end
    local line = list and list.byID and list.byID[itemID]
    if line and line.unit and line.unit > 0 then return line.unit end
    return SavedUnit(itemID)
end

local function RealNetPartCost(list, itemID, count)
    count = count or 0
    if count <= 0 then return 0 end
    if HasLadder(itemID) then
        local got, total = LiveCost(itemID, count)
        if got >= count and total then return total end
        local unit = RealNetUnit(list, itemID)
        if got > 0 and total and unit then
            return total + unit * (count - got)
        end
    end
    local unit = RealNetUnit(list, itemID)
    return unit and unit * count or nil
end

-- Profit-signed Real net per planned outcome (writ / crate fill / receipt).
-- Only after list.scanned; otherwise column/footer show a dash.
-- realNetCost is the spent total subtracted to get realNetTotal (RoI denominator).
function ns.ComputePlanRealNets(list)
    if not list then return end
    list.realNetTotal = nil
    list.realNetCost = nil
    for _, outcome in ipairs(list.outcomes or {}) do
        outcome.realNet = nil
    end
    if not list.scanned then return end
    local sum, costSum, allOk = 0, 0, true
    local any = false
    for _, outcome in ipairs(list.outcomes or {}) do
        any = true
        local spent = 0
        for _, part in ipairs(outcome.parts or {}) do
            local cost = RealNetPartCost(list, part.id, part.count)
            if cost == nil then
                spent = nil
                break
            end
            spent = spent + cost
        end
        if spent ~= nil then
            outcome.realNet = (outcome.coin or 0) - spent
            sum = sum + outcome.realNet
            costSum = costSum + spent
        else
            allOk = false
        end
    end
    if allOk then
        list.realNetTotal = any and sum or 0
        list.realNetCost = any and costSum or 0
    end
end

-- Same outcome formula as Real net (coin minus each part's cost), priced from the
-- Estimate column unit (line.unit). Gap rows are not outcomes, so they stay out
-- the way Estimate leaves them out. No live ladder and no saved-price fallback.
-- Nil when nothing can be priced, or any committed outcome is missing a unit.
local function EstimateNet(list)
    if not list then return nil, nil end
    local sum, costSum = 0, 0
    local saw = false
    for _, outcome in ipairs(list.outcomes or {}) do
        saw = true
        local spent = 0
        for _, part in ipairs(outcome.parts or {}) do
            local count = part.count or 0
            local cost = 0
            if count > 0 then
                local line = list.byID and list.byID[part.id]
                local unit = line and not line.priceGap and line.unit
                if not unit or unit <= 0 then return nil, nil end
                cost = unit * count
            end
            spent = spent + cost
        end
        sum = sum + (outcome.coin or 0) - spent
        costSum = costSum + spent
    end
    if not saw then return nil, nil end
    return sum, costSum
end

-- Footer "RoI: N%". N = real net / subtracted cost * 100, nearest whole percent.
-- Missing net or cost, or a zero cost, omits the entry.
local function RoISuffix(net, cost)
    if net == nil or cost == nil or cost == 0 then return "" end
    local neg = (net < 0) ~= (cost < 0)
    local n, c = abs(net), abs(cost)
    -- Half away from zero. Epsilon keeps an exact .5 from landing just under the next integer.
    local rounded = floor((n * 200 + c) / (c * 2) + 1e-9)
    if neg then rounded = -rounded end
    return format("    RoI: %d%%", rounded)
end

local function Shortages(list)
    local names = {}
    for _, line in ipairs(list.lines) do
        if line.buy > 0 and line.liveAvail and line.liveAvail < line.buy then
            names[#names + 1] = line.liveAvail == 0 and (line.name .. " (none)") or format("%s (only %d)", line.name, line.liveAvail)
        end
    end
    return names
end

-- Favor crate or filling the scan could not buy (none listed, Listed ?, or short).
local function FavorFillShort(list)
    if not list then return false end
    for _, line in ipairs(list.lines or {}) do
        local favorLine = false
        for _, why in ipairs(line.purposes or {}) do
            if why == "fill for Favor" or why == "crate filling" then
                favorLine = true
                break
            end
        end
        if favorLine and (line.buy or 0) > 0 and not line.priceGap then
            if survey.tried and survey.tried[line.id] and not HasLadder(line.id) then
                return true
            end
            if line.liveAvail and line.liveAvail < line.buy then
                return true
            end
        end
    end
    return false
end

local function Unchecked(list)
    local count = 0
    for _, line in ipairs(list.lines) do
        if not line.priceGap and not HasLadder(line.id) and (line.buy > 0 or line.forRealNet) then
            count = count + 1
        end
    end
    return count
end

local function HasAnyLadder()
    for _, entries in pairs(ladders) do
        if entries and #entries > 0 then return true end
    end
    return false
end

local StartSurvey

-- Three pricing passes for a budget list: the first scan, then at most two fills.
local BUDGET_FILL_SCANS = 3

local function SumListed(list)
    local live = 0
    if not (list and list.lines) then return live end
    for _, line in ipairs(list.lines) do
        if (line.buy or 0) > 0 and line.liveTotal then
            live = live + line.liveTotal
        end
    end
    return live
end

-- Stop another scan when the gap versus the original budget is under 10%.
local function BudgetGapStopsFill(list)
    local budget = survey.budgetCopper or (list and list.budget)
    if not budget or budget <= 0 then return true end
    local gap = budget - SumListed(list)
    if gap <= 0 then return true end
    return gap * 10 < budget
end

-- Extra copper to buy `add` more of itemID on top of what this list already needs.
local function FillSideCost(list, itemID, add, unit)
    if not add or add <= 0 then return 0 end
    local line = list.byID[itemID]
    local already = line and line.need or 0
    local beforeQty = PlanBuyQty(itemID, already)
    local afterQty = PlanBuyQty(itemID, already + add)
    local extra = afterQty - beforeQty
    if extra <= 0 then return 0 end
    if HasLadder and HasLadder(itemID) and LiveCost then
        local gotAfter, totalAfter = LiveCost(itemID, afterQty)
        local gotBefore, totalBefore = 0, 0
        if beforeQty > 0 then
            gotBefore, totalBefore = LiveCost(itemID, beforeQty)
        end
        if gotAfter and gotAfter >= afterQty and totalAfter
            and (beforeQty <= 0 or (gotBefore and gotBefore >= beforeQty and totalBefore)) then
            return (totalAfter or 0) - (totalBefore or 0)
        end
        local live = LiveUnit(itemID)
        if live and live > 0 then unit = live end
    end
    if not unit or unit <= 0 then return nil end
    return unit * extra
end

-- A buy side still needs an auction query (not owned, not already priced, not already asked).
local function NeedsBudgetQuery(itemID, count)
    local qty = PlanBuyQty(itemID, count)
    if qty <= 0 then return false end
    if HasLadder and HasLadder(itemID) then return false end
    if survey.tried and survey.tried[itemID] then return false end
    return true
end

-- Add later writs toward the original budget. Cap is that budget × 1.20, not the leftover.
local function AppendProfitFill(list)
    local budget = survey.budgetCopper or (list and list.budget)
    if not list or not budget or budget <= 0 then return 0 end
    local cap = budget * PLAN_SCAN_BUFFER
    local wasLive = livePricesOnly
    livePricesOnly = false
    local pool = ProfitPool()
    livePricesOnly = wasLive
    if not pool then return 0 end
    survey.filledWrits = survey.filledWrits or {}
    local running = SumListed(list)
    local added = 0
    for _, entry in ipairs(pool) do
        if entry.realNet > 0 then
            local row = entry.row
            local order = row.order
            if order and row.writID and not list.byID[row.writID] and not survey.filledWrits[row.writID]
                and Room(list, row.writID) >= 1 and Room(list, order.item) >= order.count
                and (NeedsBudgetQuery(row.writID, 1) or NeedsBudgetQuery(order.item, order.count)) then
                local writCost = FillSideCost(list, row.writID, 1, row.writ)
                local matCost = FillSideCost(list, order.item, order.count, row.unit)
                if writCost and matCost then
                    local cost = writCost + matCost
                    if cost > 0 then
                        -- No room left under the original budget; later writs cost more than zero too.
                        if running >= budget then break end
                        local nextCost = running + cost
                        -- Cap stays the original budget × 1.20, not the leftover. One writ that
                        -- jumps over that cap must not cancel the fill; a later cheaper writ can still fit.
                        if nextCost <= budget and nextCost <= cap then
                            CommitWrit(list, row)
                            survey.filledWrits[row.writID] = true
                            running = nextCost
                            added = added + 1
                        end
                    end
                end
            end
        end
    end
    if added > 0 then ns.FinishPlan(list) end
    return added
end

local function SettleBudgetPlan()
    local pending = plan.budgetFillPending
    local fromBuild = plan.fromBuild
    local filled = survey.budgetCopper
    livePricesOnly = true
    plan = ns.BuildPlan()
    plan.fromBuild = fromBuild
    plan.budgetFillPending = pending
    plan.pricedLive = true
    if filled and filled > 0 then plan.budget = filled end
    plan.scanned = true
    ApplyLive(plan)
    plan.liveTotal = SumListed(plan)
    if sheet then sheet:Refresh() end
end

local function WritOutcomePresent(list, writID)
    for _, outcome in ipairs(list.outcomes or {}) do
        if outcome.kind == "writ" then
            for _, part in ipairs(outcome.parts or {}) do
                if part.id == writID then return true end
            end
        end
    end
end

-- After the scan loops: a list item that belongs to an incomplete writ, or an
-- incomplete writ paper the player already has, must bring its other side along.
local function AddMissingCounterparts(list)
    if not (list and list.byID and ns.WRITS) then return false end
    -- Favor is crates only. Writs give no Favor, and crate fillings can share
    -- itemIDs with writ deliveries.
    if list.kind == "favor" then return false end
    local byWrit = ns.QuestsForWrits and ns.QuestsForWrits() or nil
    local added = false
    for _, order in ipairs(ns.WRITS) do
        local writID = ns.WritItemID and ns.WritItemID(order) or ns.WritKey(order)
        if writID and order.item and not ns.WritDone(order, byWrit)
            and not (ns.IsSkipped and ns.IsSkipped("writs", writID)) then
            local hasPaper = list.byID[writID] ~= nil
            local hasMat = list.byID[order.item] ~= nil
            local owned = ns.OwnsIncompleteWrit and ns.OwnsIncompleteWrit(order, byWrit)
            local ownedMode = OwnedWritPlanMode()
            -- Ignore: leave unfinished owned writs off, even if a shared material is listed.
            -- Default: pair a paper or material already on the list. Do not pull an owned
            -- writ the mode did not pick. Reputation / Profit Force already added owned
            -- writs up to the aim or budget, so do not pull more here.
            local pullOwned = owned and ownedMode ~= "ignore"
                and list.kind ~= "rep" and list.kind ~= "profit"
            if ownedMode == "ignore" and owned then
                -- skip
            elseif (hasPaper or hasMat or pullOwned) and not WritOutcomePresent(list, writID) then
                local row = ns.ScoreWrit and ns.ScoreWrit(order)
                if row and row.writID and not row.skipped then
                    local missing = false
                    if not hasPaper then
                        AddLine(list, writID, 1, order.title, "writ", row.writ or PlanUnit(writID))
                        missing = true
                    end
                    if not hasMat then
                        AddLine(list, order.item, order.count, order.label, "writ delivery", row.unit or PlanUnit(order.item))
                        missing = true
                    end
                    if missing then
                        local writLine = list.byID[writID]
                        if writLine then
                            writLine.outcomes = writLine.outcomes or {}
                            writLine.outcomes[#writLine.outcomes + 1] = AddOutcome(list, {
                                kind = "writ",
                                coin = row.coin or 0,
                                parts = {
                                    { id = writID, count = 1 },
                                    { id = order.item, count = order.count },
                                },
                            })
                        end
                        list.writs = (list.writs or 0) + 1
                        list.repTotal = (list.repTotal or 0) + (row.rep or 0)
                        added = true
                    end
                end
            end
        end
    end
    return added
end

local function FinishSurvey()
    survey.on = false
    if not plan then return end
    ApplyLive(plan)
    -- Budget lists: first scan may stop under the budget. Two more scans can close
    -- the gap, each against the original budget × 1.20, unless the gap is under 10%.
    if plan.budgetFillPending and plan.kind == "profit" and plan.budget and plan.budget > 0 then
        if not survey.budgetCopper or survey.budgetCopper <= 0 then
            survey.budgetCopper = plan.budget
        end
        if not survey.budgetScan or survey.budgetScan < 1 then
            survey.budgetScan = 1
        end
        if not plan.pricedLive and HasAnyLadder() then
            survey.budgetAttempt = false
            SettleBudgetPlan()
        elseif survey.budgetAttempt and HasAnyLadder() then
            survey.budgetAttempt = false
            SettleBudgetPlan()
        end
        plan.liveTotal = SumListed(plan)
        if not plan.scanned and (HasAnyLadder() or (survey.seen or 0) > 0) then
            plan.scanned = true
            if ns.ComputePlanRealNets then ns.ComputePlanRealNets(plan) end
        end
        local scans = survey.budgetScan or 1
        if scans < BUDGET_FILL_SCANS and not BudgetGapStopsFill(plan) then
            local added = AppendProfitFill(plan)
            if added > 0 and Unchecked(plan) > 0 then
                survey.budgetScan = scans + 1
                survey.budgetAttempt = true
                if sheet then sheet:Refresh() end
                return StartSurvey(true)
            end
        end
        plan.budgetFillPending = false
        survey.budgetAttempt = false
    -- First pass picked a scan list. Once listings exist, rebuild so the budget
    -- cap and Real net use those live prices instead of Estimate / saved books.
    elseif plan.fromBuild and not plan.pricedLive and HasAnyLadder() and survey.pass < MAX_PASSES then
        survey.pass = survey.pass + 1
        livePricesOnly = true
        plan = ns.BuildPlan()
        plan.fromBuild = true
        plan.pricedLive = true
        ApplyLive(plan)
        if sheet then sheet:Refresh() end
        if Unchecked(plan) > 0 then return StartSurvey(true) end
        if #Shortages(plan) > 0 and survey.pass < MAX_PASSES then
            return FinishSurvey()
        end
    elseif #Shortages(plan) > 0 and survey.pass < MAX_PASSES then
        -- Quiet rebuild: single-use writs rebuild often; do not announce "rebuilt around".
        local fromBuild = plan.fromBuild
        plan = ns.BuildPlan()
        plan.fromBuild = fromBuild
        plan.pricedLive = true
        ApplyLive(plan)
        if sheet then sheet:Refresh() end
        if Unchecked(plan) > 0 or #Shortages(plan) > 0 then
            survey.pass = survey.pass + 1
            if Unchecked(plan) > 0 then return StartSurvey(true) end
            return FinishSurvey()
        end
    end
    -- Favor: a crate or filling that is missing or short yields to the next crate.
    if FavorFillShort(plan) and survey.pass < MAX_PASSES then
        livePricesOnly = true
        local fromBuild = plan.fromBuild
        survey.pass = survey.pass + 1
        plan = ns.BuildPlan()
        plan.fromBuild = fromBuild
        plan.pricedLive = true
        ApplyLive(plan)
        if sheet then sheet:Refresh() end
        if Unchecked(plan) > 0 then return StartSurvey(true) end
        if FavorFillShort(plan) then return FinishSurvey() end
    end
    plan.scanned = ((survey.seen or 0) > 0) or HasAnyLadder()
    ApplyLive(plan)
    -- Loops are finished. Pair incomplete and owned writs, then score the list again.
    if AddMissingCounterparts(plan) then
        ns.FinishPlan(plan)
        plan.scanned = true
        ApplyLive(plan)
    end
    local live, missing = 0, {}
    for _, line in ipairs(plan.lines) do
        if line.buy > 0 then
            if line.liveTotal then live = live + line.liveTotal end
            if not HasLadder(line.id) then
                missing[#missing + 1] = line.name
            end
        end
    end
    plan.liveTotal, plan.unchecked = live, #missing
    local hasGap = false
    for _, line in ipairs(plan.lines) do
        if line.priceGap then
            hasGap = true
            break
        end
    end
    local parts = {}
    short = Shortages(plan)
    if #short > 0 then parts[#parts + 1] = "|cffff4040still short: " .. table.concat(short, ", ") .. "|r" end
    if #missing > 0 then
        parts[#parts + 1] = "|cffb4b4bcno live AH reply for: " .. table.concat(missing, ", ") .. "|r"
    end
    if #parts == 0 and not hasGap then
        plan.checkNote = "|cff146614Auction check: everything on the list is listed.|r"
    elseif #parts == 0 then
        plan.checkNote = nil
    else
        plan.checkNote = "Auction check: " .. table.concat(parts, "; ")
    end
    if sheet then sheet:Refresh() end
    SearchNext()
end

local SurveyStep

local function HarvestSurvey(itemID)
    local entries = {}
    for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 0 do
        local info = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
        if info and not info.containsOwnerItem and info.unitPrice and (info.quantity or 0) > 0 then
            entries[#entries + 1] = { unit = info.unitPrice, qty = info.quantity }
        end
    end
    if #entries > 0 then return entries end
    local key = C_AuctionHouse.MakeItemKey(itemID)
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(key) or 0 do
        local info = C_AuctionHouse.GetItemSearchResultInfo(key, i)
        if info and info.buyoutAmount and not info.containsOwnerItem then
            local qty = info.quantity or 1
            if qty > 0 then
                entries[#entries + 1] = {
                    unit = info.buyoutAmount / qty,
                    qty = qty,
                    buyout = info.buyoutAmount,
                    whole = true,
                }
            end
        end
    end
    return entries
end

-- forceAdvance: empty result may advance to the next line (timeout / confirmed empty).
-- Without it, an empty harvest is ignored so a later item-results event can still fill
-- the ladder (writ papers are item auctions; commodity-updated often fires first empty).
local function Remember(itemID, entries, forceAdvance)
    if HasLadder(itemID) then return end
    if not entries or #entries == 0 then
        if not forceAdvance then return end
        -- Empty harvest must not lock the item; FinishSurvey can still use the book price.
        survey.token = survey.token + 1
        C_Timer.After(0.05, SurveyStep)
        return
    end
    table.sort(entries, function(a, b) return a.unit < b.unit end)
    local total = 0
    for _, entry in ipairs(entries) do total = total + entry.qty end
    ladders[itemID], stock[itemID] = entries, total
    ApplyLive(plan)
    if sheet then sheet:Refresh() end
    survey.token = survey.token + 1
    C_Timer.After(0.05, SurveyStep)
end

local function SendSurvey()
    survey.waiting = false
    local line = survey.line
    if not line then return end
    C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(line.id), SortPrice(), true)
    local token, itemID = survey.token, line.id
    C_Timer.After(SURVEY_WAIT, function()
        if not (survey.on and survey.token == token and survey.line and survey.line.id == itemID) then return end
        if HasLadder(itemID) then return end
        Remember(itemID, HarvestSurvey(itemID), true)
    end)
end

SurveyStep = function()
    if not (survey.on and plan) then return end
    local line
    repeat
        survey.index = survey.index + 1
        line = survey.queue and survey.queue[survey.index]
    until not line or (not HasLadder(line.id) and not survey.tried[line.id])
    if not line then return FinishSurvey() end
    survey.line = line
    survey.tried[line.id] = true
    survey.token = survey.token + 1
    survey.seen = survey.seen + 1
    if survey.budgetAttempt then
        -- Exact line for the extra budget scans. No header above it.
        Status("Attempting to reach the budget:...")
    else
        PaintStatus(format("Checking the AH %d/%d: %s...", survey.seen, survey.total, line.name))
    end
    if C_AuctionHouse.IsThrottledMessageSystemReady and not C_AuctionHouse.IsThrottledMessageSystemReady() then
        survey.waiting = true
    else
        SendSurvey()
    end
end
survey.step = SurveyStep

function StartSurvey(again)
    if not plan or not C_AuctionHouse then return end
    if not again then
        wipe(ladders)
        wipe(stock)
        NoteLaddersCleared()
        survey.pass, survey.tried, survey.seen = 1, {}, 0
        survey.budgetScan, survey.budgetAttempt, survey.budgetCopper = nil, false, nil
        survey.filledWrits = nil
    end
    survey.queue = {}
    local queued = {}
    local function push(itemID, name)
        if not itemID or queued[itemID] or HasLadder(itemID) or survey.tried[itemID] then return end
        queued[itemID] = true
        survey.queue[#survey.queue + 1] = { id = itemID, name = name or "" }
    end
    for _, line in ipairs(plan.lines) do
        if (line.buy > 0 or line.forRealNet) and not line.priceGap then
            push(line.id, line.name)
        end
    end
    survey.total = #survey.queue
    if survey.total == 0 then return FinishSurvey() end
    survey.on, survey.index, survey.seen = true, 0, 0
    if RefreshBuy then RefreshBuy() end
    SurveyStep()
end

local function SurveyCommodity(itemID)
    if not (survey.on and survey.line) or itemID ~= survey.line.id then return false end
    if HasLadder(itemID) then return true end
    -- Writ papers and other item-auctions often get a commodity-updated with 0 rows
    -- before ITEM_SEARCH_RESULTS_UPDATED. Do not treat that as "none" / advance.
    local nComm = C_AuctionHouse.GetNumCommoditySearchResults and
        (C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 0) or 0
    if nComm == 0 then return true end
    Remember(itemID, HarvestSurvey(itemID), true)
    return true
end

local function SurveyItem(itemKey)
    if not (survey.on and survey.line) then return false end
    if type(itemKey) == "table" and itemKey.itemID and itemKey.itemID ~= survey.line.id then return false end
    local itemID = survey.line.id
    if HasLadder(itemID) then return true end
    Remember(itemID, HarvestSurvey(itemID), true)
    return true
end

local function ConfirmPurchase()
    buy.token = buy.token + 1
    buy.phase = "buying"
    -- Credit only what this line still needs. An item auction's stack size can be 2 or 3
    -- while the purchase (and the plan) is one item; the Buy column would otherwise read 3/1.
    local room = max(0, (buy.line.buy or 0) - (buy.line.bought or 0))
    local add = buy.qty or 0
    if add > room then add = room end
    if add > 0 then
        buy.line.bought = (buy.line.bought or 0) + add
    end
    buy.order = { line = buy.line, name = buy.line.name, qty = buy.qty, total = buy.total, credited = add }
    if buy.auctionID then
        C_AuctionHouse.PlaceBid(buy.auctionID, buy.total)
    else
        C_AuctionHouse.ConfirmCommoditiesPurchase(buy.line.id, buy.qty)
    end
    ns.Say(format("Buying %dx %s for %s.", buy.order.qty, buy.order.name, ns.Coins(buy.order.total)))
    Status(format("Buying %dx %s...", buy.order.qty, buy.order.name))
    Later(BUY_WAIT, "buying", format("|cffff8000No reply about %dx %s. Check your bags before buying more.|r", buy.order.qty, buy.order.name))
    if sheet then sheet:Refresh() end
end

local function AdvanceAutoBuy()
    if not buy.auto then return end
    if buy.phase == "ready" then
        AskCommodity(buy.note)
    elseif buy.phase == "confirm" then
        ConfirmPurchase()
    end
    if RefreshBuy then RefreshBuy() end
end

local function BuyClick()
    local line = Current()
    if not line then return end
    if buy.phase == "idle" then
        SearchLine(line)
    elseif buy.phase == "ready" then
        AskCommodity(buy.note)
    elseif buy.phase == "confirm" then
        ConfirmPurchase()
    end
    if RefreshBuy then RefreshBuy() end
end

local function SkipClick()
    if buy.phase == "buying" then return end
    local line = Current()
    ResetBuy(true)
    if line then
        line.skipped = true
        Status("Skipped " .. line.name .. ".")
    end
    if sheet then sheet:Refresh() end
    SearchNext()
end

local function Bought()
    local order = buy.order
    ResetBuy()
    if sheet then sheet:Refresh() end
    if order then Status(format("Bought %dx %s for %s.", order.qty, order.name, ns.Coins(order.total))) end
end

local function Failed(message)
    local order = buy.order
    if order then
        local back = order.credited
        if back == nil then back = order.qty end
        order.line.bought = max(0, (order.line.bought or 0) - (back or 0))
    end
    ResetBuy()
    Status(message)
    if order then ns.Say(format("|cffff4040Did not buy %dx %s.|r", order.qty, order.name)) end
    if sheet then sheet:Refresh() end
end

local function OnCommodity(itemID)
    if SurveyCommodity(itemID) then return end
    local line = buy.line
    if buy.phase ~= "searching" or not line or itemID ~= line.id then return end
    local want, got, total = buy.qty, 0, 0
    for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 0 do
        local info = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
        if info and not info.containsOwnerItem and info.unitPrice then
            local take = min(want - got, info.quantity or 0)
            got = got + take
            total = total + take * info.unitPrice
            if got >= want then break end
        end
    end
    if got == 0 then
        ResetBuy()
        Status("|cffff4040No " .. line.name .. " for sale. Skip it or try later.|r")
    else
        buy.qty = got
        local price = PriceLine(total, total / got)
        if got < want then
            local only = format("  |cffff8000(only %d for sale)|r", got)
            local breakAt = price:find("\n", 1, true)
            if breakAt then
                price = price:sub(1, breakAt - 1) .. only .. price:sub(breakAt)
            else
                price = price .. only
            end
        end
        buy.note = price
        buy.token = buy.token + 1
        buy.phase = "ready"
        if not PaintStacksBuyStatus(buy.note) then
            Status(buy.note)
        end
        AdvanceAutoBuy()
    end
    if RefreshBuy then RefreshBuy() end
end

local function OnItem(itemKey)
    if SurveyItem(itemKey) then return end
    local line = buy.line
    if buy.phase ~= "searching" or not line then return end
    if type(itemKey) == "table" and itemKey.itemID and itemKey.itemID ~= line.id then return end
    local best
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(buy.key) or 0 do
        local info = C_AuctionHouse.GetItemSearchResultInfo(buy.key, i)
        if info and info.buyoutAmount and not info.containsOwnerItem
            and (not best or info.buyoutAmount < best.buyoutAmount) then
            best = info
        end
    end
    if not best then
        ResetBuy()
        Status("|cffff4040No " .. line.name .. " for sale. Skip it or try later.|r")
    else
        buy.token = buy.token + 1
        buy.auctionID, buy.total, buy.qty, buy.phase = best.auctionID, best.buyoutAmount, best.quantity or 1, "confirm"
        local lowest = format("Lowest %s: %dx for %s.", line.name, buy.qty, ns.Coins(buy.total))
        -- Scan is finished: count sits on the line above Lowest. Hidden while a scan is running.
        -- "AH scan started." or the open-AH line sits above both. Only one of those is active.
        if plan and plan.scanned and not survey.on then
            if not PaintStacksBuyStatus(lowest) then
                PaintStatus(lowest)
            end
        else
            PaintStatus(lowest)
        end
        AdvanceAutoBuy()
    end
    if RefreshBuy then RefreshBuy() end
end

local COLS = {
    { key = "name", title = "Item", width = 190, justify = "LEFT" },
    { key = "why", title = "For", width = 120, justify = "LEFT" },
    { key = "need", title = "Need", width = 44 },
    { key = "have", title = "Have", width = 44 },
    { key = "buy", title = "Buy", width = 52 },
    { key = "est", title = "Estimate", width = 90 },
    { key = "live", title = "Listed", width = 110 },
    { key = "realNet", title = "Real net", width = 100 },
}
local PLAN_ROW_W = 0
for _, col in ipairs(COLS) do PLAN_ROW_W = PLAN_ROW_W + col.width end
local PLAN_NUMBER_CELL = {
    need = true, have = true, buy = true, est = true, live = true, realNet = true,
}

local function MakeCheck(parent, label, x, y, apply)
    local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    box:SetSize(22, 22)
    box:SetPoint("TOPLEFT", x, y)
    local text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", box, "RIGHT", 2, 0)
    text:SetText(label)
    ns.UseQuestFont(text, 11)
    box.label = text
    box:SetScript("OnClick", function(self) apply(self:GetChecked() and true or false) end)
    return box
end

-- Circular radios for mutually exclusive Plan choices (same template as Options sparkle modes).
local function MakeRadio(parent, label, x, y, apply)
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
    ns.UseQuestFont(text, 11)
    box.label = text
    box:SetScript("OnClick", function(self) apply(self:GetChecked() and true or false) end)
    return box
end

local function BuildSheet(parent)
    local BuyReadyWrits
    local panel = CreateFrame("Frame", "CrateClerkPlan", parent)
    panel:SetPoint("TOPLEFT", 12, -32)
    panel:SetPoint("BOTTOMRIGHT", -12, 48)
    panel:EnableMouse(true)
    panel:Hide()

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -4)
    title:SetText("Plan and buy")

    -- Mode radios on line 1 (2.1 look); aim, ignore options, and Build list stay on line 2.
    local PLAN_MODE_Y = -28
    local PLAN_TOOL_Y = -54
    local PLAN_INCLUDE_Y = -80
    local PLAN_HEADER_Y = -106
    local PLAN_LIST_TOP = 124

    local aim = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    aim:SetPoint("TOPLEFT", 16, PLAN_TOOL_Y)
    aim:SetText("Aim for")
    ns.UseQuestFont(aim, 13)
    local edit = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    edit:SetSize(96, 20)
    edit:SetPoint("LEFT", aim, "RIGHT", 10, 0)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(24)
    panel.edit = edit

    local syncing = false
    local function SaveShownAim()
        local kind = ns.db.goalKind or "favor"
        if kind == "profit" then
            local raw = (edit:GetText() or ""):match("^%s*(.-)%s*$") or ""
            if raw ~= "" and ns.ParseMoney then
                local copper = ns.ParseMoney(raw)
                if copper and copper > 0 then ns.db.planBudgetCopper = copper end
            end
        elseif kind == "rep" then
            local goal = tonumber(edit:GetText())
            ns.db.planRepAim = (goal and goal > 0) and goal or nil
        elseif kind == "favor" then
            local goal = tonumber(edit:GetText())
            ns.db.planFavorAim = (goal and goal > 0) and goal or nil
        end
    end
    panel.favor = MakeRadio(panel, "Favor", 0, 0, function(on)
        if on then
            if not syncing then SaveShownAim() end
            ns.db.goalKind = "favor"
        end
        panel:Sync()
    end)
    panel.favor:ClearAllPoints()
    panel.favor:SetPoint("TOPLEFT", 16, PLAN_MODE_Y)
    panel.rep = MakeRadio(panel, "Reputation", 0, 0, function(on)
        if on then
            if not syncing then SaveShownAim() end
            ns.db.goalKind = "rep"
        end
        panel:Sync()
    end)
    panel.rep:ClearAllPoints()
    panel.rep:SetPoint("LEFT", panel.favor.label, "RIGHT", 6, 0)
    panel.profit = MakeRadio(panel, "Profit", 0, 0, function(on)
        if on then
            if not syncing then SaveShownAim() end
            ns.db.goalKind = "profit"
        end
        panel:Sync()
    end)
    panel.profit:ClearAllPoints()
    panel.profit:SetPoint("LEFT", panel.rep.label, "RIGHT", 6, 0)
    panel.owned = MakeRadio(panel, "Owned writs", 0, 0, function(on)
        if on then
            if not syncing then SaveShownAim() end
            ns.db.goalKind = "owned"
        end
        panel:Sync()
    end)
    panel.owned:ClearAllPoints()
    panel.owned:SetPoint("LEFT", panel.profit.label, "RIGHT", 6, 0)
    panel.owned:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Owned writs", 1, 0.82, 0)
        GameTooltip:AddLine("Show materials for each unfinished Craftsman's Writ item in your bags (one hand-in per title). Finished writs are skipped. Then use Proceed/Buy (or Search all in TSM).", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    panel.owned:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    local build = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    build:SetSize(90, 22)
    build:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
    build:SetPoint("TOP", aim, "TOP", 0, 1)
    build:SetText("Build list")
    build:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Build list", 1, 0.82, 0)
        GameTooltip:AddLine("Build a Favor, reputation, Profit, or Owned writs shopping list, then refresh live AH prices when the AH is open.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    build:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    local function ApplyIgnore(flag, on)
        ns.db[flag] = on
        if plan then
            ns.FinishPlan(plan)
            panel:Refresh()
        end
    end

    panel.ignore = MakeCheck(panel, "Ignore bags", 0, 0, function(on) ApplyIgnore("planIgnoreBags", on) end)
    panel.ignore:ClearAllPoints()
    panel.ignore:SetPoint("LEFT", edit, "RIGHT", 12, 0)
    panel.ignoreBank = MakeCheck(panel, "Ignore bank", 0, 0, function(on) ApplyIgnore("planIgnoreBank", on) end)
    panel.ignoreBank:ClearAllPoints()
    panel.ignoreBank:SetPoint("LEFT", panel.ignore.label, "RIGHT", 10, 0)
    panel.restock = MakeCheck(panel, "Restock", 0, 0, function(on)
        ns.db.planRestock = on
        if RefreshBuy then RefreshBuy() end
    end)
    panel.restock:ClearAllPoints()
    panel.restock:SetPoint("LEFT", panel.ignoreBank.label, "RIGHT", 10, 0)
    panel.restock:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Restock / move from bank", 1, 0.82, 0)
        GameTooltip:AddLine("When checked, Search all in TSM includes remaining quantities so TSM can restock: move matching items from your bank (and guild bank if TSM can) into bags, then buy only what is still missing.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    panel.restock:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    local function RebuildOwnedWritPlan()
        if not plan then return end
        local kind = plan.kind
        if kind ~= "rep" and kind ~= "profit" then return end
        local fromBuild = plan.fromBuild
        local scanned = plan.scanned
        local pricedLive = plan.pricedLive
        local pending = plan.budgetFillPending
        local budget = plan.budget
        plan = ns.BuildPlan()
        plan.fromBuild = fromBuild
        plan.pricedLive = pricedLive
        plan.budgetFillPending = pending
        if budget then plan.budget = budget end
        plan.scanned = scanned
        if scanned then
            ApplyLive(plan)
            if AddMissingCounterparts(plan) then
                ns.FinishPlan(plan)
                plan.scanned = true
                ApplyLive(plan)
            end
        end
        panel:Refresh()
    end

    local function KeepIncludeWritsOn()
        if ns.db.planForceOwnedWrits or ns.db.planIgnoreOwnedWrits then
            ns.db.planWrits = true
            if panel.writs then panel.writs:SetChecked(true) end
        end
    end

    panel.forceOwned = MakeCheck(panel, "Force owned writs", 0, 0, function(on)
        ns.db.planForceOwnedWrits = on
        if on then
            ns.db.planIgnoreOwnedWrits = false
            panel.ignoreOwned:SetChecked(false)
        end
        KeepIncludeWritsOn()
        RebuildOwnedWritPlan()
    end)
    panel.forceOwned:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Force owned writs", 1, 0.82, 0)
        GameTooltip:AddLine("Prefer unfinished writs you already own until the aim is reached. Stop adding owned writs once that aim is satisfied.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    panel.forceOwned:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    panel.ignoreOwned = MakeCheck(panel, "Ignore owned writs", 0, 0, function(on)
        ns.db.planIgnoreOwnedWrits = on
        if on then
            ns.db.planForceOwnedWrits = false
            panel.forceOwned:SetChecked(false)
        end
        KeepIncludeWritsOn()
        RebuildOwnedWritPlan()
    end)
    panel.ignoreOwned:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Ignore owned writs", 1, 0.82, 0)
        GameTooltip:AddLine("Leave unfinished writs you already own off this list, and fill the aim or budget without them.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    panel.ignoreOwned:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    panel.writs = MakeCheck(panel, "Include writs", 16, PLAN_INCLUDE_Y, function(on)
        if not on and (ns.db.planForceOwnedWrits or ns.db.planIgnoreOwnedWrits) then
            ns.db.planWrits = true
            panel.writs:SetChecked(true)
            return
        end
        ns.db.planWrits = on
    end)
    panel.receipts = MakeCheck(panel, "Include receipts", 140, PLAN_INCLUDE_Y, function(on) ns.db.planReceipts = on end)
    panel.balance = MakeCheck(panel, "Count Favor on hand", 300, PLAN_INCLUDE_Y, function(on) ns.db.planBalance = on end)
    -- aim label kept for Sync show/hide with the goal edit when Everything profitable is on.
    panel.aim = aim

    -- +dupes removed: writs are one-time; each unfinished title is counted once.
    panel.dupes = nil

    local x = 16
    for _, col in ipairs(COLS) do
        local font = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        font:SetPoint("TOPLEFT", x, PLAN_HEADER_Y)
        font:SetWidth(col.width - 6)
        font:SetJustifyH(col.justify or "RIGHT")
        font:SetText(col.title)
        font:SetTextColor(1, 0.82, 0)
        x = x + col.width
    end
    -- Holder keeps the scrollbar inside the plan panel (not past the window edge).
    local PLAN_SCROLL_W = 20
    local function MakePlanScroll(name, parent)
        local hold = CreateFrame("Frame", nil, parent)
        local scroll = CreateFrame("ScrollFrame", name, hold)
        scroll:SetPoint("TOPLEFT", 0, 0)
        scroll:SetPoint("BOTTOMRIGHT", -PLAN_SCROLL_W, 0)
        if scroll.SetClipsChildren then scroll:SetClipsChildren(true) end
        local bar = CreateFrame("Slider", name .. "Bar", hold, "UIPanelScrollBarTemplate")
        bar:ClearAllPoints()
        bar:SetPoint("TOPRIGHT", hold, "TOPRIGHT", 0, -16)
        bar:SetPoint("BOTTOMRIGHT", hold, "BOTTOMRIGHT", 0, 16)
        bar:SetMinMaxValues(0, 0)
        bar:SetValueStep(PLAN_ROW_H)
        bar:SetValue(0)
        bar:Hide()
        local function RowScroll(value, maxScroll)
            value = value or 0
            maxScroll = maxScroll or 0
            local stepped = floor(value / PLAN_ROW_H + 0.5) * PLAN_ROW_H
            if stepped < 0 then stepped = 0 end
            if stepped > maxScroll then stepped = maxScroll end
            return stepped
        end
        bar:SetScript("OnValueChanged", function(self, value)
            local _, maxScroll = self:GetMinMaxValues()
            local stepped = RowScroll(value, maxScroll)
            if abs((value or 0) - stepped) > 0.5 then
                self:SetValue(stepped)
                return
            end
            scroll:SetVerticalScroll(stepped)
        end)
        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", function(self, delta)
            local _, maxScroll = bar:GetMinMaxValues()
            bar:SetValue(RowScroll((bar:GetValue() or 0) - delta * PLAN_ROW_H, maxScroll or 0))
        end)
        local function SyncBar()
            local range = max(scroll:GetVerticalScrollRange() or 0, 0)
            bar:SetMinMaxValues(0, range)
            if range <= 0 then
                bar:SetValue(0)
                scroll:SetVerticalScroll(0)
                bar:Hide()
            else
                bar:SetValue(min(bar:GetValue() or 0, range))
                bar:Show()
            end
        end
        scroll:HookScript("OnScrollRangeChanged", SyncBar)
        scroll:HookScript("OnVerticalScroll", function(_, offset)
            local cur = bar:GetValue() or 0
            if abs(cur - (offset or 0)) > 0.5 then bar:SetValue(offset or 0) end
        end)
        bar:Hide()
        scroll.scrollBar, scroll.SyncBar = bar, SyncBar
        hold.scroll, hold.scrollBar = scroll, bar
        return hold, scroll
    end

    local listHold, scroll = MakePlanScroll("CrateClerkPlanListScroll", panel)
    listHold:SetPoint("TOPLEFT", 16, -PLAN_LIST_TOP)
    -- Bottom is moved in LayoutStatus so the list ends on a whole row, just above the button row.
    listHold:SetPoint("BOTTOMRIGHT", -14, 40)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(PLAN_ROW_W, 1)
    scroll:SetScrollChild(content)
    panel.listScroll, panel.listHold = scroll, listHold
    panel.rows = {}
    local function AddPlanRow()
        local i = #panel.rows + 1
        local row = CreateFrame("Button", nil, content)
        row:SetSize(PLAN_ROW_W, PLAN_ROW_H)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * PLAN_ROW_H)
        row:RegisterForClicks("LeftButtonUp")
        -- Bank-only writ wash sits under the gold buy highlight.
        local bankTint = row:CreateTexture(nil, "BACKGROUND", nil, 0)
        bankTint:SetAllPoints()
        local purple = EPIC_PURPLE_COLOR
        if purple and purple.GetRGB then
            local r, g, b = purple:GetRGB()
            bankTint:SetColorTexture(r, g, b, 0.35)
        else
            bankTint:SetColorTexture(0.64, 0.21, 0.93, 0.35)
        end
        bankTint:Hide()
        row.bankTint = bankTint
        local tint = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        tint:SetAllPoints()
        tint:SetColorTexture(0.910, 0.816, 0.282, 0.35)
        tint:Hide()
        row.tint = tint
        row.cells = {}
        local cx = 0
        for _, col in ipairs(COLS) do
            local font = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            font:SetPoint("LEFT", cx + 2, 0)
            font:SetWidth(col.width - 6)
            font:SetJustifyH(col.justify or "RIGHT")
            font:SetWordWrap(false)
            if PLAN_NUMBER_CELL[col.key] and NumberFontNormalRight then
                font:SetFontObject(NumberFontNormalRight)
            else
                ns.UseQuestFont(font, 12)
            end
            row.cells[col.key] = font
            cx = cx + col.width
        end
        row:SetScript("OnEnter", function(self)
            local line = self.line
            if not line or not line.id then return end
            -- Same item tooltip as bags and other item hovers, including CrateClerk lines.
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if GameTooltip.SetItemByID then
                GameTooltip:SetItemByID(line.id)
            else
                local link = ns.ItemLink and ns.ItemLink(line.id, line.name)
                if link and GameTooltip.SetHyperlink then
                    GameTooltip:SetHyperlink(link)
                else
                    GameTooltip:AddLine(line.name or "", 1, 1, 1)
                    GameTooltip:Show()
                end
            end
        end)
        row:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        row:SetScript("OnClick", function(self)
            if not self.line or not self.line.id then return end
            if IsShiftKeyDown() and not IsControlKeyDown() and not IsAltKeyDown() then
                if ns.PriceBook() == "TSM" then
                    if ns.ChatEditFocused and ns.ChatEditFocused() then
                        ns.LinkItemInChat(self.line.id, self.line.name)
                    else
                        local label = ns.ItemLabel(self.line.id, self.line.name)
                        if label and not tostring(label):match("^item:") then
                            ns.RunShopping({ label })
                        end
                    end
                else
                    ns.InsertItemLink(self.line.id, self.line.name)
                end
            end
        end)
        row:Hide()
        panel.rows[i] = row
    end
    for _ = 1, 30 do AddPlanRow() end
    panel.content = content
    -- Totals share the top of the Get from bank row. The version line stays below this band.
    local foot = CreateFrame("Frame", nil, panel)
    foot:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 16, 34)
    foot:SetHeight(1)
    if foot.SetClipsChildren then foot:SetClipsChildren(false) end
    foot:Hide()
    panel.footer = foot
    -- Real net sits above Estimate. One point larger than that line; same face.
    panel.net = foot:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.net:SetJustifyH("LEFT")
    panel.net:SetJustifyV("TOP")
    ns.UseQuestFont(panel.net, 13)
    panel.total = foot:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.total:SetJustifyH("LEFT")
    panel.total:SetJustifyV("TOP")
    ns.UseQuestFont(panel.total, 12)
    panel.status = foot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.status:SetJustifyH("LEFT")
    panel.status:SetJustifyV("TOP")
    ns.UseQuestFont(panel.status, 11)
    -- Two extra pixels between every line in this block, including wrapped status lines.
    if panel.net.SetSpacing then panel.net:SetSpacing(2) end
    if panel.total.SetSpacing then panel.total:SetSpacing(2) end
    if panel.status.SetSpacing then panel.status:SetSpacing(2) end
    if panel.net.SetWordWrap then panel.net:SetWordWrap(true) end
    if panel.total.SetWordWrap then panel.total:SetWordWrap(true) end
    if panel.status.SetWordWrap then panel.status:SetWordWrap(true) end
    if panel.status.SetNonSpaceWrap then panel.status:SetNonSpaceWrap(true) end
    local skip = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    skip:SetSize(64, 22)
    skip:SetPoint("BOTTOMRIGHT", -12, 12)
    skip:SetText("Skip")
    skip:SetScript("OnClick", function() Guard(SkipClick) end)
    local buyButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    buyButton:SetSize(140, 22)
    buyButton:SetPoint("RIGHT", skip, "LEFT", -6, 0)
    buyButton:SetScript("OnClick", function() Guard(BuyClick) end)
    local bankButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    bankButton:SetSize(110, 22)
    bankButton:SetPoint("RIGHT", buyButton, "LEFT", -6, 0)
    bankButton:SetText("Get from bank")
    bankButton:Disable()
    bankButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if not BankIsOpen() then
            GameTooltip:AddLine("Open your bank to withdraw items", 1, 1, 1, true)
        elseif PlanBankNeed() <= 0 then
            GameTooltip:AddLine("No plan materials need withdrawing from the bank.", 1, 1, 1, true)
        else
            GameTooltip:AddLine("Move required plan materials from bank to bags.", 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    bankButton:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    bankButton:SetScript("OnClick", function()
        local ok, err = pcall(StartWithdraw)
        if not ok then
            ClearHeld()
            if withdraw.on then pcall(FinishWithdraw, "api") end
            SetStatus("|cffff4040Bank withdraw failed.|r")
            if ns.Say then ns.Say("|cffff4040Bank withdraw failed:|r " .. tostring(err)) end
        end
    end)
    panel.buyButton, panel.skip, panel.bankButton = buyButton, skip, bankButton

    -- Totals sit left of Get from bank. The block grows upward, by whole list rows,
    -- until every totals line and status line fits above the version line.
    function panel:LayoutStatus()
        local block = self.footer
        local net, total, status = self.net, self.total, self.status
        local bank = self.bankButton
        if not (block and net and total and status) then return end
        local buttonTop = 12 + 22
        local panelBottom = self:GetBottom()
        local bankTop = bank and bank:GetTop()
        if panelBottom and bankTop then
            buttonTop = bankTop - panelBottom
        end
        local width
        local panelLeft = self:GetLeft()
        local limitLeft = bank and bank:GetLeft()
        local use = ns.useButton
        if use and use:IsShown() and use:GetLeft() then
            local useLeft = use:GetLeft()
            if useLeft and (not limitLeft or useLeft < limitLeft) then
                limitLeft = useLeft
            end
        end
        if panelLeft and limitLeft and limitLeft > panelLeft + 40 then
            width = limitLeft - panelLeft - 16 - 8
        end
        if not width or width < 80 then
            local panelWidth = self:GetWidth()
            if panelWidth and panelWidth > 400 then
                -- 8px gap + bank 110 + 6 + buy 140 + 6 + skip 64 + 12 margin.
                width = panelWidth - 16 - 346
            end
        end
        if not width or width < 40 then width = 400 end
        block:SetWidth(width)
        net:SetWidth(width)
        total:SetWidth(width)
        status:SetWidth(width)
        -- One path for Favor, Reputation, Profit, and Owned writs. Height is the
        -- text, not the stretched frame (that reading lifted the block off the buttons).
        local function blockH(fs, linePx)
            local text = fs:GetText()
            if not text or text == "" then return 0 end
            local lines = 1
            for _ in tostring(text):gmatch("\n") do lines = lines + 1 end
            if fs.GetNumLines then
                local n = fs:GetNumLines()
                if type(n) == "number" and n > lines then lines = n end
            end
            local fromLines = lines * linePx + (lines - 1) * 2
            local measured = fs:GetStringHeight() or 0
            -- Accept a real wrap. Reject a height that is the old stretched footer frame.
            if measured > 4 and measured <= fromLines + linePx * 2 then return measured end
            return fromLines
        end
        local netH = blockH(net, 17)
        local totalH = blockH(total, 16)
        local statusH = blockH(status, 14)
        -- Real net to Estimate is 6px (2, then 4 more). Status stays 4px under Estimate.
        -- Wrapped status lines keep the 2px SetSpacing. Empty lines do not keep a gap.
        local y = 0
        local function place(fs, h, gapBefore)
            fs:ClearAllPoints()
            if h > 0 and y > 0 then y = y + gapBefore end
            fs:SetPoint("TOPLEFT", block, "TOPLEFT", 0, -y)
            fs:SetPoint("TOPRIGHT", block, "TOPRIGHT", 0, -y)
            if h > 0 then y = y + h end
        end
        place(net, netH, 0)
        place(total, totalH, 6)
        place(status, statusH, 4)
        local contentH = y
        if contentH < 1 then contentH = 1 end
        local version = parent.version
        local below = 0
        if version and version:GetTop() and panelBottom then
            below = panelBottom - (version:GetTop() + 6)
        end
        if below < 0 then below = 0 end
        -- At least the button row. Taller text moves the top up so nothing is cut off.
        local bandTop = buttonTop
        if contentH > buttonTop + below then
            bandTop = contentH - below
        end
        block:ClearAllPoints()
        block:SetHeight(contentH)
        block:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 16, bandTop)
        local listTop = PLAN_LIST_TOP
        local panelH = self:GetHeight() or 0
        local minRows = 3
        local minBottom = bandTop + 4
        if listHold and panelH > listTop + PLAN_ROW_H then
            local maxRows = floor((panelH - listTop - 4) / PLAN_ROW_H)
            if maxRows < 1 then maxRows = 1 end
            local rowsForText = floor((panelH - listTop - minBottom) / PLAN_ROW_H)
            if rowsForText < minRows then rowsForText = minRows end
            if rowsForText > maxRows then rowsForText = maxRows end
            local bottom = panelH - listTop - rowsForText * PLAN_ROW_H
            if bottom < 40 then bottom = 40 end
            listHold:SetPoint("BOTTOMRIGHT", -14, bottom)
        end
    end
    panel:HookScript("OnSizeChanged", function(self) self:LayoutStatus() end)

    function RefreshBankButton()
        local btn = panel.bankButton
        if not btn then return end
        bankOpen = BankIsOpen()
        if withdraw.on then
            btn:Disable()
        elseif bankOpen and PlanBankNeed() > 0 then
            btn:Enable()
        else
            btn:Disable()
        end
    end

    function panel:Sync()
        if syncing then return end
        syncing = true
        local ok, err = pcall(function()
        local db = ns.db
        if not db then return end
        local book = ns.PriceBook()
        local kind = db.goalKind or "favor"
        if kind ~= "favor" and kind ~= "rep" and kind ~= "profit" and kind ~= "owned" then kind = "favor" end
        self.favor:SetChecked(kind == "favor")
        self.rep:SetChecked(kind == "rep")
        self.profit:SetChecked(kind == "profit")
        self.owned:SetChecked(kind == "owned")
        local rep = kind == "rep"
        local profit = kind == "profit"
        local owned = kind == "owned"
        self.writs:SetShown(rep)
        self.receipts:SetShown(rep)
        self.balance:SetShown(rep)
        if owned then
            self.aim:Hide()
            self.edit:Hide()
        else
            self.aim:Show()
            self.edit:Show()
        end
        if profit then
            self.aim:SetText("Budget:")
            self.edit:SetNumeric(false)
            local copper = tonumber(db.planBudgetCopper)
            self.edit:SetText((copper and copper > 0 and ns.FormatMoneyInput) and ns.FormatMoneyInput(copper) or "")
        else
            -- Favor and Reputation each keep their own aim. A mode with none stays blank.
            self.aim:SetText("Aim for")
            local aim = kind == "rep" and tonumber(db.planRepAim) or tonumber(db.planFavorAim)
            local goalText = (aim and aim > 0) and tostring(aim) or ""
            self.edit:SetNumeric(false)
            self.edit:SetText(goalText)
            self.edit:SetNumeric(true)
            if self.edit:GetText() ~= goalText then
                self.edit:SetText(goalText)
            end
        end
        if db.planForceOwnedWrits or db.planIgnoreOwnedWrits then
            db.planWrits = true
        end
        self.writs:SetChecked(db.planWrits)
        -- planWritDupes kept in SavedVariables for compatibility but unused (one-time writs).
        self.receipts:SetChecked(db.planReceipts)
        self.balance:SetChecked(db.planBalance)
        self.ignore:SetChecked(db.planIgnoreBags)
        self.ignoreBank:SetChecked(db.planIgnoreBank)
        self.restock:SetChecked(db.planRestock)
        self.restock:SetShown(book == "TSM")
        if db.planForceOwnedWrits and db.planIgnoreOwnedWrits then
            db.planIgnoreOwnedWrits = false
        end
        local showOwnedOpts = rep or profit
        self.forceOwned:SetShown(showOwnedOpts)
        self.ignoreOwned:SetShown(showOwnedOpts)
        self.forceOwned:SetChecked(db.planForceOwnedWrits)
        self.ignoreOwned:SetChecked(db.planIgnoreOwnedWrits)
        if showOwnedOpts then
            -- Next line: in front of Include writs in Reputation; alone in Profit.
            self.forceOwned:ClearAllPoints()
            self.forceOwned:SetPoint("TOPLEFT", 16, PLAN_INCLUDE_Y)
            self.ignoreOwned:ClearAllPoints()
            self.ignoreOwned:SetPoint("LEFT", self.forceOwned.label, "RIGHT", 10, 0)
        end
        if rep then
            self.writs:ClearAllPoints()
            self.writs:SetPoint("LEFT", self.ignoreOwned.label, "RIGHT", 10, 0)
            self.receipts:ClearAllPoints()
            self.receipts:SetPoint("LEFT", self.writs.label, "RIGHT", 10, 0)
            self.balance:ClearAllPoints()
            self.balance:SetPoint("LEFT", self.receipts.label, "RIGHT", 10, 0)
        end
        if book == "TSM" then
            buyButton:SetText("Search all in TSM")
        else
            buyButton:SetText("Proceed")
        end
        RefreshBuy()
        end)
        if not ok and ns.Say then ns.Say("|cffff4040Plan sync error:|r " .. tostring(err)) end
        syncing = false
    end

    function panel:ClearList()
        ResetBuy(true)
        survey.on = false
        survey.token = survey.token + 1
        wipe(stock)
        wipe(ladders)
        NoteLaddersCleared()
        survey.budgetScan, survey.budgetAttempt, survey.budgetCopper = nil, false, nil
        survey.filledWrits = nil
        plan = nil
        statusScanStarted = false
        statusAhOpen = false
        statusTail = ""
        Status("")
        self:Refresh()
    end

    local function PricePlanList()
        if ns.AuctionHouseOpen and ns.AuctionHouseOpen() then
            StartSurvey()
        else
            -- AH is closed: do not fill Real net or Listed now from saved prices.
            -- The scan starts on its own when the AH opens; this line sits above items-to-buy and Lowest.
            plan.scanned = false
            statusAhOpen = true
            PaintStatus()
            panel:Refresh()
        end
    end

    function panel:Make()
        statusScanStarted = false
        statusAhOpen = false
        statusTail = ""
        if ns.db.goalKind == "owned" then
            BuyReadyWrits()
            return
        end
        if ns.db.goalKind == "profit" then
            local raw = (edit:GetText() or ""):match("^%s*(.-)%s*$") or ""
            if raw == "" then
                ns.db.planBudgetCopper = nil
            else
                local copper = ns.ParseMoney and ns.ParseMoney(raw)
                if copper == nil then
                    Status("|cffff4040Budget examples: 5g, 5g 30s, 30s, 12c — or leave empty for no limit.|r")
                    return
                end
                ns.db.planBudgetCopper = copper
                edit:SetText(ns.FormatMoneyInput(copper))
            end
        else
            local goal = tonumber(edit:GetText())
            if not goal or goal <= 0 then
                Status("|cffff4040Type how much Favor or reputation you want.|r")
                return
            end
            if ns.db.goalKind == "rep" then
                ns.db.planRepAim = goal
            else
                ns.db.planFavorAim = goal
            end
        end
        ResetBuy(true)
        survey.on = false
        survey.token = survey.token + 1
        wipe(stock)
        wipe(ladders)
        NoteLaddersCleared()
        plan = ns.BuildPlan()
        plan.fromBuild = true
        if ns.db.goalKind == "profit" and plan.warnings then
            for _, warning in ipairs(plan.warnings) do
                if warning == "No profitable writs" then
                    Status("|cffff4040No profitable writs|r")
                    self:Refresh()
                    return
                end
            end
        end
        if plan.kind == "profit" and plan.budget and plan.budget > 0 then
            plan.budgetFillPending = true
        end
        if not PaintStacksBuyStatus() then
            PaintStatus("")
        end
        self:Refresh()
        PricePlanList()
    end

    -- Writ paper on Plan, not the delivery material.
    local function PlanLineIsWrit(line)
        if not line or not line.id then return false end
        if ns.writByItemID and ns.writByItemID[line.id] then return true end
        for _, why in ipairs(line.purposes or {}) do
            if why == "writ" then return true end
        end
        return false
    end

    -- Bank walk is empty while the banker is closed, same as Plan Have.
    local function PlanWritInBankOnly(line)
        if not PlanLineIsWrit(line) or not ns.CountStock then return false end
        local bags, bank = ns.CountStock(line.id, true)
        return (bags or 0) <= 0 and (bank or 0) > 0
    end

    local function PaintBankWritTint(row, line, buyLit)
        if not row.bankTint then return end
        if line and not buyLit and PlanWritInBankOnly(line) then
            row.bankTint:Show()
        else
            row.bankTint:Hide()
        end
    end

    function panel:PaintBuyHighlight()
        local active = (buy.phase ~= "idle" and buy.line) or nil
        local lines = plan and plan.lines or {}
        for i, row in ipairs(self.rows) do
            local line = lines[i]
            local buyLit = line and active and line == active
            if buyLit then
                row.tint:Show()
            else
                row.tint:Hide()
            end
            PaintBankWritTint(row, line, buyLit)
        end
    end

    function panel:Refresh()
        local lines = plan and plan.lines or {}
        while #self.rows < #lines do AddPlanRow() end
        local usedBank = false
        for i, row in ipairs(self.rows) do
            local line = lines[i]
            if line then
                row.line = line
                local fromBank = line.fromBank or 0
                local done = not line.priceGap and (line.buy <= 0 or line.bought >= line.buy)
                local color = line.skipped and "|cffb4b4bc" or (done and "|cff6dff9a") or "|cfffff6e0"
                line.name = ns.ItemLabel(line.id, line.name) or line.name
                row.cells.name:SetText(color .. line.name .. "|r")
                row.cells.why:SetText(table.concat(line.purposes, ", "))
                row.cells.need:SetText(line.need)
                local bags = line.have or 0
                local bank = line.bank or 0
                if fromBank > 0 and bank > 0 then
                    if bags > 0 then
                        row.cells.have:SetText(format("%d+%d*", bags, bank))
                    else
                        row.cells.have:SetText(format("%d*", bank))
                    end
                    usedBank = true
                else
                    row.cells.have:SetText(bags > 0 and bags or DIM)
                end
                -- Buy / Estimate / Listed / Real net: bank-covered → note; bags-covered → blank; else prices.
                local buyW, estW, liveW, netW = COLS[5].width, COLS[6].width, COLS[7].width, COLS[8].width
                local function RealNetText(owner)
                    local bag = owner and owner.outcomes
                    if not bag or #bag == 0 then return "" end
                    if not plan.scanned then return "|cff808080—|r" end
                    local sum, ok = 0, true
                    for _, outcome in ipairs(bag) do
                        if outcome.realNet == nil then
                            ok = false
                            break
                        end
                        sum = sum + outcome.realNet
                    end
                    if not ok then return "|cff808080no prices|r" end
                    return ns.Coins(sum, nil, true)
                end
                local function GapText(owner)
                    local word = owner.gap == "excluded" and "Excluded" or "Not found"
                    return "|cffb4b4bc" .. word .. "|r"
                end
                if line.priceGap then
                    -- Estimate and Listed: missing auction price, or the priced side of that writ.
                    row.cells.buy:SetWidth(buyW - 6)
                    row.cells.buy:SetJustifyH("RIGHT")
                    row.cells.buy:SetText("")
                    local word = GapText(line)
                    row.cells.est:SetText(word)
                    row.cells.live:SetText(word)
                    row.cells.realNet:SetText("")
                elseif line.buy <= 0 and fromBank > 0 then
                    -- One label centered across Buy + Estimate + Listed + Real net.
                    row.cells.buy:SetWidth(buyW + estW + liveW + netW - 6)
                    row.cells.buy:SetJustifyH("CENTER")
                    row.cells.buy:SetText("|cffc4a15aGet items from the bank|r")
                    row.cells.est:SetText("")
                    row.cells.live:SetText("")
                    row.cells.realNet:SetText("")
                else
                    row.cells.buy:SetWidth(buyW - 6)
                    row.cells.buy:SetJustifyH("RIGHT")
                    if line.buy > 0 then
                        row.cells.buy:SetText(line.bought > 0 and (line.bought .. "/" .. line.buy) or line.buy)
                        row.cells.est:SetText(ns.Coins(line.est))
                        local live = DIM
                        if line.liveTotal and line.liveAvail and line.liveAvail > 0 then
                            if line.liveAvail < line.buy then
                                live = format("|cffff8000only %d|r  %s", line.liveAvail, ns.Coins(line.liveTotal))
                            else
                                live = ns.Coins(line.liveTotal)
                            end
                        elseif line.liveAvail == 0 then
                            live = "|cffff4040none|r"
                        elseif plan.scanned or survey.on or HasLadder(line.id) then
                            live = "|cffb4b4bc?|r"
                        end
                        row.cells.live:SetText(live)
                        row.cells.realNet:SetText(RealNetText(line))
                    else
                        -- Need already covered in bags: shopping cols blank; Real net still on outcome owner.
                        row.cells.buy:SetText("")
                        row.cells.est:SetText("")
                        row.cells.live:SetText("")
                        row.cells.realNet:SetText(RealNetText(line))
                    end
                end
                row:Show()
            else
                row.line = nil
                row.tint:Hide()
                if row.bankTint then row.bankTint:Hide() end
                row:Hide()
            end
        end
        self:PaintBuyHighlight()
        self.content:SetHeight(max(#lines * PLAN_ROW_H, 1))
        if not plan then
            self.net:SetText("")
            self.total:SetText("")
            if ns.frame and ns.frame.bankNote then ns.frame.bankNote:Hide() end
        else
            local head = format("Estimate: %s", ns.Coins(plan.total))
            if plan.scanned then
                head = head .. format("    Listed now: %s", ns.Coins(plan.liveTotal))
            end
            if (plan.repTotal or 0) > 0 then
                local repText = ns.Grouped and ns.Grouped(plan.repTotal) or tostring(plan.repTotal)
                head = head .. format("    Rep: +%s", repText)
            end
            local netLine
            local ahOpen = ns.AuctionHouseOpen and ns.AuctionHouseOpen()
            if plan.scanned and ahOpen and plan.realNetTotal ~= nil then
                local net = plan.realNetTotal
                local label = net < 0 and "Real net loss:" or "Real net profit:"
                netLine = label .. " " .. ns.Coins(net, nil, true) .. RoISuffix(net, plan.realNetCost)
            elseif plan.scanned and ahOpen then
                netLine = "Real net profit: |cff808080no prices|r"
            else
                local net, cost = EstimateNet(plan)
                if net == nil then
                    netLine = "Estimate net profit: |cff808080—|r"
                else
                    local label = net < 0 and "Estimate net loss:" or "Estimate net profit:"
                    netLine = label .. " " .. ns.Coins(net, nil, true) .. RoISuffix(net, cost)
                end
            end
            self.net:SetText(netLine)
            self.total:SetText(head)
            if ns.frame and ns.frame.bankNote then ns.frame.bankNote:SetShown(usedBank) end
        end
        if self.listScroll and self.listScroll.SyncBar then self.listScroll:SyncBar() end
        RefreshBuy()
        self:LayoutStatus()
        if ns.db.debug and ns.Say then
            local scroll = self.listScroll
            local h = scroll and scroll:GetHeight() or 0
            ns.Say(string.format("Plan refresh: %d line(s), scroll height %.0f", #lines, h))
        end
    end

    function RefreshBuy()
        local book = ns.PriceBook()
        if book == "TSM" then
            if survey.on then
                buyButton:SetText("Checking...")
                buyButton:Disable()
            else
                buyButton:SetText("Search all in TSM")
                if plan and #(ns.PlanShoppingList(plan)) > 0 then buyButton:Enable() else buyButton:Disable() end
            end
            skip:Disable()
            if sheet then sheet:PaintBuyHighlight() end
            RefreshBankButton()
            return
        end
        local line = Current()
        if not plan then
            buyButton:SetText("Proceed")
            buyButton:Disable()
            skip:Disable()
        elseif survey.on then
            buyButton:SetText("Checking...")
            buyButton:Disable()
            skip:Disable()
        elseif not line then
            buyButton:SetText("All bought")
            buyButton:Disable()
            skip:Disable()
        elseif not ns.AuctionHouseOpen() then
            buyButton:SetText("Open AH to buy")
            buyButton:Disable()
            skip:Disable()
        elseif buy.phase == "idle" then
            buyButton:SetText("Proceed")
            buyButton:Enable()
            skip:Enable()
        else
            buyButton:SetText("Buy")
            buyButton:Enable()
            skip:Enable()
        end
        if sheet then sheet:PaintBuyHighlight() end
        RefreshBankButton()
    end

    function BuyReadyWrits()
        -- Owned unfinished writs only; each title once. Same CommitWrit outcomes as Build list
        -- so Real net (coin − writ − mats via PlanUnit / RealNetPriceOf) is computed.
        local list = OwnedWritList()
        if #list.lines == 0 then
            Status("No unfinished writ items in your bags to buy materials for.")
            return
        end
        ResetBuy(true)
        survey.on = false
        survey.token = survey.token + 1
        wipe(stock)
        wipe(ladders)
        NoteLaddersCleared()
        plan = ns.FinishPlan(list)
        panel:Refresh()
        local buying, banking, gaps = 0, 0, 0
        for _, line in ipairs(plan.lines) do
            if line.priceGap then gaps = gaps + 1 end
            if line.buy > 0 then buying = buying + 1 end
            if (line.fromBank or 0) > 0 then banking = banking + 1 end
        end
        if buying == 0 and banking == 0 then
            if gaps > 0 then
                Status("Unpriced writs are left out of the totals.")
            else
                Status("Writ materials already in bags.")
            end
        elseif buying == 0 then
            Status(format("Get materials from bank (%d item(s)).", banking))
        else
            Status(format("Writ materials listed: %d to buy%s. Use Buy when ready.", buying,
                banking > 0 and (", " .. banking .. " from bank") or ""))
        end
        PricePlanList()
    end

    build:SetScript("OnClick", function() Guard(function() panel:Make() end) end)
    edit:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        Guard(function() panel:Make() end)
    end)
    buyButton:SetScript("OnClick", function()
        Guard(function()
            if ns.PriceBook() == "TSM" then
                if plan then ns.RunShopping(ns.PlanShoppingList(plan)) end
            else
                BuyClick()
            end
        end)
    end)
    panel:SetScript("OnShow", function()
        if panel.footer then panel.footer:Show() end
        panel:Sync()
        if plan then ns.FinishPlan(plan) end
        panel:Refresh()
        RefreshBankButton()
        SafeAfter(0, function()
            if panel:IsShown() and panel.LayoutStatus then panel:LayoutStatus() end
        end)
    end)
    panel:HookScript("OnHide", function()
        if panel.footer then panel.footer:Hide() end
    end)
    ns.auctionSheet = panel
    if ns.ApplyScale then ns.ApplyScale() end
    return panel
end

function ns.EnsurePlanSheet()
    if sheet then return sheet end
    if not ns.frame then ns.BuildWindow() end
    sheet = BuildSheet(ns.frame)
    return sheet
end

function ns.ShowPlanPage(on)
    local panel = ns.EnsurePlanSheet()
    if on then
        panel:Show()
        panel:Sync()
        panel:Refresh()
    else
        if panel:IsShown() then ResetBuy(true) end
        panel:Hide()
    end
end

function ns.ClearPlanList()
    local panel = ns.EnsurePlanSheet()
    if panel and panel.ClearList then panel:ClearList() end
end

local watch = CreateFrame("Frame")
watch:SetScript("OnEvent", function(_, event, ...)
    if event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        OnCommodity(...)
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
        OnItem(...)
    elseif event == "COMMODITY_PRICE_UPDATED" then
        if buy.phase ~= "pricing" and buy.phase ~= "ready" then return end
        local unit, total = ...
        buy.token = buy.token + 1
        buy.unit, buy.total, buy.phase = unit, total, "confirm"
        local price = PriceLine(total, unit)
        if not PaintStacksBuyStatus(price) then
            Status(price)
        end
        if RefreshBuy then RefreshBuy() end
        AdvanceAutoBuy()
    elseif event == "COMMODITY_PRICE_UNAVAILABLE" then
        if buy.phase ~= "pricing" and buy.phase ~= "ready" then return end
        ResetBuy()
        Status("|cffff4040That price changed or sold out. Click to search again.|r")
        if RefreshBuy then RefreshBuy() end
    elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
        if buy.phase == "buying" and not buy.auctionID then Bought() end
    elseif event == "COMMODITY_PURCHASE_FAILED" then
        if buy.phase == "buying" then Failed("|cffff4040Purchase failed. Click to try again.|r") end
    elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
        if buy.phase == "buying" and buy.auctionID then Bought() end
    elseif event == "AUCTION_HOUSE_SHOW_ERROR" then
        if buy.phase == "buying" then
            Failed("|cffff4040The AH refused that. Click to try again.|r")
        elseif buy.phase ~= "idle" then
            ResetBuy()
            Status("|cffff4040The AH refused that. Click to try again.|r")
            if RefreshBuy then RefreshBuy() end
        end
    elseif event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
        if survey.on and survey.waiting then SendSurvey() end
    elseif event == "AUCTION_HOUSE_SHOW" or event == "AUCTION_HOUSE_CLOSED" then
        if RefreshBuy then RefreshBuy() end
        if ns.UpdateNativeScanUI then ns.UpdateNativeScanUI() end
        if event == "AUCTION_HOUSE_SHOW" then
            -- Existing plan list: refresh live Listed prices as soon as the AH opens.
            if plan and not survey.on and buy.phase == "idle" then
                local needs = false
                for _, line in ipairs(plan.lines) do
                    if line.buy > 0 then
                        needs = true
                        break
                    end
                end
                if needs then
                    -- Same launch as before: opening the AH starts the scan. No button press.
                    -- The open-AH line comes off; "AH scan started." takes that top line.
                    statusScanStarted = true
                    statusAhOpen = false
                    PaintStatus("Checking the AH for the current list...")
                    StartSurvey()
                end
            end
        else
            survey.on = false
            ResetBuy()
        end
    elseif event == "BANKFRAME_OPENED" then
        bankOpen = true
        if RefreshBankButton then RefreshBankButton() end
    elseif event == "BANKFRAME_CLOSED" then
        bankOpen = false
        if withdraw.on then
            FinishWithdraw("bank")
        elseif RefreshBankButton then
            RefreshBankButton()
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if withdraw.on then FinishWithdraw("combat") end
    elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
        local itemID = ...
        if itemID and stackLoadAsked[itemID] then
            stackLoadAsked[itemID] = nil
            ScheduleStacksBuyRefresh()
        end
    elseif event == "BAG_UPDATE_DELAYED" or event == "BAG_UPDATE" then
        -- Mid-run withdraw still settles via FinishWithdraw; otherwise debounce plan counts.
        SchedulePlanBagRefresh()
    end
end)
for _, event in ipairs({
    "AUCTION_HOUSE_SHOW", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
    "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE", "COMMODITY_PURCHASE_SUCCEEDED",
    "COMMODITY_PURCHASE_FAILED", "AUCTION_HOUSE_PURCHASE_COMPLETED", "AUCTION_HOUSE_SHOW_ERROR",
    "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY",
    "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYER_REGEN_DISABLED",
    "BAG_UPDATE_DELAYED", "BAG_UPDATE",
    "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT",
}) do
    pcall(watch.RegisterEvent, watch, event)
end
