-- Post-release splash with plain-language notes (same text as CurseForge; no footer version).
local ADDON, ns = ...

local max, min, abs, floor = math.max, math.min, math.abs, math.floor

-- One entry per release, newest first. 2.0.0 matches docs/curseforge/CHANGELOG-2.0.0.txt.
-- Releases before 2.0.0 are not shown.
ns.SPLASH_NOTES = {
    ["2.2.0"] = {
        "New \"Recipes\" tab lists filterable Merchant's Favor vendor recipes, including both factions' exclusive items.",
        "When shopping, there are now \"Force owned writs\" and \"Ignore owned writs\" options.",
        "Profit mode has \"Don't top up\" option, which skips the extra scans that try to fill the rest of the budget.",
        "Crate and writ tooltips show their relative value rank at a glance.",
        "On the Writs tab, an uncompleted writ that is in the bank is tinted purple. Open the bank to update this.",
        "Equipped and/or soulbound items no longer count towards \"owned\" in ledgers and while shopping.",
        "Sealed writ expected value now accounts for writs you have already finished. Those count as the writ's auction price and no reputation.",
        "After a Plan scan, if the list already has a writ or its materials, the missing other side is added and correctly calculated.",
        "Various bug fixes.",
        "Visual tweaks.",
    },
    ["2.1.0"] = {
        "More pleasant visuals in style of classic UI.",
        "Turned the \"Buy items for owned writs\" button into the 4th mode in the Plan and Buy tab.",
        "Plan and Buy adds the missing paper or materials for writs you already own part of.",
        "Plan and Buy shows an estimated net profit when the AH is closed.",
        "Various bug fixes.",
    },
    ["2.0.3"] = {
        "Corrected the writ rewards.",
        "Sealed writs show an expected value based on the average net reward of writs it produces.",
        "Various bug fixes.",
        "Visual tweaks.",
        "Corrected wording.",
    },
    ["2.0.2"] = {
        "Improved the shopping in budget mode.",
        "After a scan, the status shows how many stacks to buy.",
        "Rows in Plan and Buy show the item tooltip.",
        "The news window can show minor patches.",
        "Various bug fixes.",
        "Visual tweaks.",
    },
    ["2.0.1"] = {
        "Plan and Buy shows return on investment at the end of the summary, as RoI and a percent.",
        "A writ or its item that is not on the auction house is marked Not found, and the other side is marked Excluded. That writ and corresponding item are properly excluded from calculation.",
        "Corrected the budget logic. Now \"Build list\" will attempt to build the list closer to the budget cap.",
        "Various bug fixes.",
        "Text clarification and visual tweaks.",
    },
    ["2.0.0"] = {
        "Craftsman's Writs are one-time now with rewards significantly improved - CrateClerk updated the values and tracks which writs you have completed.",
        "Plan and Buy skips finished writs and counts each unfinished writ once. Favor and Reputation look a little past your goal, then keep what you need; Everything profitable can build around a Budget.",
        "Plan and Buy shows Real net next to Estimate, and a Rep total when the list includes reputation.",
        "Item tooltips and bag tints call out materials still needed for unfinished writs you own (optional: show for any unfinished writ). Ctrl-click a writ in your bags or bank to look up its required item; Shift-click fills TSM Shopping when that window is open.",
        "Optional sparkly swirl on high-value unfinished writs in your bags or bank (top percent by net profit, or a gold/silver threshold).",
        "Diplomat legacy talent rank in Options adds a small reputation bonus and can sync when you close the Legacy panel.",
        "Warning icon when You're Hired! and Special Deliveries are still unfinished; hovering it explains each quest, its objective and rewards.",
        "New splash after significant updates; /clerk news opens these notes any time.",
        "Text clarifications and updated tooltips.",
        "Improved performance.",
        "Various bug fixes.",
    },
}

-- Base size (20% larger than the original 420×340).
local SPLASH_W, SPLASH_H = 504, 408
local FOOTER_ROW_BOTTOM = 16
local FOOTER_H_ONE = 46
local FOOTER_H_TWO = 72
local SCROLL_W = 18

