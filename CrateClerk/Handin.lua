-- Secure Fill crate / Stamp receipt button, and automatic crate / receipt hand-in.
-- Auto: sealed Waylaid crate quests + Crate Return (Notarized Shipping Container) only.
-- Both paths chain via ScheduleContinue after each reward (receipts need the delay).
-- Never auto hand-in Craftsman's Writs or Shipping Label (98247/98248).
local ADDON, ns = ...

local format = string.format
local button
local WARN_FOR, TAP_FOR = 15, 0.5

-- Verified Forever crate hand-in questIDs. 91903 was missing in-client and is not hardcoded;
-- unknown matching crate quests are learned into CrateClerkDB.crateQuestIDs.
-- 93862 = Crate Return (turn in item 262917 Notarized Shipping Container after Stamp receipt).
local CRATE_QUEST_IDS = {
    [91899] = true, [91900] = true, [91901] = true, [91902] = true,
    [91904] = true, [91905] = true, [91906] = true, [91907] = true,
    [93862] = true,
}

-- Title patterns used only to discover/learn unknown crate questIDs (not Shipping Label / writs).
local CRATE_TITLE = { "Sealed Crate", "Crate Return", "Shipping Container", "Notarized" }

local function TitleLooksLikeCrate(title)
    if type(title) ~= "string" then return false end
    if title == "Shipping Label" or title:find("Shipping Label", 1, true) then return false end
    for _, piece in ipairs(CRATE_TITLE) do
        if title:find(piece, 1, true) then return true end
    end
end

-- Writ quests are never auto-handed-in (learned map + title). Shift does not enable them.
local function IsWritQuest(questID, title)
    questID = tonumber(questID)
    if questID and ns.db and ns.db.learned and ns.db.learned[questID] ~= nil then
        return true
    end
    if type(title) == "string" then
        if title:find("Craftsman's Writ", 1, true) then return true end
        if title:find("Craftsmans Writ", 1, true) then return true end
    end
    return false
end

local function ScrubWritIDsFromCrateBag()
    local bag = ns.db and ns.db.crateQuestIDs
    local learned = ns.db and ns.db.learned
    if not bag or not learned then return end
    for questID in pairs(bag) do
        if learned[questID] ~= nil then bag[questID] = nil end
    end
end

local function IsCrateReturn(questID, title)
    questID = tonumber(questID)
    if questID and questID == (ns.CRATE_RETURN_QUEST or 93862) then return true end
    if type(title) == "string" then
        if title:find("Crate Return", 1, true) then return true end
        if title:find("Notarized", 1, true) then return true end
    end
    return false
end

local function HasNotarizedContainer()
    local id = ns.NOTARIZED_ITEM or 262917
    return (ns.CountItem(id) or 0) > 0
end

local function IsKnownCrateQuestID(questID)
    questID = tonumber(questID)
    if not questID then return false end
    if IsWritQuest(questID) then return false end
    if CRATE_QUEST_IDS[questID] then return true end
    local bag = ns.db and ns.db.crateQuestIDs
    return bag and bag[questID] and true or false
end

local function LearnCrateQuestID(questID, title)
    questID = tonumber(questID)
    if not questID or IsWritQuest(questID, title) then return end
    if IsKnownCrateQuestID(questID) then return end
    if not TitleLooksLikeCrate(title) then return end
    ns.db.crateQuestIDs = ns.db.crateQuestIDs or {}
    ns.db.crateQuestIDs[questID] = true
end

local function ShouldHandIn(questID, title)
    ScrubWritIDsFromCrateBag()
    if IsWritQuest(questID, title) then return false end
    if IsKnownCrateQuestID(questID) then return true end
    if questID and TitleLooksLikeCrate(title) then
        LearnCrateQuestID(questID, title)
        return true
    end
    -- QUEST_GREETING / DETAIL paths may lack questID; title bootstrap only for known crate phrases.
    if not questID and TitleLooksLikeCrate(title) then return true end
    return false
end

-- Active gossip entries may stay not-isComplete until the progress frame opens (Crate Return).
local function ShouldSelectActive(questID, title, isComplete)
    if not ShouldHandIn(questID, title) then return false end
    if isComplete then return true end
    if IsCrateReturn(questID, title) then return true end
    if HasNotarizedContainer() and TitleLooksLikeCrate(title) then return true end
    return false
