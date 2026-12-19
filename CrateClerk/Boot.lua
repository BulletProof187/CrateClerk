-- Saved data, slash commands, and login events.
local ADDON, ns = ...

-- TSM custom-price string for DBRecent (not DBMarket / min buyout).
local DEFAULT_SOURCE = "dbrecent"
ns.DEFAULT_PRICE_SOURCE = DEFAULT_SOURCE
local LOGO = "Interface\\AddOns\\CrateClerk\\media\\Logo"

local function Fresh()
    return {
        priceSource = DEFAULT_SOURCE,
        tipReward = true,
        tipPrices = false,
        tipMath = false,
        tipRank = true,
        tipAnyIncompleteWrit = false,
        tintBagBank = true,
        highlightCompletedWrits = false,
        -- High value writs sparkle (Tips.lua bag sparkle reads these).
        sparkleEnabled = false,
        sparkleMode = "top", -- "top" | "net"
        sparkleTopPct = 25,
        -- Net-profit sparkle threshold in copper (default 30s). Legacy gold/silver keys migrated in InitDB.
        sparkleNetCopper = 3000,
        sparkleNetGold = 0,
        sparkleNetSilver = 30,
        listedOnly = true,
        showCompletedWrits = false,
        splashHideUntil = nil,
        -- News window: include z-patch tabs (2.0.1) when true.
        showMinorPatches = false,
        page = "crates",
        recipeProf = "Alchemy",
        goal = 100,
        goalKind = "favor",
        planWrits = true,
        planReceipts = true,
        planBalance = true,
        planIgnoreBags = true,
        planIgnoreBank = false,
        planForceOwnedWrits = false,
        planIgnoreOwnedWrits = false,
        planSkipMinorGains = false,
        planWritDupes = false,
        planRestock = false,
        nativePrices = {},
        nativeScanAt = 0,
        nativeReplicateAt = 0,
        autoHandIn = true,
        -- Per-character Diplomat Legacy talent rank (0–5); seeded once via C_Traits.
        diplomatRanks = {},
        diplomatRankSeeded = {},
        scale = 1,
        debug = false,
        minimapAngle = 220,
        -- Last column (each): ascending on all sheet tabs (lowest cost best).
        sort = { crates = "each", writs = "each", receipts = "each" },
        sortAsc = { crates = true, writs = true, receipts = true },
        skip = { crates = {}, writs = {}, receipts = {} },
        done = {},
        learned = {},
        crateQuestIDs = {},
        rewardFixes = {},
    }
end

local function FillDefaults(saved, defaults)
    for key, value in pairs(defaults) do
        if saved[key] == nil then
            if type(value) == "table" then
                saved[key] = {}
                FillDefaults(saved[key], value)
            else
                saved[key] = value
            end
        elseif type(value) == "table" and type(saved[key]) == "table" then
            FillDefaults(saved[key], value)
        end
    end
end

-- One-shot: title / string keys -> real writ itemIDs in skip, done, and learned.
local function MigrateIdKeys(db)
    if db.idKeys then return end
    local byTitle = {}
    for _, order in ipairs(ns.WRITS or {}) do
        local id = order.staticID
        if id then byTitle[order.title] = id end
    end
    local function Resolve(key)
        local asNumber = tonumber(key)
        if asNumber and ns.writByItemID and ns.writByItemID[asNumber] then return asNumber end
        return byTitle[key]
    end

    if db.skip and db.skip.writs then
        local neu = {}
        for key, on in pairs(db.skip.writs) do
            if on then
                local id = Resolve(key)
                if id then neu[id] = true end
            end
        end
        db.skip.writs = neu
    end

    for char, book in pairs(db.done or {}) do
        if type(book) == "table" then
            local neu = {}
            for key, untilWhen in pairs(book) do
                local id = Resolve(key)
                if id then neu[id] = untilWhen end
            end
            db.done[char] = neu
        end
    end

    for questID, value in pairs(db.learned or {}) do
        if type(value) == "string" then
            db.learned[questID] = byTitle[value]
        end
    end

    db.idKeys = 1
end

-- Favor and Reputation used to share db.goal. Copy that number once into both aims.
local function MigratePlanAims(db)
    if db.planFavorAim ~= nil or db.planRepAim ~= nil then return end
    local goal = tonumber(db.goal)
    if goal and goal > 0 then
        db.planFavorAim = goal
        db.planRepAim = goal
    end
end

