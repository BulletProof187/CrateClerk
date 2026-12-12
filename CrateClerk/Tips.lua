-- Item / writ tip lines and bag-bank icon tints for incomplete and completed writs.
local ADDON, ns = ...

local format = string.format

-- Overlay wash (same alpha / icon coverage for every state). VertexColor alone
-- is overwritten by bag quality updates and stays invisible on many Forever icons.
-- Writ icons: green > yellow (req in bags) > orange (bank only) > red (missing).
-- Material icons: yellow (still required by a tint-eligible incomplete writ).
-- Shared with Window.lua Writs-tab legend / row washes (RGB + overlay alpha).
-- Overlay intensity (bag/bank icons only). Writs-tab row washes use Window.lua ROW_TINT_ALPHA.
ns.WRIT_TINT_ALPHA = 0.38
local ALPHA = ns.WRIT_TINT_ALPHA
ns.WRIT_TINT = {
    green = { 0.30, 0.95, 0.45, ALPHA },
    yellow = { 1.00, 0.92, 0.18, ALPHA },
    orange = { 1.00, 0.55, 0.08, ALPHA },
    red = { 0.95, 0.22, 0.22, ALPHA },
}
local GREEN = ns.WRIT_TINT.green
local YELLOW = ns.WRIT_TINT.yellow
local ORANGE = ns.WRIT_TINT.orange
local RED = ns.WRIT_TINT.red

-- Cache: itemID -> "green" | "yellow" | "orange" | "red" | nil
local tintFor = {}
local cacheStamp = 0
local tinting -- re-entrancy guard (bag hooks ↔ CreateTexture / Show)
local rebuildQueued
local lastRebuildMs = 0

-- High-value writ sparkle: writ itemID -> true (rebuilt once per tint refresh).
local highValueWritIDs = {}
local sparkleApplying -- re-entrancy guard for shine start/stop

local RetintOpenContainers
local RebuildTintCache
local RebuildHighValueWrits
local ApplyWritSparkle

local function TipAny()
    return ns.db and ns.db.tipAnyIncompleteWrit
end

-- Related-material highlights (SV tintBagBank). Nil / missing = on. Writ icons always tint.
local function RelatedHighlightOn()
    return not ns.db or ns.db.tintBagBank ~= false
end

-- Completed-writ material green + Completed: tip (SV highlightCompletedWrits). Default off.
local function CompletedMaterialHighlightOn()
    return ns.db and ns.db.highlightCompletedWrits and true or false
end

-- Owned incomplete writ itemIDs (bags+bank) via one CountStock each — not per engagement call.
local function OwnedWritSet(byWrit)
    local owned = {}
    if not ns.WRITS then return owned end
    for _, order in ipairs(ns.WRITS) do
        if not ns.WritDone(order, byWrit) then
            local writID = ns.WritItemID and ns.WritItemID(order) or ns.WritKey(order)
            if writID then
                local bags, bank = ns.CountStock(writID, true)
                if ((bags or 0) + (bank or 0)) > 0 then owned[writID] = true end
            end
        end
    end
    return owned
end

local function ButtonIcon(button)
    if not button then return nil end
    if button.Icon then return button.Icon end
    if button.icon then return button.icon end
    local name = button.GetName and button:GetName()
    if name then return _G[name .. "IconTexture"] end
end

local function EnsureTintOverlay(button, icon)
    local overlay = button.CrateClerkTint
    if not overlay then
        overlay = button:CreateTexture(nil, "OVERLAY", nil, 7)
        if overlay.SetBlendMode then overlay:SetBlendMode("BLEND") end
        button.CrateClerkTint = overlay
    end
    overlay:ClearAllPoints()
    if icon then
        overlay:SetAllPoints(icon)
    else
        overlay:SetAllPoints(button)
    end
    return overlay
end

local COLORS = {
    green = GREEN,
    yellow = YELLOW,
    orange = ORANGE,
    red = RED,
}