end

local function QuestPickScore(questID, title)
    -- Prefer notarized / Crate Return when the stamped container is in bags.
    if HasNotarizedContainer() and IsCrateReturn(questID, title) then return 2 end
    if ShouldHandIn(questID, title) then return 1 end
    return 0
end

local function CurrentQuestID()
    if GetQuestID then
        local id = GetQuestID()
        if id and id > 0 then return id end
    end
end

local function HandInEnabled()
    return ns.db and ns.db.autoHandIn and not IsShiftKeyDown()
end

-- After a reward, sealed crates often re-fire GOSSIP_SHOW with the next complete
-- quest. Crate Return (notarized / receipt stamp) can lag: bag counts and the
-- available-quest list update a beat later, so one hand-in would stop the chain.
-- Reuse the same gossip/greeting picker after a short delay for both paths.
local CONTINUE_AFTER = 0.4
local continuePending, rewardLockedUntil = false, 0
local OnQuestEvent

local function FrameShown(frame)
    return frame and frame.IsShown and frame:IsShown()
end

local function ProcessGossip()
    if not C_GossipInfo then return false end
    local bestActive, bestActiveScore
    for _, quest in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
        LearnCrateQuestID(quest.questID, quest.title)
        if quest.questID and ShouldSelectActive(quest.questID, quest.title, quest.isComplete) then
            local score = QuestPickScore(quest.questID, quest.title)
            if score > 0 and (not bestActiveScore or score > bestActiveScore) then
                bestActive, bestActiveScore = quest.questID, score
            end
        end
    end
    if bestActive then
        C_GossipInfo.SelectActiveQuest(bestActive)
        return true
    end
    local bestAvail, bestAvailScore
    for _, quest in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
        LearnCrateQuestID(quest.questID, quest.title)
        if quest.questID and ShouldHandIn(quest.questID, quest.title) then
            local score = QuestPickScore(quest.questID, quest.title)
            if score > 0 and (not bestAvailScore or score > bestAvailScore) then
                bestAvail, bestAvailScore = quest.questID, score
            end
        end
    end
    if bestAvail then
        C_GossipInfo.SelectAvailableQuest(bestAvail)
        return true
    end
    return false
end

local function ProcessGreeting()
    local bestActiveIdx, bestActiveScore
    for i = 1, (GetNumActiveQuests and GetNumActiveQuests()) or 0 do
        local title, complete = GetActiveTitle(i)
        if ShouldSelectActive(nil, title, complete) then
            local score = QuestPickScore(nil, title)
            if score > 0 and (not bestActiveScore or score > bestActiveScore) then
                bestActiveIdx, bestActiveScore = i, score
            end
        end
    end
    if bestActiveIdx then
        SelectActiveQuest(bestActiveIdx)
        return true
    end
    local bestAvailIdx, bestAvailScore
    for i = 1, (GetNumAvailableQuests and GetNumAvailableQuests()) or 0 do
        local title = GetAvailableTitle(i)
        if ShouldHandIn(nil, title) then
            local score = QuestPickScore(nil, title)
            if score > 0 and (not bestAvailScore or score > bestAvailScore) then
                bestAvailIdx, bestAvailScore = i, score
            end
        end
    end
    if bestAvailIdx then
        SelectAvailableQuest(bestAvailIdx)
        return true
    end
    return false
end

local function ContinueHandIn()
    if not HandInEnabled() then return end
    if FrameShown(QuestFrame) then
        if FrameShown(QuestFrameRewardPanel) then
            OnQuestEvent("QUEST_COMPLETE")
            return
        end
        if FrameShown(QuestFrameProgressPanel) then
            OnQuestEvent("QUEST_PROGRESS")
            return
        end
        if FrameShown(QuestFrameDetailPanel) then
            OnQuestEvent("QUEST_DETAIL")
            return
        end
        if FrameShown(QuestFrameGreetingPanel) then
            ProcessGreeting()
            return
        end
    end
    if FrameShown(GossipFrame) then
        ProcessGossip()
    end
end

local function ScheduleContinue()
    if continuePending or not HandInEnabled() then return end
    continuePending = true
    local after = (C_Timer and C_Timer.After) and C_Timer.After or function(_, fn) fn() end
    after(CONTINUE_AFTER, function()
        continuePending = false
        local ok, err = pcall(ContinueHandIn)
        if not ok then ns.Say("|cffff4040Hand-in error:|r " .. tostring(err)) end
    end)