local function VersionTuple(version)
    local text = tostring(version or "")
    local x, y, z = text:match("^(%d+)%.(%d+)%.?(%d*)")
    return tonumber(x) or 0, tonumber(y) or 0, tonumber(z) or 0
end

-- True when a is strictly newer than b (x, then y, then z).
local function VersionNewer(a, b)
    local ax, ay, az = VersionTuple(a)
    local bx, by, bz = VersionTuple(b)
    if ax ~= bx then return ax > bx end
    if ay ~= by then return ay > by end
    return az > bz
end

-- Patch releases are the z component (2.0.1). 2.0.0 stays with the feature version.
local function IsZPatch(version)
    local _, _, z = VersionTuple(version)
    return z > 0
end

local function SplashVersionList()
    local includePatches = ns.db and ns.db.showMinorPatches and true or false
    local current = ns.ADDON_VERSION
    local list = {}
    for key in pairs(ns.SPLASH_NOTES) do
        -- Current release stays on a tab. The checkbox adds older z patches.
        if includePatches or not IsZPatch(key) or key == current then
            list[#list + 1] = key
        end
    end
    table.sort(list, VersionNewer)
    return list
end

-- Top tab (newest notes). Opening the splash selects it.
local function DefaultSplashVersion()
    local list = SplashVersionList()
    return list[1]
end

local function HasSplashNotes(version)
    local xy = ns.VersionXYLabel and ns.VersionXYLabel(version)
    if not xy then return false end
    for key in pairs(ns.SPLASH_NOTES) do
        if ns.VersionXYLabel(key) == xy then return true end
    end
    return false
end

function ns.ShouldShowSplash()
    if not ns.db then return false end
    local cur = ns.VersionXYLabel and ns.VersionXYLabel(ns.ADDON_VERSION)
    if not cur or not HasSplashNotes(cur) then return false end
    local hide = ns.db.splashHideUntil
    if type(hide) ~= "string" or hide == "" then return true end
    local cx, cy = ns.VersionXY(ns.ADDON_VERSION)
    local hx, hy = ns.VersionXY(hide)
    if not cx or not hx then return true end
    if cx > hx then return true end
    if cx == hx and (cy or 0) > (hy or 0) then return true end
    return false
end

local frame

local function SyncScrollBar(panel)
    local scroll = panel and panel.scroll
    local bar = panel and panel.scrollBar
    if not (scroll and bar) then return end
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

local function LayoutBody(panel)
    local body = panel.body
    local content = panel.scrollContent
    local scroll = panel.scroll
    if not (body and content and scroll) then return end
    local width = max((scroll:GetWidth() or 1) - 4, 40)
    body:SetWidth(width)
    -- Height follows wrapped text; pad so the last line clears the clip edge.
    local textH = body:GetStringHeight() or 0
    local height = max(textH + 8, scroll:GetHeight() or 1)
    content:SetSize(width, height)
    body:ClearAllPoints()
    body:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
    body:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, 0)
    SyncScrollBar(panel)
end

-- Dismiss visible: Don't show on the bottom row with Close; Show minor patches one row above.
-- Dismiss hidden (/clerk news after dismiss): Show minor patches on the bottom row.
local function LayoutSplashFooter(panel)
    if not (panel and panel.face and panel.patchBox and panel.hideBox) then return end
    local face = panel.face
    local patch, hide = panel.patchBox, panel.hideBox
    local dismissVisible = hide:IsShown()
        and panel.hideLabel and panel.hideLabel:IsShown()
    local footerH = dismissVisible and FOOTER_H_TWO or FOOTER_H_ONE

    hide:ClearAllPoints()
    hide:SetPoint("BOTTOMLEFT", face, "BOTTOMLEFT", 14, FOOTER_ROW_BOTTOM)

    patch:ClearAllPoints()
    if dismissVisible then
        patch:SetPoint("BOTTOMLEFT", hide, "TOPLEFT", 0, 8)
    else
        patch:SetPoint("BOTTOMLEFT", face, "BOTTOMLEFT", 14, FOOTER_ROW_BOTTOM)
    end

    if panel.scrollHold then
        panel.scrollHold:ClearAllPoints()
        panel.scrollHold:SetPoint("TOPLEFT", face, "TOPLEFT", 18, -56)
        panel.scrollHold:SetPoint("TOPRIGHT", face, "TOPRIGHT", -14, -56)
        panel.scrollHold:SetPoint("BOTTOMLEFT", face, "BOTTOMLEFT", 18, footerH)
        panel.scrollHold:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", -14, footerH)
    end

    if panel.fitPatchHit then panel.fitPatchHit() end
    LayoutBody(panel)