local function ApplyTintOverlay(button, kind)
    if not button then return end
    local icon = ButtonIcon(button)
    local overlay = EnsureTintOverlay(button, icon)
    local color = kind and COLORS[kind]
    if color then
        overlay:SetColorTexture(color[1], color[2], color[3], color[4])
        overlay:Show()
    else
        overlay:Hide()
    end
end

local function TintKind(itemID)
    itemID = tonumber(itemID)
    if not itemID then return nil end
    if cacheStamp == 0 then RebuildTintCache() end
    return tintFor[itemID]
end

-- Forever ItemButtonMixin:GetItemInfo() can throw C_Item.GetItemLink(itemLocation)
-- on empty/invalid slots (seen under TSM ScriptWrapper). Never call it.
local function ButtonItemID(button)
    if not button then return nil end
    if button.GetItemID then
        local ok, id = pcall(button.GetItemID, button)
        if ok and id and tonumber(id) and tonumber(id) > 0 then return tonumber(id) end
    end
    if button.itemID then
        local id = tonumber(button.itemID)
        if id and id > 0 then return id end
    end
    if button.GetBagID and button.GetID and C_Container and C_Container.GetContainerItemID then
        local ok, id = pcall(C_Container.GetContainerItemID, button:GetBagID(), button:GetID())
        if ok and id and tonumber(id) and tonumber(id) > 0 then return tonumber(id) end
    end
    return nil
end