end

OnQuestEvent = function(event)
    if not HandInEnabled() then return end
    if event == "GOSSIP_SHOW" then
        ProcessGossip()
    elseif event == "QUEST_GREETING" then
        ProcessGreeting()
    elseif event == "QUEST_DETAIL" then
        local title, questID = GetTitleText(), CurrentQuestID()
        LearnCrateQuestID(questID, title)
        if ShouldHandIn(questID, title) then AcceptQuest() end
    elseif event == "QUEST_PROGRESS" then
        local title, questID = GetTitleText(), CurrentQuestID()
        LearnCrateQuestID(questID, title)
        if ShouldHandIn(questID, title) and IsQuestCompletable() then CompleteQuest() end
    elseif event == "QUEST_COMPLETE" then
        local title, questID = GetTitleText(), CurrentQuestID()
        LearnCrateQuestID(questID, title)
        if ShouldHandIn(questID, title) then
            local choices = GetNumQuestChoices() or 0
            if choices <= 1 then
                local now = GetTime()
                if now < rewardLockedUntil then return end
                rewardLockedUntil = now + 1.5
                GetQuestReward(choices == 1 and 1 or nil)
                -- Next sealed crate / next notarized Crate Return while still at the NPC.
                ScheduleContinue()
            end
        end
    elseif event == "QUEST_FINISHED" or event == "QUEST_TURNED_IN" then
        ScheduleContinue()
    end
end

local questWatch = CreateFrame("Frame")
for _, event in ipairs({
    "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS",
    "QUEST_COMPLETE", "QUEST_FINISHED", "QUEST_TURNED_IN",
}) do
    pcall(questWatch.RegisterEvent, questWatch, event)
end
questWatch:SetScript("OnEvent", function(_, event)
    local ok, err = pcall(OnQuestEvent, event)
    if not ok then ns.Say("|cffff4040Hand-in error:|r " .. tostring(err)) end
end)

