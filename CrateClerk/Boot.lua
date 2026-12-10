-- Saved data, slash commands, and login events.
local ADDON, ns = ...

local DEFAULT_SOURCE = "dbrecent"
local LOGO = "Interface\\AddOns\\CrateClerk\\media\\Logo"

local function Fresh()
    return {
        priceSource = DEFAULT_SOURCE,
        tipReward = true,
        tipPrices = false,
        tipMath = false,
        listedOnly = true,
        page = "crates",
        goal = 100,
        goalKind = "favor",
        planWrits = true,
        planReceipts = true,
        planBalance = true,
        planIgnoreBags = true,
        planIgnoreBank = false,
        planWritDupes = false,
        planRestock = false,
        nativePrices = {},
        nativeScanDone = false,
        nativeScanAt = 0,
        nativeReplicateAt = 0,
        autoHandIn = true,
        legacyRep = false,
        scale = 1,
        debug = false,
        minimapAngle = 220,
        sort = { crates = "each", writs = "each", receipts = "each" },
        sortAsc = {},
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

local function InitDB()
    CrateClerkDB = CrateClerkDB or {}
    FillDefaults(CrateClerkDB, Fresh())
    ns.db = CrateClerkDB
    MigrateIdKeys(ns.db)
    ns.DropExpiredWrits()
end

local function Help()
    ns.Say("Commands:")
    ns.Say("/clerk - open or close the window")
    ns.Say("/clerk best [n] - print the n best crate fills")
    ns.Say("/clerk source <TSM price> - for example dbmarket, or reset")
    ns.Say("/clerk reward <rank> <plain|made> <favor> [silver]")
    ns.Say("/clerk reward reset - clear reward corrections")
    ns.Say("/clerk scan - mark writs turned in today")
    ns.Say("/clerk debug - print writ turn-in matching")
    ns.Say("/clerk tsmdebug - list TSM search boxes")
    ns.Say("/clerk tsmbox <name> - force a TSM search box, or reset")
    ns.Say("/clerk diplomat - probe Legacy Diplomat talent (rank/5)")
        ns.Say("Shift-click a row to search the AH (if open) or link it in chat; Ctrl-click links the related item. Use Search all in TSM on Plan for TSM Shopping.")
end

-- Forever-confirmed (Makar 2026-12-10): Diplomat = Legacy tree 1189 (Resourcefulness),
-- node 110314, max 5. Rank = C_Traits.GetNodeInfo(...).activeRank (0 = unlearned).
local DIPLOMAT_TREE = 1189
local DIPLOMAT_NODE = 110314
local DIPLOMAT_SPELL = 1225485
local DIPLOMAT_MAX = 5

local function ProbeDiplomat()
    local T = C_Traits
    if T and T.GetConfigIDByTreeID and T.GetNodeInfo then
        local okCfg, configID = pcall(T.GetConfigIDByTreeID, DIPLOMAT_TREE)
        if okCfg and configID then
            local okInfo, info = pcall(T.GetNodeInfo, configID, DIPLOMAT_NODE)
            if okInfo and type(info) == "table" then
                local rank = tonumber(info.activeRank) or 0
                local maxR = tonumber(info.maxRanks) or DIPLOMAT_MAX
                ns.Say(string.format(
                    "Diplomat: %s — %d/%d (tree %d node %d config %s)",
                    rank > 0 and "yes" or "no",
                    rank,
                    maxR,
                    DIPLOMAT_TREE,
                    DIPLOMAT_NODE,
                    tostring(configID)
                ))
                return
            end
        end
    end
    local has = type(IsPlayerSpell) == "function" and IsPlayerSpell(DIPLOMAT_SPELL)
    ns.Say(string.format(
        "Diplomat: %s — rank unknown (IsPlayerSpell %d; C_Traits unavailable)",
        has and "yes" or "no",
        DIPLOMAT_SPELL
    ))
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
    elseif command == "debug" then
        ns.db.debug = not ns.db.debug
        ns.Say("Turn-in debug: " .. (ns.db.debug and "on" or "off"))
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

local watch = CreateFrame("Frame")
watch:RegisterEvent("ADDON_LOADED")
watch:SetScript("OnEvent", function(self, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        InitDB()
        ns.HookItemTips()
        self:UnregisterEvent("ADDON_LOADED")
        self:RegisterEvent("PLAYER_LOGIN")
        self:RegisterEvent("BAG_UPDATE_DELAYED")
        self:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
        self:RegisterEvent("PLAYER_LEVEL_UP")
        self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        self:RegisterEvent("UPDATE_FACTION")
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        for _, name in ipairs({ "QUEST_COMPLETE", "QUEST_TURNED_IN", "QUEST_DATA_LOAD_RESULT", "QUEST_ACCEPTED", "QUEST_REMOVED" }) do
            pcall(self.RegisterEvent, self, name)
        end
        return
    end
    if not ns.db then return end
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        CreateMinimapButton()
        ns.ScanWritItems()
        C_Timer.After(5, function()
            if ns.PriceBook() == "Native" and not ns.HasNativePrices() then
                ns.Say("|cffff8a80No saved AH prices yet. Open the auction house and run AH scan, or enable TSM / Auctionator.|r")
            end
            ns.CheckWritsToday(false)
            -- Background writ questID learning (no user slash). Crate questIDs learn in Handin.
            if ns.KnownWritCount() < #ns.WRITS then
                ns.LearnWritQuestRange(ns.QUEST_SCAN_MIN, ns.QUEST_SCAN_MAX, true)
            end
        end)
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        local id = tonumber(arg1)
        if ns.NoteWritItem(id) then
            ns.Refresh()
        elseif id and (ns.crateByID[id] or ns.writByItemID[id]) then
            ns.Refresh()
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
        ns.Refresh()
    elseif event == "BAG_UPDATE_DELAYED" then
        -- Skip full redraw while Get from bank is mid-run; withdraw refreshes when it settles.
        if ns.BankMoveActive and ns.BankMoveActive() then return end
        ns.Refresh()
    elseif event == "QUEST_REMOVED" or event == "PLAYER_REGEN_ENABLED"
        or event == "CURRENCY_DISPLAY_UPDATE"
        or event == "PLAYER_LEVEL_UP" or event == "UPDATE_FACTION" then
        ns.Refresh()
    end
end)