end

-- Bottom tabs, same anchors as the main window (Window.lua MAIN_TAB_*).
-- These are bottom tabs: the open top tucks under the frame. The host sits
-- below the window so that tuck is covered. Four version tabs at this width
-- end at 4*84 - 32 = 304, inside the 504-wide window.
local NEWS_TAB_H = 32
local NEWS_TAB_TUCK = 2
local NEWS_TAB_GAP = -16
local NEWS_TAB_W = 84

local function StackSplashTabs(panel)
    local host = panel and panel.tabHost
    if not host then return end
    local level = panel:GetFrameLevel() or 1
    host:SetFrameStrata(panel:GetFrameStrata() or "DIALOG")
    host:SetFrameLevel(max(level - 8, 0))
    host:SetScale(panel:GetScale() or 1)
end

local function HoldNewsTabSize(tab)
    if tab._clerkHold then return end
    tab._clerkHold = true
    tab:HookScript("OnSizeChanged", function(self)
        if self._clerkSizing then return end
        local w, h = self:GetWidth(), self:GetHeight()
        if abs((w or 0) - NEWS_TAB_W) < 0.5 and abs((h or 0) - NEWS_TAB_H) < 0.5 then
            return
        end
        self._clerkSizing = true
        self:SetSize(NEWS_TAB_W, NEWS_TAB_H)
        self._clerkSizing = false
    end)
end

local function PaintVersionTabs(panel)
    local tabs = panel.versionTabs
    if not tabs then return end
    StackSplashTabs(panel)
    local hostLevel = panel.tabHost and panel.tabHost:GetFrameLevel() or 1
    for i = 1, #tabs do
        local btn = tabs[i]
        if btn:IsShown() then
            btn:SetFrameLevel(hostLevel + i)
            btn:SetSize(NEWS_TAB_W, NEWS_TAB_H)
            if btn.version == panel.activeVersion then
                if PanelTemplates_SelectTab then pcall(PanelTemplates_SelectTab, btn) end
            elseif PanelTemplates_DeselectTab then
                pcall(PanelTemplates_DeselectTab, btn)
            end
        end
    end
end