local function ButtonTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(self.page == "crates" and "Fill crate" or "Stamp receipt", 1, 1, 1)
    if self.reason then
        GameTooltip:AddLine(self.reason, 1, 0.4, 0.4, true)
    elseif self.page == "crates" and self.fill then
        local fill = self.fill
        GameTooltip:AddLine(format("Fills %s with %dx %s.", fill.crate.fullName or fill.crate.name,
            fill.bundle.count, fill.bundle.label), 1, 0.82, 0, true)
        GameTooltip:AddDoubleLine("Per favor", ns.Coins(fill.each), 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddDoubleLine("Auction house price", ns.Coins(fill.market), 0.8, 0.8, 0.8, 1, 1, 1)
        if fill.warn then
            GameTooltip:AddLine(format("That is %.1fx the cheapest Favor. The first click only warns you. Click again within %d seconds to fill it.",
                fill.ratio, WARN_FOR), 1, 0.5, 0, true)
        end
    else
        GameTooltip:AddLine(format("Puts a %s on %s.", ns.RECEIPT_LABEL, self.crateName or "the best value empty crate"),
            1, 0.82, 0, true)
    end
    if self.page == "receipts" then
        GameTooltip:AddLine("Stamps the held empty crate with the best Receipts-tab Cost per rep.", 0.7, 0.7, 0.7, true)
    end
    GameTooltip:Show()
end

local function EnsureButton()
    if button or InCombatLockdown() then return button end
    local use = CreateFrame("Button", "CrateClerkUse", UIParent, "SecureActionButtonTemplate, UIPanelButtonTemplate")
    use:SetSize(124, 20)
    use:RegisterForClicks("AnyUp", "AnyDown")
    if use.SetMotionScriptsWhileDisabled then use:SetMotionScriptsWhileDisabled(true) end
    use:SetScript("OnEnter", ButtonTip)
    use:SetScript("OnLeave", function() GameTooltip:Hide() end)
    use:SetScript("PreClick", function(self)
        if InCombatLockdown() then return end
        local now = GetTime()
        local allow = true
        if self.page == "crates" and self.fill and self.fill.warn then
            if self.passUntil and now <= self.passUntil then
                allow = true
            elseif self.warnedAt and now - self.warnedAt <= WARN_FOR then
                if now - self.warnedAt < TAP_FOR then
                    allow = false
                else
                    allow = true
                    self.warnedAt, self.passUntil = nil, now + TAP_FOR
                end
            else
                allow = false
                self.warnedAt, self.passUntil = now, nil
                local fill = self.fill
                ns.Say(format("|cffff8000Warning:|r filling %s with %dx %s is %s each, %.1fx the cheapest (%s). Click Fill crate again within %d seconds to do it.",
                    fill.crate.name, fill.bundle.count, fill.bundle.label, ns.Coins(fill.each),
                    fill.ratio, ns.Coins(fill.market), WARN_FOR))
            end
        end
        self:SetAttribute("type", allow and "item" or nil)
    end)
    use:SetScript("PostClick", function(self)
        if InCombatLockdown() then return end
        self:SetAttribute("type", "item")
    end)
    local label = use.GetFontString and use:GetFontString()
    ns.UseButtonFont(label, 11)
    use:Hide()
    button = use
    ns.useButton = use
    if ns.ApplyScale then ns.ApplyScale() end
    return use
end

local function Aim(use, item, bag, slot)
    use:SetAttribute("type", "item")
    use:SetAttribute("item", item)
    use:SetAttribute("target-bag", bag)
    use:SetAttribute("target-slot", slot)
end

local function Park(dock)
    local frame = ns.frame
    if not button or not frame or InCombatLockdown() then return end
    button:ClearAllPoints()
    if dock and frame.clearBtn then
        button:SetParent(frame)
        -- Sit left of AH scan when that button is shown; otherwise left of Clear skips.
        local anchor = (frame.scanBtn and frame.scanBtn:IsShown()) and frame.scanBtn or frame.clearBtn
        button:SetPoint("RIGHT", anchor, "LEFT", -6, 0)
    else
        button:Hide()
        button:SetParent(UIParent)
    end
end

function ns.ParkHandButton()
    Park(false)
end

function ns.PlaceHandButton()
    if button and button:IsShown() and button:GetParent() == ns.frame then
        Park(true)
    end
end

local function SetupReceipt(use)
    use:SetText("Stamp receipt")
    local crate, bag, slot, price = ns.CheapestHeldCrate()
    local owned = ns.CountItem(ns.RECEIPT_ITEM)
    use.crateName = crate and crate.name
    if owned == 0 and not crate then
        use.reason = "You have no " .. ns.RECEIPT_LABEL .. " and no empty crate."
    elseif owned == 0 then
        use.reason = "You have no " .. ns.RECEIPT_LABEL .. ". Buy one from the scribe."
    elseif not crate then
        use.reason = "You have no empty crate in your bags."
    else
        use.reason = nil
        Aim(use, "item:" .. ns.RECEIPT_ITEM, bag, slot)
    end
end

local function SetupCrate(use)
    local fill = ns.BestHeldFill()
    local changed = not (use.fill and fill and use.fill.crate == fill.crate and use.fill.bundle.id == fill.bundle.id
        and use.fill.crateBag == fill.crateBag and use.fill.crateSlot == fill.crateSlot)
    use.fill = fill
    if changed then use.warnedAt, use.passUntil = nil, nil end
    if not fill then
        use.reason = ns.fillReason or "You have no empty crate in your bags."
        use:SetText("Fill crate")
        return
    end
    use.reason = nil
    use:SetText(fill.warn and "|cffff8000Fill crate|r" or "Fill crate")
    Aim(use, format("%d %d", fill.crateBag, fill.crateSlot), fill.fillBag, fill.fillSlot)
end

function ns.UpdateHandButton(page)
    if InCombatLockdown() then return end
    local mode = (page == "crates" or page == "receipts") and page or nil
    if not mode then
        if button then button:Hide() end
        return
    end
    local use = EnsureButton()
    if not use then return end
    if use:GetParent() ~= ns.frame then Park(true) end
    if use.page ~= mode then use.warnedAt, use.passUntil = nil, nil end
    use.page = mode
    if mode == "receipts" then SetupReceipt(use) else SetupCrate(use) end
    if use.reason then
        use:SetAttribute("type", nil)
        use:SetAttribute("target-bag", nil)
        use:SetAttribute("target-slot", nil)
        use:Disable()
    else
        use:Enable()
    end
    use:Show()
end