-- Bag/bank/container: Ctrl/Shift on writ icons mirror Writs-tab row clicks.
-- O(1) writByItemID; HookScript once per button (same discovery as tints).
-- NEVER SetScript OnClick/OnModifiedClick on bag/bank item buttons — that
-- taints UseContainerItem (Forever popup: "blocked from an action only
-- available to the Blizzard UI" on Hearthstone / usable items). Post-hooks
-- leave Blizzard's handler first so uses stay clean. Ctrl still DressUps
-- briefly; we hide DressUp when we handled a writ Ctrl-click.
local lastWritClickAt, lastWritClickID, lastWritClickKind

local function HideDressUpIfOpen()
    local frame = DressUpFrame
    if frame and frame.IsShown and frame:IsShown() then
        if HideUIPanel then
            HideUIPanel(frame)
        elseif frame.Hide then
            frame:Hide()
        end
    end
end

local function TryHandleWritBagModifiedClick(button, mouseButton)
    if mouseButton and mouseButton ~= "LeftButton" then return false end
    if IsAltKeyDown() then return false end
    local ctrl = IsControlKeyDown() and true or false
    local shift = IsShiftKeyDown() and true or false
    if ctrl == shift then return false end -- neither, or both → leave default

    local itemID = ButtonItemID(button)
    if not itemID then return false end
    local order = ns.writByItemID and ns.writByItemID[itemID]
    if not order then return false end

    local kind = ctrl and "c" or "s"
    local now = (GetTime and GetTime()) or 0
    -- OnClick + OnModifiedClick can both fire; swallow the duplicate.
    if lastWritClickID == itemID and lastWritClickKind == kind and (now - (lastWritClickAt or 0)) < 0.15 then
        return true
    end

    if ctrl then
        local id, name = order.item, order.label
        if not id then return true end
        lastWritClickAt, lastWritClickID, lastWritClickKind = now, itemID, kind
        if ns.PriceBook and ns.PriceBook() == "TSM" then
            if ns.LinkItemInChat then ns.LinkItemInChat(id, name) end
        elseif ns.InsertItemLink then
            ns.InsertItemLink(id, name)
        end
        HideDressUpIfOpen()
        return true
    end

    -- Shift: same availability gate as Writs tab (PriceBook TSM) plus Shopping UI open.
    if not (ns.PriceBook and ns.PriceBook() == "TSM") then return false end
    if not (ns.FindShoppingBox and ns.FindShoppingBox()) then return false end
    lastWritClickAt, lastWritClickID, lastWritClickKind = now, itemID, kind
    if ns.ChatEditFocused and ns.ChatEditFocused() then
        local writID = (ns.WritItemID and ns.WritItemID(order)) or itemID
        if ns.LinkItemInChat then ns.LinkItemInChat(writID, order.title) end
    elseif ns.RunShopping and ns.ShoppingNames then
        ns.RunShopping(ns.ShoppingNames("writs", { order = order, writID = itemID }))
    end
    return true
end

local function EnsureWritClickHook(button)
    if not button or button.ccWritClickHooked then return end
    if not button.HookScript then return end
    button.ccWritClickHooked = true
    -- Post-hook only: Blizzard OnClick still runs UseContainerItem untainted.
    button:HookScript("OnClick", function(self, mouseButton, down)
        -- Bag buttons fire on up; ignore press if the client passes down=true.
        if down then return end
        TryHandleWritBagModifiedClick(self, mouseButton)
    end)
    if button.GetScript and button:GetScript("OnModifiedClick") then
        button:HookScript("OnModifiedClick", function(self, mouseButton, ...)
            TryHandleWritBagModifiedClick(self, mouseButton)
        end)
    end
end

-- Pet autocast-style orbiting sparkles (ItemSockets UV, no AutoCastable corners).
-- Persistent per button; ApplyWritSparkle only starts/stops on want≠was.
local SPARKLE_TEX = "Interface\\ItemSocketingFrame\\UI-ItemSockets"
local SPARKLE_UV = { 0.3984375, 0.4453125, 0.40234375, 0.44921875 }
local SHINE_R, SHINE_G, SHINE_B = 0.95, 0.95, 0.32
local SPARKLE_SPEEDS = { 2, 4, 6, 8 }
local SPARKLE_SIZES = { 13, 10, 7, 4 }
local SPARKLE_PATHS = {
    { corner = "TOPLEFT",     steps = { { 1, 0 }, { 0, -1 }, { -1, 0 }, { 0, 1 } } },
    { corner = "BOTTOMRIGHT", steps = { { -1, 0 }, { 0, 1 }, { 1, 0 }, { 0, -1 } } },
    { corner = "TOPRIGHT",    steps = { { 0, -1 }, { -1, 0 }, { 0, 1 }, { 1, 0 } } },
    { corner = "BOTTOMLEFT",  steps = { { 0, 1 }, { 1, 0 }, { 0, -1 }, { -1, 0 } } },
}

local function StopWritShine(state)
    if not state then return end
    for _, sparkle in ipairs(state.sparkles) do
        if sparkle.group:IsPlaying() then sparkle.group:Stop() end
        sparkle.texture:Hide()
    end
    state.frame:Hide()
end

local function EnsureWritShine(button)
    if button.ccPetShine then return button.ccPetShine end
    local frame = CreateFrame("Frame", nil, button)
    frame:SetFrameLevel((button:GetFrameLevel() or 0) + 6)
    local w = button:GetWidth() or 37
    local side = w * (31 / 36)
    frame:SetSize(side, side)
    frame:SetPoint("CENTER", button, "CENTER", 0.5, -0.5)

    local sparkles = {}
    for _, path in ipairs(SPARKLE_PATHS) do
        for i, speed in ipairs(SPARKLE_SPEEDS) do
            local size = SPARKLE_SIZES[i] * (side / 31)
            local tex = frame:CreateTexture(nil, "OVERLAY", nil, 2)
            tex:SetTexture(SPARKLE_TEX)
            tex:SetTexCoord(SPARKLE_UV[1], SPARKLE_UV[2], SPARKLE_UV[3], SPARKLE_UV[4])
            if tex.SetBlendMode then tex:SetBlendMode("ADD") end
            tex:SetSize(size, size)
            tex:SetVertexColor(SHINE_R, SHINE_G, SHINE_B)
            tex:SetPoint("CENTER", frame, path.corner, 0, 0)
            tex:Hide()
            local group = tex:CreateAnimationGroup()
            group:SetLooping("REPEAT")
            for order, step in ipairs(path.steps) do
                local move = group:CreateAnimation("Translation")
                move:SetOffset(step[1] * side, step[2] * side)
                move:SetDuration(speed)
                move:SetOrder(order)
            end
            sparkles[#sparkles + 1] = { texture = tex, group = group }
        end
    end
    button.ccPetShine = { frame = frame, sparkles = sparkles }
    return button.ccPetShine
end

local function StartWritShine(button)
    local state = EnsureWritShine(button)
    state.frame:Show()
    for _, sparkle in ipairs(state.sparkles) do
        sparkle.texture:Show()
        if not sparkle.group:IsPlaying() then sparkle.group:Play() end
    end
end

-- Rebuild once per tint refresh. Top N%: rank incomplete writs with known
-- ScoreWrit.sum (coin − writ − mats) descending; keep ceil(n*pct/100) (min 1);
-- include ties at the cutoff sum. Net: sum >= sparkleNetCopper (default 30s).
RebuildHighValueWrits = function(byWrit)
    wipe(highValueWritIDs)
    if not (ns.db and ns.db.sparkleEnabled and ns.WRITS and ns.ScoreWrit) then return end
    local mode = ns.db.sparkleMode == "net" and "net" or "top"

    if mode == "net" then
        local threshold = tonumber(ns.db.sparkleNetCopper) or 3000
        if threshold < 0 then threshold = 0 end
        for _, order in ipairs(ns.WRITS) do
            if not ns.WritDone(order, byWrit) then
                local row = ns.ScoreWrit(order)
                local sum = row and row.sum
                if sum and sum >= threshold then
                    local writID = row.writID or (ns.WritItemID and ns.WritItemID(order)) or ns.WritKey(order)
                    if writID then highValueWritIDs[writID] = true end
                end
            end
        end
        return
    end

    local pct = tonumber(ns.db.sparkleTopPct) or 25
    if pct < 1 then pct = 1 end
    if pct > 99 then pct = 99 end
    local scored = {}
    for _, order in ipairs(ns.WRITS) do
        if not ns.WritDone(order, byWrit) then
            local row = ns.ScoreWrit(order)
            local sum = row and row.sum
            if sum then
                local writID = row.writID or (ns.WritItemID and ns.WritItemID(order)) or ns.WritKey(order)
                if writID then
                    scored[#scored + 1] = { writID = writID, sum = sum }
                end
            end
        end
    end
    local n = #scored
    if n == 0 then return end
    table.sort(scored, function(a, b)
        if a.sum ~= b.sum then return a.sum > b.sum end
        return a.writID < b.writID
    end)
    local keep = math.ceil(n * pct / 100)
    if keep < 1 then keep = 1 end
    if keep > n then keep = n end
    local cutoff = scored[keep].sum
    for i = 1, n do
        if scored[i].sum >= cutoff then
            highValueWritIDs[scored[i].writID] = true
        else
            break
        end
    end
end

ApplyWritSparkle = function(button, itemID)
    if not button then return end
    local want = itemID and highValueWritIDs[itemID] and true or false
    local was = button.ccSparkleOn and true or false
    if want == was then return end
    button.ccSparkleOn = want
    if want then
        StartWritShine(button)
    else
        StopWritShine(button.ccPetShine)
    end
end

-- writ: order table or writ itemID. Uses the set rebuilt with tint cache.
function ns.IsHighValueWrit(writ)
    if not (ns.db and ns.db.sparkleEnabled) then return false end
    local writID
    if type(writ) == "number" then
        writID = writ
    elseif type(writ) == "table" then
        writID = (ns.WritItemID and ns.WritItemID(writ)) or ns.WritKey(writ)
    end
    if not writID then return false end
    if cacheStamp == 0 then
        RebuildHighValueWrits(ns.QuestsForWrits and ns.QuestsForWrits() or nil)
    end
    return highValueWritIDs[writID] and true or false
end

function ns.TintItemButton(button)
    if not button then return end
    EnsureWritClickHook(button)
    if tinting then return end
    tinting = true
    local id
    local ok, err = pcall(function()
        id = ButtonItemID(button)
        ApplyTintOverlay(button, id and TintKind(id) or nil)
    end)
    tinting = false
    if not ok and ns.db and ns.db.debug then
        ns.Say("|cffff4040Tint:|r " .. tostring(err))
    end
    -- Sparkle after tint; O(1) lookup, only toggles on state change.
    if not sparkleApplying then
        sparkleApplying = true
        pcall(ApplyWritSparkle, button, id)
        sparkleApplying = false
    end
end

-- After a cache rebuild, re-apply overlays on already-open bag/bank buttons
-- without ContainerFrame_UpdateAll (avoids TSM/bag re-entry storms).
RetintOpenContainers = function()
    local function tintContainer(frame)
        if not (frame and frame.IsShown and frame:IsShown()) then return end
        local items = frame.Items or frame.items
        if type(items) == "table" then
            for _, button in pairs(items) do
                if button then ns.TintItemButton(button) end
            end
            return
        end
        local name = frame.GetName and frame:GetName()
        if not name then return end
        local slots = frame.size or frame.numSlots or 36
        for slot = 1, slots do
            local button = _G[name .. "Item" .. slot]
            if button then ns.TintItemButton(button) end
        end
    end

    if ContainerFrameCombinedBags then tintContainer(ContainerFrameCombinedBags) end
    for i = 1, 13 do
        tintContainer(_G["ContainerFrame" .. i])
    end
    if BankFrame and BankFrame:IsShown() then
        for i = 5, 12 do
            tintContainer(_G["ContainerFrame" .. i])
        end
        tintContainer(_G["BankSlotsFrame"])
    end
end

RebuildTintCache = function()
    local t0 = debugprofilestop and debugprofilestop() or nil
    wipe(tintFor)
    cacheStamp = cacheStamp + 1
    if not (ns.WRITS and ns.db) then
        wipe(highValueWritIDs)
        if t0 and debugprofilestop then lastRebuildMs = debugprofilestop() - t0 end
        RetintOpenContainers()
        return
    end
    local related = RelatedHighlightOn()
    local any = TipAny()
    local doneMats = CompletedMaterialHighlightOn()
    local byWrit = ns.QuestsForWrits and ns.QuestsForWrits() or nil
    -- One CountStock pass for incomplete writs in bags/bank (writ-icon gate + engagement).
    local held = OwnedWritSet(byWrit)
    local owned = (related and not any) and held or nil

    -- 1a) Materials for completed writs → green (Highlight items for completed writs).
    -- Applied first so incomplete yellow (1b) wins if another writ still needs the item.
    if doneMats then
        for _, order in ipairs(ns.WRITS) do
            if order.item and ns.WritDone(order, byWrit) then
                tintFor[order.item] = "green"
            end
        end
    end

    -- 1b) Required materials yellow: owned/on-quest when related highlights on;
    -- unowned incomplete only when related on AND tipAny on.
    if related then
        for _, order in ipairs(ns.WRITS) do
            if not ns.WritDone(order, byWrit) and order.item then
                local paint = false
                if any then
                    paint = true
                elseif ns.IncompleteWritEngagement and ns.IncompleteWritEngagement(order, byWrit, owned) then
                    paint = true
                end
                if paint then tintFor[order.item] = "yellow" end
            end
        end
    end

    -- 2) Writ item icons ALWAYS when held: green > yellow (req in bags) > orange (bank) > red.
    -- Only call WritRequiredItemWhere for writs actually in bags/bank (not every catalog row).
    for _, order in ipairs(ns.WRITS) do
        local writID = ns.WritItemID and ns.WritItemID(order) or ns.WritKey(order)
        if not writID then
            -- skip
        elseif ns.WritDone(order, byWrit) then
            tintFor[writID] = "green"
        elseif held[writID] then
            local where = ns.WritRequiredItemWhere and ns.WritRequiredItemWhere(order)
            if where == "bags" then
                tintFor[writID] = "yellow"
            elseif where == "bank" then
                tintFor[writID] = "orange"
            else
                tintFor[writID] = "red"
            end
        end
    end

    RebuildHighValueWrits(byWrit)

    RetintOpenContainers()
    if t0 and debugprofilestop then
        lastRebuildMs = debugprofilestop() - t0
        if ns.db and ns.db.debug then
            ns.Say(format("|cffb0b0b0Tint rebuild %.1f ms|r", lastRebuildMs))
        end
    end