local function MigrateMoneyFields(db)
    if db.planBudgetCopper == nil and db.planBudgetGold ~= nil then
        local gold = tonumber(db.planBudgetGold)
        if gold and gold > 0 then db.planBudgetCopper = math.floor(gold * 10000 + 0.5) end
    end
    if db.sparkleNetCopper == nil then
        local gold = tonumber(db.sparkleNetGold) or 0
        local silver = tonumber(db.sparkleNetSilver) or 30
        if gold < 0 then gold = 0 end
        if silver < 0 then silver = 0 end
        db.sparkleNetCopper = math.floor(gold * 10000 + silver * 100 + 0.5)
    end
end

local function InitDB()
    CrateClerkDB = CrateClerkDB or {}
    FillDefaults(CrateClerkDB, Fresh())
    ns.db = CrateClerkDB
    MigrateIdKeys(ns.db)
    MigrateMoneyFields(ns.db)
    MigratePlanAims(ns.db)
    -- Writs are one-time: drop legacy daily-expiry "turned in today" timestamps.
    if ns.ClearLegacyWritDone then ns.ClearLegacyWritDone(ns.db) end
end

local function Help()
    ns.Say("Commands:")
    ns.Say("/clerk - open or close the window")
    ns.Say("/clerk best [n] - print the n best crate fills")
    ns.Say("/clerk source <TSM price> - for example dbrecent (default), dbmarket, or reset")
    ns.Say("/clerk reward <rank> <plain|made> <favor> [silver]")
    ns.Say("/clerk reward reset - clear reward corrections")
    ns.Say("/clerk scan - refresh which writs this character has completed")
    ns.Say("/clerk news - show the latest significant-update notes")
    ns.Say("/clerk debug - print writ turn-in matching")
    ns.Say("/clerk perf - last bag/tint refresh timings")
    ns.Say("/clerk tsmdebug - list TSM search boxes")
    ns.Say("/clerk tsmbox <name> - force a TSM search box, or reset")
    ns.Say("/clerk diplomat - probe Legacy Diplomat talent (rank/5)")
    ns.Say("/clerk slotted [itemID] - list equipped bags, bank bags, and writ gear vs the bag walk")
    ns.Say("Shift-click a row to search the AH (if open) or link it in chat; Ctrl-click links the related item. Use Search all in TSM on Plan for TSM Shopping.")
end

-- Probe kept: live C_Traits rank vs Options field (ns.DiplomatRank).
local DIPLOMAT_SPELL = 1225485

local function ProbeDiplomat()
    local live = ns.ReadDiplomatRank and ns.ReadDiplomatRank()
    local opted = ns.DiplomatRank and ns.DiplomatRank() or 0
    if live ~= nil then
        ns.Say(string.format(
            "Diplomat: live %d/5 (tree 1189 node 110314); Options field %d/5 (+%d%% rep)",
            live, opted, opted * 2
        ))
        return
    end
    local has = type(IsPlayerSpell) == "function" and IsPlayerSpell(DIPLOMAT_SPELL)
    ns.Say(string.format(
        "Diplomat: Options field %d/5 (+%d%%); live unread (IsPlayerSpell %s)",
        opted, opted * 2, has and "yes" or "no"
    ))
end

-- Forever Legacy UI close is unconfirmed as a named event; hook LegacySystemFrame OnHide
-- (Blizzard_LegacySystem). TRAIT_CONFIG_UPDATED fires on commit, not specifically on close.
local function HookLegacySystemClose()
    local frame = _G.LegacySystemFrame
    if not frame or frame.CrateClerkDiplomatHide then return frame ~= nil end
    frame.CrateClerkDiplomatHide = true
    frame:HookScript("OnHide", function()
        -- Next frame so committed trait ranks are visible to GetNodeInfo.
        C_Timer.After(0, function()
            if ns.SyncDiplomatRankFromTraits then
                ns.SyncDiplomatRankFromTraits(true)
            end
        end)
    end)
    return true
end

local function EnsureLegacyCloseHook()
    if HookLegacySystemClose() then return end
    if C_AddOns and C_AddOns.LoadAddOn then
        pcall(C_AddOns.LoadAddOn, "Blizzard_LegacySystem")
    elseif LoadAddOn then
        pcall(LoadAddOn, "Blizzard_LegacySystem")
    end
    HookLegacySystemClose()
end

local function PrintBest(limit)
    local rows = ns.CrateRows()
    table.sort(rows, function(a, b)
        if a.each and b.each then return a.each < b.each end
        return a.each ~= nil
    end)
    ns.Say("Best crate fills:")
    local shown = 0
    for _, row in ipairs(rows) do
        if row.each and row.best then
            shown = shown + 1
            ns.Say(string.format("%d. %s - %s each (buy %dx %s for %s)", shown, row.crate.name,
                ns.Coins(row.each), row.best.count, row.best.label, ns.Coins(row.best.cost)))
            if shown >= limit then break end
        end
    end
    if shown == 0 then
        local book = ns.PriceBook()
        ns.Say(book and ("No priced crates in " .. book .. " yet.") or
            "CrateClerk has no prices until TradeSkillMaster or Auctionator is enabled.")
    end