local function ShowVersion(panel, key)
    local notes = key and ns.SPLASH_NOTES[key]
    if not notes then return end
    panel.activeVersion = key
    if panel.heading then
        -- Version number stays on the left tab. The note list does not repeat it.
        panel.heading:SetText("What's new")
    end
    local lines = {}
    for i = 1, #notes do
        lines[#lines + 1] = "• " .. notes[i]
    end
    if panel.body then
        panel.body:SetText(table.concat(lines, "\n\n"))
    end
    PaintVersionTabs(panel)
    if panel.scroll then
        panel.scroll:SetVerticalScroll(0)
        if panel.scrollBar then panel.scrollBar:SetValue(0) end
    end
    LayoutBody(panel)
    C_Timer.After(0, function()
        if panel:IsShown() then LayoutBody(panel) end
    end)
end

local function CreateVersionTab(panel, index)
    local host = panel.tabHost
    local name = "CrateClerkSplashTab" .. index
    local ok, btn = pcall(CreateFrame, "Button", name, host, "CharacterFrameTabButtonTemplate")
    if not ok or not btn then
        btn = CreateFrame("Button", name, host, "PanelTabButtonTemplate")
    end
    btn:SetID(index)
    btn:SetSize(NEWS_TAB_W, NEWS_TAB_H)
    btn:RegisterForClicks("LeftButtonUp")
    HoldNewsTabSize(btn)
    btn:SetScript("OnClick", function(self)
        ShowVersion(panel, self.version)
    end)
    return btn
end

-- Show or hide z-patch tabs to match "Show minor patches", then restack.
local function LayoutVersionTabs(panel)
    local versions = SplashVersionList()
    local buttons = panel.versionTabs or {}
    local face = panel.face or panel
    local prev
    for i = 1, #versions do
        local btn = buttons[i]
        if not btn then
            btn = CreateVersionTab(panel, i)
            buttons[i] = btn
        end
        local key = versions[i]
        btn.version = key
        btn:SetText(key)
        btn:ClearAllPoints()
        if not prev then
            btn:SetPoint("TOPLEFT", face, "BOTTOMLEFT", 16, NEWS_TAB_TUCK)
        else
            btn:SetPoint("TOPLEFT", prev, "TOPRIGHT", NEWS_TAB_GAP, 0)
        end
        btn:SetSize(NEWS_TAB_W, NEWS_TAB_H)
        btn:Show()
        prev = btn
    end
    for i = #versions + 1, #buttons do
        buttons[i]:Hide()
    end
    panel.versionTabs = buttons
    if PanelTemplates_SetNumTabs then pcall(PanelTemplates_SetNumTabs, panel, #versions) end
    PaintVersionTabs(panel)
end

local function ShowVisibleVersion(panel, preferKey)
    local versions = SplashVersionList()
    LayoutVersionTabs(panel)
    local key = preferKey
    local keep = false
    for i = 1, #versions do
        if versions[i] == key then
            keep = true
            break
        end
    end
    if not keep then key = versions[1] end
    if key then ShowVersion(panel, key) end
end

local SPLASH_FRAME_REV = 1

local function SplashFrameComplete(panel)
    return panel and panel.face and panel.patchBox and panel.hideBox
        and panel.hideLabel and panel.scrollHold and panel.body
end

local function EnsureSplash()
    if frame and (frame._splashRev ~= SPLASH_FRAME_REV or not SplashFrameComplete(frame)) then
        frame = nil
    end
    if frame then return frame end
    -- Holder stays empty so the window face can paint above the tabs.
    frame = CreateFrame("Frame", "CrateClerkSplash", UIParent)
    frame:SetSize(SPLASH_W, SPLASH_H)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(20)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    -- Room below the frame so the bottom tabs stay on screen.
    frame:SetClampRectInsets(0, 0, 0, -(NEWS_TAB_H - NEWS_TAB_TUCK))
    if frame.SetClipsChildren then frame:SetClipsChildren(false) end
    frame:Hide()
    tinsert(UISpecialFrames, "CrateClerkSplash")

    local face = CreateFrame("Frame", "CrateClerkSplashWindow", frame, "BasicFrameTemplateWithInset")
    face:SetAllPoints(frame)
    face:SetFrameLevel(frame:GetFrameLevel() + 20)
    if face.SetClipsChildren then face:SetClipsChildren(false) end
    face:SetMovable(false)
    face:EnableMouse(true)
    face:RegisterForDrag("LeftButton")
    face:SetScript("OnDragStart", function() frame:StartMoving() end)
    face:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)
    frame.face = face
    local tabHost = CreateFrame("Frame", "CrateClerkSplashTabHost", UIParent)
    tabHost:SetFrameStrata(frame:GetFrameStrata() or "DIALOG")
    tabHost:SetFrameLevel(max((frame:GetFrameLevel() or 1) - 8, 0))
    tabHost:Hide()
    frame.tabHost = tabHost
    if face.TitleText then
        face.TitleText:SetText("CrateClerk")
    end
    if ns.PaintBorder then ns.PaintBorder(face) end
    local xclose = face.CloseButton
    if not xclose and face.GetName and face:GetName() then
        xclose = _G[face:GetName() .. "Close"]
    end
    if xclose then
        xclose:SetScript("OnClick", function() frame:Hide() end)
    end

    frame.heading = face:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    frame.heading:SetPoint("TOPLEFT", face, "TOPLEFT", 18, -36)
    frame.heading:SetPoint("TOPRIGHT", face, "TOPRIGHT", -18, -36)
    frame.heading:SetJustifyH("LEFT")

    local close = CreateFrame("Button", nil, face, "UIPanelButtonTemplate")
    close:SetSize(80, 22)
    close:SetPoint("BOTTOMRIGHT", -16, 14)
    close:SetText("Close")
    close:SetScript("OnClick", function()
        if frame.hideBox:GetChecked() and ns.db then
            ns.db.splashHideUntil = ns.VersionXYLabel(ns.ADDON_VERSION)
        end
        frame:Hide()
    end)
    frame.closeBtn = close

    -- Footer row with Close (same place Show minor patches used to sit).
    local hide = CreateFrame("CheckButton", nil, face, "UICheckButtonTemplate")
    hide:SetSize(18, 18)
    hide:SetPoint("BOTTOMLEFT", face, "BOTTOMLEFT", 14, 16)
    hide:SetFrameLevel((face:GetFrameLevel() or 1) + 20)
    local hideRegions = { hide:GetRegions() }
    for i = 1, #hideRegions do
        local region = hideRegions[i]
        if region.GetObjectType and region:GetObjectType() == "FontString" then
            region:Hide()
        end
    end
    local hideLabel = face:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hideLabel:SetPoint("LEFT", hide, "RIGHT", 4, 0)
    hideLabel:SetPoint("RIGHT", close, "LEFT", -10, 0)
    hideLabel:SetJustifyH("LEFT")
    hideLabel:SetJustifyV("MIDDLE")
    hideLabel:SetWordWrap(false)
    hideLabel:SetText("Don't show until next significant update")
    if ns.UseQuestFont then ns.UseQuestFont(hideLabel, 11) end
    frame.hideBox = hide
    frame.hideLabel = hideLabel

    local patch = CreateFrame("CheckButton", nil, face, "UICheckButtonTemplate")
    patch:SetSize(18, 18)
    patch:SetPoint("BOTTOMLEFT", hide, "TOPLEFT", 0, 8)
    patch:SetFrameLevel((face:GetFrameLevel() or 1) + 20)
    local patchRegions = { patch:GetRegions() }
    for i = 1, #patchRegions do
        local region = patchRegions[i]
        if region.GetObjectType and region:GetObjectType() == "FontString" then
            region:Hide()
        end
    end
    local patchLabel = face:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    patchLabel:SetJustifyH("LEFT")
    patchLabel:SetJustifyV("MIDDLE")
    patchLabel:SetWordWrap(false)
    patchLabel:SetText("Show minor patches")
    if ns.UseQuestFont then ns.UseQuestFont(patchLabel, 11) end
    patchLabel:SetPoint("LEFT", patch, "RIGHT", 4, 0)
    patch:SetChecked(ns.db and ns.db.showMinorPatches and true or false)
    local function FitPatchHit()
        local textW = patchLabel:GetStringWidth() or 0
        if textW < 8 then textW = 118 end
        patch:SetHitRectInsets(0, -(textW + 4), -3, -3)
    end
    FitPatchHit()
    patch:SetScript("OnClick", function(self)
        if ns.db then
            ns.db.showMinorPatches = self:GetChecked() and true or false
        end
        ShowVisibleVersion(frame, frame.activeVersion)
    end)
    frame.patchBox = patch
    frame.patchLabel = patchLabel
    frame.fitPatchHit = FitPatchHit

    local hold = CreateFrame("Frame", nil, face)
    hold:SetPoint("TOPLEFT", face, "TOPLEFT", 18, -56)
    hold:SetPoint("TOPRIGHT", face, "TOPRIGHT", -14, -56)
    hold:SetPoint("BOTTOMLEFT", face, "BOTTOMLEFT", 18, FOOTER_H_TWO)
    hold:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", -14, FOOTER_H_TWO)
    frame.scrollHold = hold

    local scroll = CreateFrame("ScrollFrame", "CrateClerkSplashScroll", hold, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", -SCROLL_W, 0)
    if scroll.SetClipsChildren then scroll:SetClipsChildren(true) end

    local bar = _G["CrateClerkSplashScrollScrollBar"]
        or (scroll.ScrollBar)
        or CreateFrame("Slider", "CrateClerkSplashScrollBar", hold, "UIPanelScrollBarTemplate")
    if bar then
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
    end
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta)
        if not bar then return end
        local _, maxScroll = bar:GetMinMaxValues()
        maxScroll = maxScroll or 0
        local next = max(0, min(maxScroll, (bar:GetValue() or 0) - delta * 24))
        bar:SetValue(next)
    end)
    scroll:HookScript("OnScrollRangeChanged", function()
        SyncScrollBar(frame)
    end)
    scroll:HookScript("OnVerticalScroll", function(_, offset)
        if not bar then return end
        local cur = bar:GetValue() or 0
        if abs(cur - (offset or 0)) > 0.5 then bar:SetValue(offset or 0) end
    end)

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(100, 1)
    scroll:SetScrollChild(content)

    local body = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    body:SetWordWrap(true)
    body:SetNonSpaceWrap(true)
    if ns.UseQuestFont then ns.UseQuestFont(body, 12) end

    frame.scroll = scroll
    frame.scrollBar = bar
    frame.scrollContent = content
    frame.body = body
    frame._splashRev = SPLASH_FRAME_REV
    ns.splashFrame = frame

    frame:HookScript("OnSizeChanged", function()
        LayoutBody(frame)
    end)
    frame:HookScript("OnShow", function()
        if ns.ApplyScale then ns.ApplyScale() end
        if frame.tabHost then frame.tabHost:Show() end
        LayoutSplashFooter(frame)
        StackSplashTabs(frame)
        PaintVersionTabs(frame)
        C_Timer.After(0, function()
            if frame and frame:IsShown() then
                LayoutSplashFooter(frame)
                StackSplashTabs(frame)
                PaintVersionTabs(frame)
            end
        end)
    end)
    frame:HookScript("OnHide", function()
        if frame.tabHost then frame.tabHost:Hide() end
    end)

    LayoutVersionTabs(frame)
    return frame