end

function ns.LastTintRebuildMs()
    return lastRebuildMs
end

-- Tint-map rebuild. No ContainerFrame_UpdateAll (avoids bag re-entry storms).
-- immediate=true runs now (caller already coalesced); otherwise debounce ~0.25s.
function ns.RefreshItemTints(immediate)
    if immediate then
        rebuildQueued = false
        RebuildTintCache()
        return
    end
    if rebuildQueued then return end
    rebuildQueued = true
    local after = (C_Timer and C_Timer.After) and C_Timer.After or function(_, fn) fn() end
    after(0.25, function()
        rebuildQueued = false
        RebuildTintCache()
    end)
end

local function HookButtonUpdate()
    if ns.tintHooks then return end
    ns.tintHooks = true

    if ContainerFrameItemButtonMixin and ContainerFrameItemButtonMixin.UpdateItemContextMatching then
        hooksecurefunc(ContainerFrameItemButtonMixin, "UpdateItemContextMatching", function(self)
            ns.TintItemButton(self)
        end)
    end

    if SetItemButtonTexture then
        hooksecurefunc("SetItemButtonTexture", function(button)
            if button then ns.TintItemButton(button) end
        end)
    end

    if SetItemButtonQuality then
        hooksecurefunc("SetItemButtonQuality", function(button)
            if button then ns.TintItemButton(button) end
        end)
    end