end

local function RankName(text)
    if not text then return nil end
    local rank = text:sub(1, 1):upper() .. text:sub(2):lower()
    if ns.RANK[rank] then return rank end
end

SLASH_CRATECLERK1 = "/clerk"
SLASH_CRATECLERK2 = "/crateclerk"
SlashCmdList.CRATECLERK = function(message)
    if not ns.db then return end
    message = strtrim(message or "")
    local command, rest = message:match("^(%S*)%s*(.-)$")
    command = (command or ""):lower()
    if command == "" then
        ns.Toggle()
    elseif command == "best" then
        PrintBest(tonumber(rest) or 5)
    elseif command == "source" then
        if rest == "" then
            ns.Say("TSM price: " .. ns.db.priceSource)
        elseif rest:lower() == "reset" then
            ns.db.priceSource = DEFAULT_SOURCE
            ns.Say("TSM price reset to " .. DEFAULT_SOURCE)
            ns.Refresh()
        else
            if TSM_API and TSM_API.IsCustomPriceValid then
                local ok, valid, err = pcall(TSM_API.IsCustomPriceValid, rest)
                if ok and not valid then
                    ns.Say("TSM rejected that price: " .. tostring(err))
                    return
                end
            end
            ns.db.priceSource = rest
            ns.Say("TSM price set to " .. rest)
            ns.Refresh()
        end
    elseif command == "reward" then
        if rest:lower() == "reset" then
            wipe(ns.db.rewardFixes)
            ns.Say("Reward corrections cleared.")
            ns.Refresh()
            return
        end
        local rankText, kindText, favor, silver = rest:match("^(%a+)%s+(%a+)%s+(%d+)%s*([%d%.]*)$")
        local rank = RankName(rankText)
        local kind = kindText and kindText:lower()
        if kind == "raw" then kind = "plain" elseif kind == "crafted" then kind = "made" end
        if not (rank and (kind == "plain" or kind == "made")) then
            ns.Say("Usage: /clerk reward <apprentice|journeyman|expert|artisan> <plain|made> <favor> [silver]")
            return
        end
        ns.db.rewardFixes[rank] = ns.db.rewardFixes[rank] or {}
        ns.db.rewardFixes[rank][kind] = {
            favor = tonumber(favor),
            coin = tonumber(silver) and math.floor(tonumber(silver) * 100 + 0.5) or nil,
        }
        ns.Say(string.format("%s %s crates now give %s Favor%s.", rank, kind, favor,
            tonumber(silver) and (" + " .. silver .. "s") or ""))
        ns.Refresh()
    elseif command == "scan" then
        ns.CheckWritsToday(true)
    elseif command == "news" then
        if ns.ShowNews then ns.ShowNews() else ns.Say("Release notes are unavailable.") end
    elseif command == "debug" then
        ns.db.debug = not ns.db.debug
        ns.Say("Turn-in debug: " .. (ns.db.debug and "on" or "off"))
    elseif command == "perf" then
        local tintMs = ns.LastTintRebuildMs and ns.LastTintRebuildMs() or 0
        local bagMs = ns.LastBagRefreshMs and ns.LastBagRefreshMs() or 0
        ns.Say(string.format("Last bag refresh %.1f ms; last tint rebuild %.1f ms (window %s).",
            bagMs, tintMs, (ns.frame and ns.frame:IsShown()) and "open" or "closed"))
    elseif command == "tsmdebug" then
        ns.ListShoppingBoxes()
    elseif command == "tsmbox" then
        if rest == "" or rest:lower() == "reset" then
            ns.db.tsmBox = nil
            ns.Say("TSM search box reset.")
        else
            ns.db.tsmBox = rest
            ns.Say("TSM search box forced to " .. rest)
        end
    elseif command == "diplomat" then
        ProbeDiplomat()
    elseif command == "slotted" then
        local id = tonumber((rest:match("^(%d+)") or ""))
        local rows = ns.EquippedOwnedRows and ns.EquippedOwnedRows() or {}
        local groups = {
            { key = "bag", title = "Equipped bags:" },
            { key = "reagent", title = "Equipped reagent bag:" },
            { key = "bankbag", title = "Bank bags (open the bank to read these):" },
            { key = "gear", title = "Worn writ catalog gear:" },
        }
        for _, group in ipairs(groups) do
            ns.Say(group.title)
            local any
            for _, row in ipairs(rows) do
                if row.kind == group.key then
                    any = true
                    local name = ns.ItemLabel(row.id) or ("item:" .. row.id)
                    ns.Say(string.format(
                        "  slot %d: %s x%d (id %d)",
                        row.inv, name, row.count or 1, row.id
                    ))
                end
            end
            if not any then ns.Say("  (none)") end
        end
        if not id then
            ns.Say("Optional: /clerk slotted <itemID> compares C_Item.GetItemCount vs the bag walk.")
            return
        end
        local plain, withBank = 0, 0
        if C_Item and C_Item.GetItemCount then
            plain = C_Item.GetItemCount(id) or 0
            withBank = C_Item.GetItemCount(id, true) or 0
        elseif GetItemCount then
            plain = GetItemCount(id) or 0
            withBank = GetItemCount(id, true) or 0
        end
        local bags, bank = ns.CountStock(id, true)
        ns.Say(string.format(
            "Item %d: GetItemCount=%d bankFlag=%d | walk bags=%d bank=%d total=%d",
            id, plain, withBank, bags or 0, bank or 0, (bags or 0) + (bank or 0)
        ))
        for _, row in ipairs(rows) do
            if row.id == id then
                ns.Say(string.format(
                    "That id is equipped in slot %d (%s) and stays out of the walk.",
                    row.inv, row.kind
                ))
            end
        end
    else
        Help()
    end
