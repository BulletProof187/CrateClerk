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

local function BankBagList()
    local list = { BANK_CONTAINER or -1 }
    -- Bank bag indices sit after player bags + reagent bag. Starting at NUM_BAG_SLOTS+1
    -- would collide with the reagent bag (often index 5) on Forever/mainline.
    local reagents = (type(NUM_REAGENTBAG_SLOTS) == "number" and NUM_REAGENTBAG_SLOTS > 0 and NUM_REAGENTBAG_SLOTS)
        or ((Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag ~= nil) and 1)
        or 0
    local first = (NUM_BAG_SLOTS or 4) + reagents + 1
    if Enum and Enum.BagIndex and Enum.BagIndex.BankBag_1 ~= nil then
        first = Enum.BagIndex.BankBag_1
    end
    local last = first + (NUM_BANKBAGSLOTS or 7) - 1
    for bag = first, last do list[#list + 1] = bag end
    if REAGENTBANK_CONTAINER then list[#list + 1] = REAGENTBANK_CONTAINER end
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
                return bag, slot, count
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
                return bag, slot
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

local function RefreshPlanCounts()
    if plan then ns.FinishPlan(plan) end
    if sheet and sheet.Refresh then sheet:Refresh() end
    if RefreshBankButton then RefreshBankButton() end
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
    return { kind = kind, goal = goal, lines = {}, byID = {}, steps = {}, warnings = {} }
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
    if not line.seen[why] then
        line.seen[why] = true
        line.purposes[#line.purposes + 1] = why
    end
end

local function Owned(itemID)
    local withBank = not ns.db.planIgnoreBank and ns.PriceBook() == "TSM"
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

local function Fits(list, choice)
    return min(Room(list, choice.crate.id), floor(Room(list, choice.bundle.id) / choice.bundle.count))
end

local function AddFavor(list, favorNeeded)
    if favorNeeded <= 0 then return true end
    local choices = FavorChoices()
    if #choices == 0 then
        list.warnings[#list.warnings + 1] = "No crate has both a crate price and a fill price yet."
        return false
    end
    local left = favorNeeded
    for _, choice in ipairs(choices) do
        if left <= 0 then break end
        local count = min(ceil(left / choice.favor), Fits(list, choice))
        if count > 0 then
            local bundle = choice.bundle
            AddLine(list, choice.crate.id, count, choice.crate.fullName, "fill for Favor", choice.cratePrice)
            AddLine(list, bundle.id, bundle.count * count, bundle.label, "crate filling", choice.unit)
            left = left - count * choice.favor
            list.favorBought = true
            list.steps[#list.steps + 1] = format("Fill %dx %s with %dx %s, then hand them to %s: +%d Favor, +%s.",
                count, choice.crate.name, bundle.count, bundle.label, ns.Vendor("crates"), choice.favor * count, ns.Coins(choice.coin * count))
        end
    end
    if left > 0 then
        list.short = (list.short or 0) + left
        list.warnings[#list.warnings + 1] = format("The auction house is %d Favor short.", left)
        return false
    end
    return true
end

function ns.PlanFavor(goal)
    local list = Blank("favor", goal)
    AddFavor(list, goal)
    return list
end

local function ReceiptCrates()
    local list = {}
    for _, crate in ipairs(ns.CRATES) do
        if not ns.IsSkipped("receipts", crate.id) then
            local price = ns.PriceOf(crate.id)
            if price then list[#list + 1] = { crate = crate, price = price } end
        end
    end
    table.sort(list, function(a, b) return a.price < b.price end)
    return list
end

function ns.PlanRep(goal)
    local db = ns.db
    local list = Blank("rep", goal)
    local left = goal
    local receiptRep = ns.RepOf(ns.RECEIPT_REP)
    local crates = {}
    if db.planReceipts then
        if ns.CanBuyReceipts() then
            crates = ReceiptCrates()
            if #crates == 0 then list.warnings[#list.warnings + 1] = "No priced empty crate for receipts yet." end
        else
            list.warnings[#list.warnings + 1] = "Receipts need Friendly, so this list uses writs only."
        end
    end
    local favorChoices = FavorChoices()

    local function NextCrate()
        for _, entry in ipairs(crates) do
            if Room(list, entry.crate.id) > 0 then return entry end
        end
    end
    local function ReceiptEach()
        local entry = NextCrate()
        if not entry then return nil end
        for _, choice in ipairs(favorChoices) do
            if Fits(list, choice) > 0 then
                return (entry.price + ns.RECEIPT_FAVOR * choice.each - ns.RECEIPT_COIN) / receiptRep
            end
        end
    end

    local writs, taken = {}, {}
    if db.planWrits then
        for _, order in ipairs(ns.WRITS) do
            local row = ns.ScoreWrit(order)
            if row.each and row.writID then writs[#writs + 1] = row end
        end
        table.sort(writs, function(a, b) return a.each < b.each end)
    end
    local function TakeWrits(onlyIfCheaper)
        for _, row in ipairs(writs) do
            if left <= 0 then return end
            if not taken[row] then
                local limit = onlyIfCheaper and ReceiptEach()
                if limit and row.each >= limit then return end
                local order = row.order
                if Room(list, row.writID) >= 1 and Room(list, order.item) >= order.count then
                    taken[row] = true
                    AddLine(list, row.writID, 1, order.title, "writ", row.writ)
                    AddLine(list, order.item, order.count, order.label, "writ delivery", row.unit)
                    left = left - row.rep
                    list.writs = (list.writs or 0) + 1
                    list.steps[#list.steps + 1] = format("Writ %s: deliver %dx %s for +%d rep.", order.title, order.count, order.label, row.rep)
                end
            end
        end
    end
    TakeWrits(true)

    local receipts = 0
    while left > 0 do
        local entry = NextCrate()
        if not entry then break end
        local count = min(ceil(left / receiptRep), Room(list, entry.crate.id))
        if count <= 0 then break end
        AddLine(list, entry.crate.id, count, entry.crate.fullName, "receipt, leave empty", entry.price)
        left = left - count * receiptRep
        receipts = receipts + count
        list.steps[#list.steps + 1] = format("Leave %dx %s empty. These get receipts.", count, entry.crate.name)
    end
    if receipts > 0 then
        local favorNeeded = receipts * ns.RECEIPT_FAVOR
        local have = db.planBalance and (ns.FavorOnHand() or 0) or 0
        list.receipts = receipts
        list.steps[#list.steps + 1] = format("Buy %d %s from %s (%d Favor). Stamp one on each empty crate, then hand them to %s: +%d rep.",
            receipts, ns.RECEIPT_LABEL, ns.Vendor("scribe"), favorNeeded, ns.Vendor("crates"), receipts * receiptRep)
        AddFavor(list, favorNeeded - have)
        if list.favorBought then
            list.steps[#list.steps + 1] = "Hand in the filled crates first. Their Favor pays for the receipts."
        end
    end
    TakeWrits(false)
    if (list.writs or 0) > 0 then
        list.steps[#list.steps + 1] = "Each writ can be delivered once today. Skip any you already turned in."
    end
    if left > 0 then
        list.short = left
        list.warnings[#list.warnings + 1] = format("This list is %d reputation short.", left)
    end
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
        line.buy = max(0, short - line.fromBank)
        line.est = line.unit and line.unit * line.buy
        if line.buy > 0 then
            if line.est then list.total = list.total + line.est else list.unpriced = list.unpriced + 1 end
        end
        line.bought = line.bought or 0
    end
    return list
end

function ns.BuildPlan()
    local db = ns.db
    local list = db.goalKind == "rep" and ns.PlanRep(db.goal) or ns.PlanFavor(db.goal)
    return ns.FinishPlan(list)
end

-- Assign the forward-declared Status (do not use `local function` here — that would shadow it as nil).
Status = function(text)
    if sheet and sheet.status then sheet.status:SetText(text or "") end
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
    local warn = (line.unit and unit > line.unit * 1.25) and "  |cffff4040(above the estimate)|r" or ""
    return format("%dx %s: %s (%s each).%s", buy.qty, line.name, ns.Coins(total), ns.Coins(unit), warn)
end

local function AskCommodity(prefix)
    buy.token = buy.token + 1
    buy.phase = "pricing"
    C_AuctionHouse.StartCommoditiesPurchase(buy.line.id, buy.qty)
    Status((prefix or "") .. " Asking for the final price...")
    Later(PRICE_WAIT, "pricing", (prefix or "") .. " No final price. Click Check price to ask again.", "ready")
end

local function SearchLine(line)
    ResetBuy()
    buy.line, buy.qty = line, Still(line)
    buy.key = C_AuctionHouse.MakeItemKey(line.id)
    buy.phase = "searching"
    C_AuctionHouse.SendSearchQuery(buy.key, SortPrice(), true)
    Status("Searching for " .. line.name .. "...")
    Later(SEARCH_WAIT, "searching", "|cffff4040No answer for " .. line.name .. ". Click to search again.|r")
end

local function SearchNext()
    if survey.on or buy.phase ~= "idle" or not (sheet and sheet:IsShown()) then return end
    local line = Current()
    if line then SearchLine(line) end
    if RefreshBuy then RefreshBuy() end
end

local function HasLadder(itemID)
    local entries = itemID and ladders[itemID]
    return entries ~= nil and #entries > 0
end

-- Walk cheapest lots first. Commodities can take partial stacks; whole (unstackable)
-- auctions are taken only when the full lot fits the remaining need.
local function LiveCost(itemID, want)
    local got, total = 0, 0
    for _, entry in ipairs(ladders[itemID] or {}) do
        if got >= want then break end
        local remaining = want - got
        local take, cost = 0, 0
        if entry.whole then
            if entry.qty > 0 and entry.qty <= remaining then
                take = entry.qty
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
            elseif got > 0 and line.unit and line.unit > 0 then
                line.liveTotal = line.unit * got
            else
                line.liveTotal = nil
            end
        end
    end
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

local function Unchecked(list)
    local count = 0
    for _, line in ipairs(list.lines) do
        if line.buy > 0 and not HasLadder(line.id) then count = count + 1 end
    end
    return count
end

local StartSurvey

local function FinishSurvey()
    survey.on = false
    if not plan then return end
    ApplyLive(plan)
    local short = Shortages(plan)
    if #short > 0 and survey.pass < MAX_PASSES then
        survey.replanned = survey.replanned or {}
        for _, name in ipairs(short) do survey.replanned[#survey.replanned + 1] = name end
        plan = ns.BuildPlan()
        ApplyLive(plan)
        if sheet then sheet:Refresh() end
        if Unchecked(plan) > 0 or #Shortages(plan) > 0 then
            survey.pass = survey.pass + 1
            if Unchecked(plan) > 0 then return StartSurvey(true) end
            return FinishSurvey()
        end
    end
    plan.scanned = true
    -- If the live query never answered, fall back to the price-book unit so a
    -- successful native/TSM/Auctionator scan is not reported as "no answer".
    for _, line in ipairs(plan.lines) do
        if line.buy > 0 and not HasLadder(line.id) and line.unit and line.unit > 0 then
            ladders[line.id] = { { unit = line.unit, qty = line.buy } }
            stock[line.id] = line.buy
        end
    end
    ApplyLive(plan)
    local live, missing, usedBook = 0, {}, false
    for _, line in ipairs(plan.lines) do
        if line.buy > 0 then
            if line.liveTotal then live = live + line.liveTotal end
            if not HasLadder(line.id) then
                missing[#missing + 1] = line.name
            elseif line.unit and stock[line.id] == line.buy and #(ladders[line.id]) == 1
                and ladders[line.id][1].unit == line.unit then
                usedBook = true
            end
        end
    end
    plan.liveTotal, plan.unchecked = live, #missing
    -- Rebuild cycles: StartSurvey sets pass=1; each rebuild does pass = pass + 1.
    plan.rebuildCount = math.max(0, (survey.pass or 1) - 1)
    local parts = {}
    if survey.replanned and #survey.replanned > 0 then
        parts[#parts + 1] = "|cffff8000rebuilt around: " .. table.concat(survey.replanned, ", ") .. "|r"
    end
    short = Shortages(plan)
    if #short > 0 then parts[#parts + 1] = "|cffff4040still short: " .. table.concat(short, ", ") .. "|r" end
    if #missing > 0 then
        parts[#parts + 1] = "|cffb4b4bcno live AH reply for: " .. table.concat(missing, ", ") .. "|r"
    elseif usedBook then
        parts[#parts + 1] = "|cffb4b4bcsome lines use saved price-book estimates where live AH did not reply|r"
    end
    if #parts == 0 then
        plan.checkNote = "|cff146614Auction check: everything on the list is listed.|r"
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

local function Remember(itemID, entries)
    if HasLadder(itemID) then return end
    -- Empty harvest must not lock the item; FinishSurvey can still use the book price.
    if not entries or #entries == 0 then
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
        Remember(itemID, HarvestSurvey(itemID))
    end)
end

SurveyStep = function()
    if not (survey.on and plan) then return end
    local line
    repeat
        survey.index = survey.index + 1
        line = plan.lines[survey.index]
    until not line or (line.buy > 0 and not HasLadder(line.id) and not survey.tried[line.id])
    if not line then return FinishSurvey() end
    survey.line = line
    survey.tried[line.id] = true
    survey.token = survey.token + 1
    survey.seen = survey.seen + 1
    Status(format("Checking the auction house %d/%d: %s...", survey.seen, survey.total, line.name))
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
        survey.pass, survey.replanned, survey.tried = 1, nil, {}
    end
    survey.total = 0
    for _, line in ipairs(plan.lines) do
        if line.buy > 0 and not HasLadder(line.id) and not survey.tried[line.id] then
            survey.total = survey.total + 1
        end
    end
    if survey.total == 0 then return FinishSurvey() end
    survey.on, survey.index, survey.seen = true, 0, 0
    if RefreshBuy then RefreshBuy() end
    SurveyStep()
end

local function SurveyCommodity(itemID)
    if not (survey.on and survey.line) or itemID ~= survey.line.id then return false end
    if HasLadder(itemID) then return true end
    Remember(itemID, HarvestSurvey(itemID))
    return true
end

local function SurveyItem(itemKey)
    if not (survey.on and survey.line) then return false end
    if type(itemKey) == "table" and itemKey.itemID and itemKey.itemID ~= survey.line.id then return false end
    local itemID = survey.line.id
    if HasLadder(itemID) then return true end
    Remember(itemID, HarvestSurvey(itemID))
    return true
end

local function ConfirmPurchase()
    buy.token = buy.token + 1
    buy.phase = "buying"
    buy.order = { line = buy.line, name = buy.line.name, qty = buy.qty, total = buy.total }
    buy.line.bought = buy.line.bought + buy.qty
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
    if order then order.line.bought = max(0, order.line.bought - order.qty) end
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
        buy.note = PriceLine(total, total / got) .. (got < want and format("  |cffff8000(only %d for sale)|r", got) or "")
        buy.token = buy.token + 1
        buy.phase = "ready"
        Status(buy.note)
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
        Status(format("Lowest %s: %dx for %s.", line.name, buy.qty, ns.Coins(buy.total)))
        AdvanceAutoBuy()
    end
    if RefreshBuy then RefreshBuy() end
end

local COLS = {
    { key = "name", title = "Item", width = 210, justify = "LEFT" },
    { key = "why", title = "For", width = 130, justify = "LEFT" },
    { key = "need", title = "Need", width = 48 },
    { key = "have", title = "Have", width = 48 },
    { key = "buy", title = "Buy", width = 56 },
    { key = "est", title = "Estimate", width = 100 },
    { key = "live", title = "Listed", width = 120 },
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

local function StrokeBox(frame, r, g, b, a)
    a = a or 1
    local top = frame:CreateTexture(nil, "BORDER")
    top:SetColorTexture(r, g, b, a)
    top:SetHeight(1)
    top:SetPoint("TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", 0, 0)
    local bottom = frame:CreateTexture(nil, "BORDER")
    bottom:SetColorTexture(r, g, b, a)
    bottom:SetHeight(1)
    bottom:SetPoint("BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", 0, 0)
    local left = frame:CreateTexture(nil, "BORDER")
    left:SetColorTexture(r, g, b, a)
    left:SetWidth(1)
    left:SetPoint("TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", 0, 0)
    local right = frame:CreateTexture(nil, "BORDER")
    right:SetColorTexture(r, g, b, a)
    right:SetWidth(1)
    right:SetPoint("TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", 0, 0)
end

local function BuildSheet(parent)
    local panel = CreateFrame("Frame", "CrateClerkPlan", parent)
    panel:SetPoint("TOPLEFT", 12, -32)
    panel:SetPoint("BOTTOMRIGHT", -12, 48)
    panel:EnableMouse(true)
    panel:Hide()

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -4)
    title:SetText("Plan and buy")
    ns.UseQuestFont(title, 16)

    local aim = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    aim:SetPoint("TOPLEFT", 16, -36)
    aim:SetText("Aim for")
    ns.UseQuestFont(aim, 13)
    local edit = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    edit:SetSize(60, 20)
    edit:SetPoint("LEFT", aim, "RIGHT", 10, 0)
    edit:SetAutoFocus(false)
    edit:SetNumeric(true)
    edit:SetMaxLetters(6)
    panel.edit = edit

    panel.favor = MakeCheck(panel, "Favor", 160, -28, function()
        ns.db.goalKind = "favor"
        panel:Sync()
    end)
    panel.rep = MakeCheck(panel, "Reputation", 250, -28, function()
        ns.db.goalKind = "rep"
        panel:Sync()
    end)
    local build = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    build:SetSize(90, 22)
    build:SetPoint("TOPLEFT", 340, -28)
    build:SetText("Build list")
    ns.UseButtonFont(build:GetFontString(), 11)
    build:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Build list", 1, 0.82, 0)
        GameTooltip:AddLine("Build a Favor or reputation shopping list from the aim above, then refresh live AH prices when the auction house is open.", 1, 1, 1, true)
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

    -- Right column: Ignore bags / bank / Restock, checkboxes aligned, rule on the left.
    local inv = CreateFrame("Frame", nil, panel)
    inv:SetSize(200, 78)
    inv:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -26)
    local rule = inv:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(0.42, 0.42, 0.47, 1)
    rule:SetWidth(1)
    rule:SetPoint("TOPLEFT", inv, "TOPLEFT", 0, 2)
    rule:SetPoint("BOTTOMLEFT", inv, "BOTTOMLEFT", 0, 2)
    panel.invRule = rule
    -- Scan-reliability warning: 64x64 left of invRule (rule ~82 tall → ~9px clear above/below).
    local warnIcon = CreateFrame("Button", nil, panel)
    warnIcon:SetSize(64, 64)
    warnIcon:SetPoint("RIGHT", rule, "LEFT", -6, 0)
    warnIcon:EnableMouse(true)
    warnIcon:Hide()
    local warnTex = warnIcon:CreateTexture(nil, "ARTWORK")
    warnTex:SetAllPoints()
    warnTex:SetTexture("Interface\\AddOns\\CrateClerk\\media\\WarningSign")
    warnIcon.texture = warnTex
    warnIcon:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("The list is large, so the prices and availablility may be unreliable. Enter smaller favor/rep goals for more predictable shopping.", 1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    warnIcon:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    panel.scanWarn = warnIcon
    panel.ignore = MakeCheck(inv, "Ignore bags", 10, 0, function(on) ApplyIgnore("planIgnoreBags", on) end)
    panel.ignoreBank = MakeCheck(inv, "Ignore bank", 10, -26, function(on) ApplyIgnore("planIgnoreBank", on) end)
    panel.restock = MakeCheck(inv, "Restock / move from bank", 10, -52, function(on) ns.db.planRestock = on end)
    panel.restock:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Restock / move from bank", 1, 0.82, 0)
        GameTooltip:AddLine("When checked, Search all in TSM includes remaining quantities so TSM can restock: move matching items from your bank (and guild bank if TSM can) into bags, then buy only what is still missing.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    panel.restock:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    panel.inv = inv

    panel.writs = MakeCheck(panel, "Include writs", 16, -52, function(on) ns.db.planWrits = on end)
    panel.receipts = MakeCheck(panel, "Include receipts", 140, -52, function(on) ns.db.planReceipts = on end)
    panel.balance = MakeCheck(panel, "Count Favor on hand", 300, -52, function(on) ns.db.planBalance = on end)

    -- Writ materials controls in their own box.
    local writBox = CreateFrame("Frame", nil, panel)
    writBox:SetSize(236, 30)
    writBox:SetPoint("TOPLEFT", 14, -74)
    StrokeBox(writBox, 0.62, 0.55, 0.32, 1)
    local writFill = writBox:CreateTexture(nil, "BACKGROUND")
    writFill:SetAllPoints()
    writFill:SetColorTexture(0.16, 0.15, 0.12, 0.55)
    panel.writBox = writBox

    panel.readyWrits = CreateFrame("Button", nil, writBox, "UIPanelButtonTemplate")
    panel.readyWrits:SetSize(140, 20)
    panel.readyWrits:SetPoint("LEFT", writBox, "LEFT", 6, 0)
    panel.readyWrits:SetText("Buy items for writs")
    ns.UseButtonFont(panel.readyWrits:GetFontString(), 10)
    panel.readyWrits:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Buy items for writs", 1, 0.82, 0)
        GameTooltip:AddLine("Show materials for every Craftsman's Writ item in your bags (even if you already turned one in today). Then use Proceed/Buy (or Search all in TSM). With +dupes, also covers extra owned copies.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    panel.readyWrits:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    panel.dupes = MakeCheck(writBox, "+dupes", 0, 0, function(on) ns.db.planWritDupes = on end)
    panel.dupes:ClearAllPoints()
    panel.dupes:SetPoint("LEFT", panel.readyWrits, "RIGHT", 8, 0)
    panel.dupes:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Duplicate writ copies", 1, 0.82, 0)
        GameTooltip:AddLine("Only one copy of a writ can be handed in per day. When checked, also buy materials for extra owned copies of the same writ beyond that one daily turn-in.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    panel.dupes:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    local x = 16
    for _, col in ipairs(COLS) do
        local font = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        font:SetPoint("TOPLEFT", x, -112)
        font:SetWidth(col.width - 6)
        font:SetJustifyH(col.justify or "RIGHT")
        font:SetText(col.title)
        ns.UseQuestFont(font, 12)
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
        bar:SetValueStep(16)
        bar:SetValue(0)
        bar:Hide()
        bar:SetScript("OnValueChanged", function(self, value)
            scroll:SetVerticalScroll(value or 0)
        end)
        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", function(self, delta)
            local _, maxScroll = bar:GetMinMaxValues()
            maxScroll = maxScroll or 0
            local next = max(0, min(maxScroll, (bar:GetValue() or 0) - delta * 24))
            bar:SetValue(next)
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
    listHold:SetPoint("TOPLEFT", 16, -130)
    listHold:SetPoint("BOTTOMRIGHT", -14, 148)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(720, 1)
    scroll:SetScrollChild(content)
    panel.listScroll, panel.listHold = scroll, listHold
    panel.rows = {}
    for i = 1, 30 do
        local row = CreateFrame("Button", nil, content)
        row:SetSize(720, 16)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * 16)
        row:RegisterForClicks("LeftButtonUp")
        local tint = row:CreateTexture(nil, "BACKGROUND")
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
            ns.UseQuestFont(font, 12)
            row.cells[col.key] = font
            cx = cx + col.width
        end
        row:SetScript("OnEnter", function(self)
            if not self.line then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self.line.name, 1, 1, 1)
            if ns.PriceBook() == "TSM" then
                GameTooltip:AddLine("Shift-click: Search TSM for this item, or link it in chat", 0.7, 0.7, 0.7)
            else
                GameTooltip:AddLine("Shift-click: Search AH for item (if open) or link it in chat", 0.7, 0.7, 0.7)
            end
            GameTooltip:Show()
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
    panel.content = content
    -- Steps/warnings stay inside a clipped scroll area so long plans do not spill
    -- past the window border or up into the item list.
    local stepsHold, stepsScroll = MakePlanScroll("CrateClerkPlanStepsScroll", panel)
    stepsHold:SetPoint("BOTTOMLEFT", 16, 58)
    stepsHold:SetPoint("BOTTOMRIGHT", -14, 58)
    stepsHold:SetHeight(80)
    local stepsChild = CreateFrame("Frame", nil, stepsScroll)
    stepsChild:SetSize(680, 1)
    stepsScroll:SetScrollChild(stepsChild)
    panel.stepsHold = stepsHold
    local steps = stepsChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    steps:SetPoint("TOPLEFT", 0, 0)
    steps:SetJustifyH("LEFT")
    steps:SetJustifyV("TOP")
    if steps.SetWordWrap then steps:SetWordWrap(true) end
    if steps.SetNonSpaceWrap then steps:SetNonSpaceWrap(true) end
    ns.UseQuestFont(steps, 11)
    panel.steps, panel.stepsScroll, panel.stepsChild = steps, stepsScroll, stepsChild
    panel.total = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.total:SetPoint("BOTTOMLEFT", 16, 36)
    ns.UseQuestFont(panel.total, 12)
    panel.status = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.status:SetPoint("BOTTOMLEFT", 16, 16)
    panel.status:SetPoint("RIGHT", panel, "RIGHT", -360, 0)
    panel.status:SetJustifyH("LEFT")
    ns.UseQuestFont(panel.status, 11)
    local skip = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    skip:SetSize(64, 22)
    skip:SetPoint("BOTTOMRIGHT", -12, 12)
    skip:SetText("Skip")
    ns.UseButtonFont(skip:GetFontString(), 11)
    skip:SetScript("OnClick", function() Guard(SkipClick) end)
    local buyButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    buyButton:SetSize(140, 22)
    buyButton:SetPoint("RIGHT", skip, "LEFT", -6, 0)
    buyButton:SetScript("OnClick", function() Guard(BuyClick) end)
    ns.UseButtonFont(buyButton:GetFontString(), 11)
    local bankButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    bankButton:SetSize(110, 22)
    bankButton:SetPoint("RIGHT", buyButton, "LEFT", -6, 0)
    bankButton:SetText("Get from bank")
    ns.UseButtonFont(bankButton:GetFontString(), 11)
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

    local function PlanScanUnreliable(list)
        if not list or not list.scanned then return false end
        if (list.rebuildCount or 0) > 1 then return true end
        local note = list.checkNote and tostring(list.checkNote):lower() or ""
        if note:find("still short", 1, true) then return true end
        for _, line in ipairs(list.lines or {}) do
            if line.buy and line.buy > 0 and line.est and line.liveTotal
                and line.liveTotal >= line.est * 1.25 then
                return true
            end
        end
        return false
    end

    local function UpdateScanWarn()
        local icon = panel.scanWarn
        if not icon then return end
        if PlanScanUnreliable(plan) then
            icon:Show()
        else
            icon:Hide()
        end
    end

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
        local db = ns.db
        local book = ns.PriceBook()
        self.favor:SetChecked(db.goalKind ~= "rep")
        self.rep:SetChecked(db.goalKind == "rep")
        local rep = db.goalKind == "rep"
        self.writs:SetShown(rep)
        self.receipts:SetShown(rep)
        self.balance:SetShown(rep)
        self.writs:SetChecked(db.planWrits)
        self.receipts:SetChecked(db.planReceipts)
        self.balance:SetChecked(db.planBalance)
        self.ignore:SetChecked(db.planIgnoreBags)
        self.ignoreBank:SetChecked(db.planIgnoreBank)
        self.dupes:SetChecked(db.planWritDupes)
        self.restock:SetChecked(db.planRestock)
        self.restock:SetShown(book == "TSM")
        if book == "TSM" then
            buyButton:SetText("Search all in TSM")
        else
            buyButton:SetText("Proceed")
        end
        RefreshBuy()
    end

    function panel:ClearList()
        ResetBuy(true)
        survey.on = false
        survey.token = survey.token + 1
        wipe(stock)
        wipe(ladders)
        plan = nil
        Status("")
        self:Refresh()
        UpdateScanWarn()
    end

    local function PricePlanList()
        if ns.AuctionHouseOpen and ns.AuctionHouseOpen() then
            StartSurvey()
        else
            for _, line in ipairs(plan.lines) do
                if line.buy > 0 and line.unit and line.unit > 0 then
                    ladders[line.id] = { { unit = line.unit, qty = line.buy } }
                    stock[line.id] = line.buy
                end
            end
            ApplyLive(plan)
            plan.scanned = true
            plan.rebuildCount = 0
            -- TSM already has live DB prices; this AH reminder is only for Auctionator/native.
            if ns.PriceBook() ~= "TSM" then
                plan.checkNote = "|cffb4b4bcOpen the AH and press the button again for live price check.|r"
            else
                plan.checkNote = nil
            end
            panel:Refresh()
        end
    end

    function panel:Make()
        local goal = tonumber(edit:GetText())
        if not goal or goal <= 0 then
            Status("|cffff4040Type how much Favor or reputation you want.|r")
            return
        end
        ns.db.goal = goal
        ResetBuy(true)
        survey.on = false
        survey.token = survey.token + 1
        wipe(stock)
        wipe(ladders)
        plan = ns.BuildPlan()
        plan.rebuildCount = 0
        local buying = 0
        for _, line in ipairs(plan.lines) do
            if line.buy > 0 then buying = buying + 1 end
        end
        Status(buying > 0 and format("List ready: %d item(s) to buy.", buying) or "List ready: you already have everything.")
        self:Refresh()
        PricePlanList()
    end

    function panel:PaintBuyHighlight()
        local active = (buy.phase ~= "idle" and buy.line) or nil
        local lines = plan and plan.lines or {}
        for i, row in ipairs(self.rows) do
            local line = lines[i]
            if line and active and line == active then
                row.tint:Show()
            else
                row.tint:Hide()
            end
        end
    end

    function panel:Refresh()
        local lines = plan and plan.lines or {}
        local usedBank = false
        for i, row in ipairs(self.rows) do
            local line = lines[i]
            if line then
                row.line = line
                local fromBank = line.fromBank or 0
                local done = line.buy <= 0 or line.bought >= line.buy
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
                -- Buy / Estimate / Listed: bank-covered → note; bags-covered → blank; else prices.
                local buyW, estW, liveW = COLS[5].width, COLS[6].width, COLS[7].width
                if line.buy <= 0 and fromBank > 0 then
                    -- One label centered across Buy + Estimate + Listed.
                    row.cells.buy:SetWidth(buyW + estW + liveW - 6)
                    row.cells.buy:SetJustifyH("CENTER")
                    row.cells.buy:SetText("|cffc4a15aGet items from the bank|r")
                    row.cells.est:SetText("")
                    row.cells.live:SetText("")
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
                        elseif line.unit and line.unit > 0 and (plan.scanned or HasLadder(line.id)) then
                            live = ns.Coins(line.unit * line.buy)
                        elseif plan.scanned or survey.on then
                            live = "|cffb4b4bc?|r"
                        end
                        row.cells.live:SetText(live)
                    else
                        -- Need already covered in bags: leave buy/estimate/listed blank.
                        row.cells.buy:SetText("")
                        row.cells.est:SetText("")
                        row.cells.live:SetText("")
                    end
                end
                row:Show()
            else
                row.line = nil
                row.tint:Hide()
                row:Hide()
            end
        end
        self:PaintBuyHighlight()
        self.content:SetHeight(max(#lines * 16, 1))
        if not plan then
            self.steps:SetText("")
            self.total:SetText("")
            if ns.frame and ns.frame.bankNote then ns.frame.bankNote:Hide() end
        else
            local text = table.concat(plan.steps, "\n")
            if #plan.warnings > 0 then text = text .. "\n|cffff4040" .. table.concat(plan.warnings, "\n") .. "|r" end
            if plan.checkNote then text = text .. "\n" .. plan.checkNote end
            self.steps:SetText(text ~= "" and text or "Nothing to buy.")
            self.total:SetText(format("Estimate: %s%s", ns.Coins(plan.total),
                plan.scanned and ("    Listed now: " .. ns.Coins(plan.liveTotal)) or ""))
            if ns.frame and ns.frame.bankNote then ns.frame.bankNote:SetShown(usedBank) end
        end
        if self.stepsScroll and self.stepsChild then
            local width = max((self.stepsScroll:GetWidth() or 680) - 6, 120)
            self.steps:SetWidth(width)
            self.stepsChild:SetWidth(width)
            local height = self.steps:GetStringHeight() or 0
            self.stepsChild:SetHeight(max(height + 2, 1))
            self.stepsScroll:SetVerticalScroll(0)
            if self.stepsScroll.SyncBar then self.stepsScroll:SyncBar() end
        end
        if self.listScroll and self.listScroll.SyncBar then self.listScroll:SyncBar() end
        RefreshBuy()
        UpdateScanWarn()
    end

    function RefreshBuy()
        local book = ns.PriceBook()
        if book == "TSM" then
            buyButton:SetText("Search all in TSM")
            if plan and #(ns.PlanShoppingList(plan)) > 0 then buyButton:Enable() else buyButton:Disable() end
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

    local function BuyReadyWrits()
        -- Any owned writ item in bags, even if already turned in today (extra copies)
        -- or materials already on hand. Skip ticks still exclude.
        local list = Blank("writs", 0)
        local seen = {}
        for _, order in ipairs(ns.WRITS or {}) do
            local writID = ns.WritItemID(order)
            if writID and not seen[writID] and not ns.IsSkipped("writs", writID) then
                local owned = ns.CountItem(writID) or 0
                if owned > 0 then
                    seen[writID] = true
                    local copies = ns.db.planWritDupes and owned or 1
                    local why = copies > 1 and format("%d writs", copies) or "writ"
                    AddLine(list, order.item, order.count * copies,
                        ns.ItemLabel(order.item, order.label), why, ns.PriceOf(order.item))
                end
            end
        end
        if #list.lines == 0 then
            Status("No writ items in your bags to buy materials for.")
            return
        end
        ResetBuy(true)
        survey.on = false
        survey.token = survey.token + 1
        wipe(stock)
        wipe(ladders)
        plan = ns.FinishPlan(list)
        panel:Refresh()
        local buying, banking = 0, 0
        for _, line in ipairs(plan.lines) do
            if line.buy > 0 then buying = buying + 1 end
            if (line.fromBank or 0) > 0 then banking = banking + 1 end
        end
        if buying == 0 and banking == 0 then
            Status("Writ materials already in bags.")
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
    panel.readyWrits:SetScript("OnClick", function() Guard(BuyReadyWrits) end)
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
        edit:SetText(tostring(ns.db.goal or 100))
        panel:Sync()
        if plan then ns.FinishPlan(plan) end
        panel:Refresh()
        RefreshBankButton()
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
        Status(PriceLine(total, unit))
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
            Failed("|cffff4040The auction house refused that. Click to try again.|r")
        elseif buy.phase ~= "idle" then
            ResetBuy()
            Status("|cffff4040The auction house refused that. Click to try again.|r")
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
                    Status("Checking the auction house for the current list...")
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
    elseif event == "BAG_UPDATE_DELAYED" or event == "BAG_UPDATE" then
        -- Mid-run: plan counts refresh after each settled move. Full window refresh waits for FinishWithdraw.
        if not withdraw.on and plan and sheet and sheet:IsShown() then
            RefreshPlanCounts()
        end
    end
end)
for _, event in ipairs({
    "AUCTION_HOUSE_SHOW", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
    "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE", "COMMODITY_PURCHASE_SUCCEEDED",
    "COMMODITY_PURCHASE_FAILED", "AUCTION_HOUSE_PURCHASE_COMPLETED", "AUCTION_HOUSE_SHOW_ERROR",
    "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY",
    "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYER_REGEN_DISABLED",
    "BAG_UPDATE_DELAYED", "BAG_UPDATE",
}) do
    pcall(watch.RegisterEvent, watch, event)
end