end

local function IsWritItemID(itemID)
    itemID = tonumber(itemID)
    if not itemID then return false end
    if ns.writByItemID and ns.writByItemID[itemID] then return true end
    if not ns.WRITS then return false end
    for _, order in ipairs(ns.WRITS) do
        local writID = ns.WritItemID and ns.WritItemID(order) or ns.WritKey(order)
        if writID == itemID then return true end
    end
    return false
end

local function AddWritPriceDoubleLine(tip, order)
    local writID = ns.WritItemID and ns.WritItemID(order) or ns.WritKey(order)
    local link = (ns.ItemLink and ns.ItemLink(writID, order.title)) or order.title
    -- Same copper as Writs-tab / AddWritTip "Writ" line: ns.PriceOf(writ item).
    local copper = writID and ns.PriceOf and ns.PriceOf(writID) or nil
    local right = (copper and copper > 0 and ns.Coins and ns.Coins(copper)) or ""
    tip:AddDoubleLine(tostring(link), right, 1, 0.92, 0.45, 1, 1, 1)
    -- Net reward: same money text as the writ tip. One missing price says the writ
    -- was not found (ahGapItem); both missing uses the shared "neither" line.
    if ns.db and ns.db.tipReward and ns.ScoreWrit and ns.NetRewardText then
        local row = ns.ScoreWrit(order)
        tip:AddDoubleLine("Net reward", ns.NetRewardText(row.rep, "rep", row.sum, row.ahGapItem), 1, 0.82, 0, 1, 1, 1)
    end