end

-- Round minimap toggle (logo + TrackingBorder ring). Drag to reposition around the minimap.
local function PlaceMinimapButton(btn)
    if not btn or not Minimap then return end
    local angle = (ns.db and ns.db.minimapAngle) or 220
    local rad = math.rad(angle)
    local radius = (Minimap:GetWidth() / 2) + 5
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(rad) * radius, math.sin(rad) * radius)
end

local function CreateMinimapButton()
    if ns.minimapButton or not Minimap then return end
    local btn = CreateFrame("Button", "CrateClerkMinimapButton", Minimap)
    btn:SetSize(32, 32)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel((Minimap:GetFrameLevel() or 0) + 8)
    btn:RegisterForClicks("AnyUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local icon = btn:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 1, -1)
    icon:SetTexture(LOGO)
    if icon.SetMask then
        pcall(icon.SetMask, icon, "Interface\\CharacterFrame\\TempPortraitAlphaMask")
    end
    btn.icon = icon

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("CrateClerk")
        GameTooltip:AddLine("Left-click to open or close.", 0.9, 0.9, 0.9, true)
        GameTooltip:AddLine("Drag to move around the minimap.", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    btn:SetScript("OnClick", function(self, mouse)
        if self.suppressClick then
            self.suppressClick = nil
            return
        end
        if mouse == "LeftButton" then
            ns.Toggle()
        end
    end)
    btn:SetScript("OnDragStart", function(self)
        self:LockHighlight()
        self:SetScript("OnUpdate", function(me)
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            cx, cy = cx / scale, cy / scale
            local angle = math.deg(math.atan2(cy - my, cx - mx))
            if ns.db then ns.db.minimapAngle = angle end
            PlaceMinimapButton(me)
        end)
    end)
    btn:SetScript("OnDragStop", function(self)
        self:UnlockHighlight()
        self:SetScript("OnUpdate", nil)
        PlaceMinimapButton(self)
        self.suppressClick = true
    end)

    ns.minimapButton = btn
    PlaceMinimapButton(btn)
    btn:Show()
end

local bagRefreshQueued
local lastBagRefreshMs = 0

function ns.LastBagRefreshMs()
    return lastBagRefreshMs
end

-- Coalesce bag storms (craft / move / consume) into one deferred tint+window pass.
local function ScheduleBagRefresh(reason)
    if ns.BankMoveActive and ns.BankMoveActive() then return end
    if bagRefreshQueued then return end
    bagRefreshQueued = true
    local after = (C_Timer and C_Timer.After) and C_Timer.After or function(_, fn) fn() end
    after(0.3, function()
        bagRefreshQueued = false
        if ns.BankMoveActive and ns.BankMoveActive() then return end
        local t0 = debugprofilestop and debugprofilestop() or nil
        if ns.RefreshItemTints then ns.RefreshItemTints(true) end
        -- Refresh() already no-ops when the main window is hidden (no TSM/price work).
        if ns.Refresh then ns.Refresh() end
        if t0 and debugprofilestop then
            lastBagRefreshMs = debugprofilestop() - t0
            if ns.db and ns.db.debug then
                ns.Say(string.format("|cffb0b0b0Bag refresh (%.1f ms, %s)|r",
                    lastBagRefreshMs, reason or "bag"))
            end
        end
    end)
end

local watch = CreateFrame("Frame")
watch:RegisterEvent("ADDON_LOADED")
watch:SetScript("OnEvent", function(self, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if arg1 == "Blizzard_LegacySystem" then
            HookLegacySystemClose()
            return
        end
        if arg1 ~= ADDON then return end
        InitDB()
        ns.HookItemTips()
        if ns.HookWritTipsAndTints then ns.HookWritTipsAndTints() end
        -- Keep ADDON_LOADED registered for Blizzard_LegacySystem (load-on-demand) OnHide hook.
        self:RegisterEvent("PLAYER_LOGIN")
        self:RegisterEvent("BAG_UPDATE_DELAYED")
        self:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
        self:RegisterEvent("PLAYER_LEVEL_UP")
        self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        self:RegisterEvent("UPDATE_FACTION")
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        for _, name in ipairs({ "QUEST_COMPLETE", "QUEST_TURNED_IN", "QUEST_DATA_LOAD_RESULT", "QUEST_ACCEPTED", "QUEST_REMOVED", "BANKFRAME_OPENED" }) do
            pcall(self.RegisterEvent, self, name)
        end
        return
    end
    if not ns.db then return end
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        CreateMinimapButton()
        ns.ScanWritItems()
        EnsureLegacyCloseHook()
        -- Seed Diplomat rank once traits are available (first login per character only).
        C_Timer.After(1, function()
            if ns.EnsureDiplomatRankSeeded then
                ns.EnsureDiplomatRankSeeded()
                if ns.SyncOptions then ns.SyncOptions() end
                ns.Refresh()
            end
            EnsureLegacyCloseHook()
        end)
        C_Timer.After(5, function()
            if ns.PriceBook() == "Native" and not ns.HasNativePrices() then
                ns.Say("|cffff8a80No saved AH prices yet. Open the AH and run AH scan, or enable TSM / Auctionator.|r")
            end
            ns.CheckWritsToday(false)
            -- Background writ questID learning (no user slash). Crate questIDs learn in Handin.
            if ns.KnownWritCount() < #ns.WRITS then
                ns.LearnWritQuestRange(ns.QUEST_SCAN_MIN, ns.QUEST_SCAN_MAX, true)
            end
            if ns.ShowSplash then ns.ShowSplash(false) end
        end)
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        local id = tonumber(arg1)
        if ns.NoteWritItem(id) then
            ns.Refresh()
        elseif id and (ns.crateByID[id] or ns.writByItemID[id]) then
            ns.Refresh()
        elseif id and ns.RecipeCatalogHas and ns.RecipeCatalogHas(id) then
            if ns.RefreshRecipes then ns.RefreshRecipes() end
        end
    elseif event == "QUEST_COMPLETE" then
        ns.NoteQuestTitle(GetTitleText and GetTitleText() or nil)
    elseif event == "QUEST_TURNED_IN" then
        ns.OnQuestTurnedIn(arg1)
    elseif event == "QUEST_DATA_LOAD_RESULT" then
        ns.OnQuestData(arg1, arg2)
    elseif event == "PLAYER_REGEN_DISABLED" then
        if ns.ParkHandButton then ns.ParkHandButton() end
    elseif event == "QUEST_ACCEPTED" then
        -- Forever may pass (questLogIndex, questID) or (questID).
        local questID = tonumber(arg2) or tonumber(arg1)
        if ns.OnQuestAccepted then ns.OnQuestAccepted(questID) end
        if ns.InvalidateQuestWritCache then ns.InvalidateQuestWritCache() end
        ns.Refresh()
        if ns.RefreshItemTints then ns.RefreshItemTints() end
    elseif event == "BAG_UPDATE_DELAYED" then
        ScheduleBagRefresh("bag")
    elseif event == "BANKFRAME_OPENED" then
        if ns.RefreshItemTints then ns.RefreshItemTints() end
    elseif event == "QUEST_REMOVED" then
        if ns.InvalidateQuestWritCache then ns.InvalidateQuestWritCache() end
        if ns.RefreshItemTints then ns.RefreshItemTints() end
        ns.Refresh()
    elseif event == "PLAYER_REGEN_ENABLED"
        or event == "CURRENCY_DISPLAY_UPDATE"
        or event == "PLAYER_LEVEL_UP" or event == "UPDATE_FACTION" then
        if ns.RefreshItemTints then ns.RefreshItemTints() end
        ns.Refresh()
    end
end)
