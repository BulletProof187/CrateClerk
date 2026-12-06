-- Secure Fill crate / Stamp receipt button, and automatic crate hand-in.
local ADDON, ns = ...

local format = string.format
local button
local WARN_FOR, TAP_FOR = 15, 0.5

local CRATE_QUEST = { "Sealed Crate", "Crate Return", "Shipping Container", "Notarized" }

local function IsCrateQuest(title)
    if type(title) ~= "string" then return false end
    for _, piece in ipairs(CRATE_QUEST) do
        if title:find(piece, 1, true) then return true end
    end
end

local function HandInEnabled()
    return ns.db and ns.db.autoHandIn and not IsShiftKeyDown()
end

local function OnQuestEvent(event)
    if not HandInEnabled() then return end
    if event == "GOSSIP_SHOW" and C_GossipInfo then
        for _, quest in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
            if quest.isComplete and IsCrateQuest(quest.title) then
                C_GossipInfo.SelectActiveQuest(quest.questID)
                return
            end
        end
        for _, quest in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
            if IsCrateQuest(quest.title) then
                C_GossipInfo.SelectAvailableQuest(quest.questID)
                return
            end
        end
    elseif event == "QUEST_GREETING" then
        for i = 1, (GetNumActiveQuests and GetNumActiveQuests()) or 0 do
            local title, complete = GetActiveTitle(i)
            if complete and IsCrateQuest(title) then
                SelectActiveQuest(i)
                return
            end
        end
        for i = 1, (GetNumAvailableQuests and GetNumAvailableQuests()) or 0 do
            if IsCrateQuest(GetAvailableTitle(i)) then
                SelectAvailableQuest(i)
                return
            end
        end
    elseif event == "QUEST_DETAIL" then
        if IsCrateQuest(GetTitleText()) then AcceptQuest() end
    elseif event == "QUEST_PROGRESS" then
        if IsCrateQuest(GetTitleText()) and IsQuestCompletable() then CompleteQuest() end
    elseif event == "QUEST_COMPLETE" then
        if IsCrateQuest(GetTitleText()) then
            local choices = GetNumQuestChoices() or 0
            if choices <= 1 then GetQuestReward(choices == 1 and 1 or nil) end
        end
    end
end

local questWatch = CreateFrame("Frame")
for _, event in ipairs({ "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE" }) do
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
        GameTooltip:AddDoubleLine("Each Favor", ns.Coins(fill.each), 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddDoubleLine("Auction house price", ns.Coins(fill.market), 0.8, 0.8, 0.8, 1, 1, 1)
        if fill.warn then
            GameTooltip:AddLine(format("That is %.1fx the cheapest Favor. The first click only warns you. Click again within %d seconds to fill it.",
                fill.ratio, WARN_FOR), 1, 0.5, 0, true)
        end
    else
        GameTooltip:AddLine(format("Puts a %s on %s.", ns.RECEIPT_LABEL, self.crateName or "the cheapest empty crate"),
            1, 0.82, 0, true)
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