end

-- Sealed rank writ: Expected value where an opened writ item shows Net reward.
-- Same CrateClerk block and Show net reward gate. These items are not writ orders.
local function AddSealedWritExpectedTip(tip, itemID)
    if not (ns.db and ns.db.tipReward and ns.SealedWritExpected and ns.ExpectedValueText) then return end
    local rep, profit, approximate = ns.SealedWritExpected(itemID)
    if not rep then return end
    tip:AddLine(" ")
    tip:AddLine("CrateClerk", 0.77, 0.63, 0.35)
    local ok, text = pcall(ns.ExpectedValueText, rep, "rep", profit, approximate)
    if not ok or type(text) ~= "string" then
        text = ns.ExpectedValueText(rep, "rep")
    end
    -- AddDoubleLine needs a free right-hand font string. A long item tip (Artisan
    -- sealed writs pick up more price lines) can refuse it and add nothing.
    local before = tip.NumLines and tip:NumLines() or 0
    tip:AddDoubleLine("Expected value", text, 1, 0.82, 0, 1, 1, 1)
    if tip.NumLines and tip:NumLines() == before then
        tip:AddLine("Expected value: " .. text, 1, 0.82, 0)
    end
end

-- Material tips only: Required for: / Completed: + [writ link] + writ AH price. Never on writ tips.
function ns.AddRequiredWritTip(tip, itemID)
    itemID = tonumber(itemID)
    if not (tip and itemID and ns.WRITS and ns.db) then return end
    if ns.SealedWritRank and ns.SealedWritRank(itemID) then
        AddSealedWritExpectedTip(tip, itemID)
        return
    end
    if IsWritItemID(itemID) then return end
    local any = TipAny()
    local showDone = CompletedMaterialHighlightOn()
    local byWrit = ns.QuestsForWrits and ns.QuestsForWrits() or nil
    local req = 0
    local done = 0
    -- Pass 1: incomplete "Required for:" (tips stay independent of related-highlight toggle).
    for _, order in ipairs(ns.WRITS) do
        if order.item == itemID and not ns.WritDone(order, byWrit) then
            local engaged = ns.IncompleteWritEngagement and ns.IncompleteWritEngagement(order, byWrit)
            if any or engaged then
                if req == 0 then
                    tip:AddLine("CrateClerk", 0.77, 0.63, 0.35)
                    tip:AddLine("Required for:", 1, 0.92, 0.45)
                end
                req = req + 1
                AddWritPriceDoubleLine(tip, order)
            end
        end
    end
    -- Pass 2: completed writs when Highlight items for completed writs is on.
    if showDone then
        for _, order in ipairs(ns.WRITS) do
            if order.item == itemID and ns.WritDone(order, byWrit) then
                if done == 0 then
                    if req == 0 then
                        tip:AddLine("CrateClerk", 0.77, 0.63, 0.35)
                    end
                    tip:AddLine("Completed:", GREEN[1], GREEN[2], GREEN[3])
                end
                done = done + 1
                AddWritPriceDoubleLine(tip, order)
            end
        end
    end