end

function ns.ShowSplash(force)
    if not ns.db then return end
    if not force and not ns.ShouldShowSplash() then return end
    local key = DefaultSplashVersion()
    if not key or not ns.SPLASH_NOTES[key] then
        ns.Say("No release notes for this version.")
        return
    end
    local panel = EnsureSplash()
    if not SplashFrameComplete(panel) then
        ns.Say("Release notes window failed to load.")
        return
    end
    if ns.ApplyScale then ns.ApplyScale() end
    panel.hideBox:SetChecked(false)
    -- Only offer dismiss when this is an automatic significant-update show.
    local offerDismiss = not force or ns.ShouldShowSplash()
    panel.hideBox:SetShown(offerDismiss)
    panel.hideLabel:SetShown(offerDismiss)
    if panel.patchBox and ns.db then
        panel.patchBox:SetChecked(ns.db.showMinorPatches and true or false)
    end
    LayoutSplashFooter(panel)
    panel:Show()
    panel:Raise()
    ShowVisibleVersion(panel, key)
end

function ns.ShowNews()
    ns.ShowSplash(true)
end

do
    local apply = ns.ApplyScale
    function ns.ApplyScale(...)
        if apply then apply(...) end
        if ns.splashFrame and ns.splashFrame.tabHost then
            StackSplashTabs(ns.splashFrame)
        end
    end
end