end

-- Writ item tip (bags/bank/link): Blizzard header is the writ name — do not print order.title.
-- Status line with colon, then required delivery item on the next line.
-- Net reward for item writ tips comes from AddWritTip when tipReward / tipPrices / tipMath
-- (or Shift) opens that block; this path is status-only so it does not duplicate that line.
function ns.AddWritOwnedTip(tip, order)
    if not (tip and order) then return end
    if ns.WritDone(order) then
        local c = GREEN
        tip:AddLine("Completed", c[1], c[2], c[3])
        return
    end
    local where = ns.WritRequiredItemWhere and ns.WritRequiredItemWhere(order)
    local c = RED
    local prefix = "Missing the required item:"
    if where == "bags" then
        c = YELLOW
        prefix = "Required item is in the bags:"
    elseif where == "bank" then
        c = ORANGE
        prefix = "Required item is in the bank:"
    end
    tip:AddLine(prefix, c[1], c[2], c[3])
    if order.item then
        local itemText = (ns.ItemLink and ns.ItemLink(order.item, order.label))
            or (ns.ItemLabel and ns.ItemLabel(order.item, order.label))
            or order.label
        if itemText and tostring(itemText) ~= tostring(order.title) then
            -- Missing / bags / bank: link + required-item AH price (same book as elsewhere).
            local copper = ns.PriceOf and ns.PriceOf(order.item) or nil
            local right = (copper and copper > 0 and ns.Coins and ns.Coins(copper)) or ""
            tip:AddDoubleLine(tostring(itemText), right, 1, 0.92, 0.45, 1, 1, 1)
        end
    end
end

function ns.HookWritTipsAndTints()
    HookButtonUpdate()
    RebuildTintCache()
end

