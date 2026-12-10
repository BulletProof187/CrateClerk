-- Post-release splash with plain-language notes (same text as CurseForge for x.y bumps).
local ADDON, ns = ...

local max, min, abs = math.max, math.min, math.abs

-- Keep in sync with docs/curseforge/CHANGELOG-2.0.0.txt (no jargon; no footer version).
ns.SPLASH_NOTES = {
    ["2.0"] = {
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
local FOOTER_H = 44
local SCROLL_W = 18

local function NotesFor(version)
    local key = ns.VersionXYLabel and ns.VersionXYLabel(version) or nil
    if key and ns.SPLASH_NOTES[key] then return ns.SPLASH_NOTES[key], key end
    -- Fall back to current addon's xy notes.
    local cur = ns.VersionXYLabel and ns.VersionXYLabel(ns.ADDON_VERSION)
    return cur and ns.SPLASH_NOTES[cur], cur
end

function ns.ShouldShowSplash()
    if not ns.db then return false end
    local cur = ns.VersionXYLabel and ns.VersionXYLabel(ns.ADDON_VERSION)
    if not cur or not ns.SPLASH_NOTES[cur] then return false end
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

local function EnsureSplash()
    if frame then return frame end
    frame = CreateFrame("Frame", "CrateClerkSplash", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(SPLASH_W, SPLASH_H)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetClampedToScreen(true)
    frame:Hide()
    tinsert(UISpecialFrames, "CrateClerkSplash")
    if frame.TitleText then
        frame.TitleText:SetText("CrateClerk")
        if ns.UseQuestFont then ns.UseQuestFont(frame.TitleText, 16) end
    end
    if ns.PaintBorder then ns.PaintBorder(frame) end

    frame.heading = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    frame.heading:SetPoint("TOPLEFT", 18, -36)
    frame.heading:SetPoint("TOPRIGHT", -18, -36)
    frame.heading:SetJustifyH("LEFT")
    if ns.UseQuestFont then ns.UseQuestFont(frame.heading, 14) end

    -- Footer row (checkbox + Close) stays fixed; notes scroll above it.
    local hide = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    hide:SetSize(22, 22)
    hide:SetPoint("BOTTOMLEFT", 14, 14)
    local hideLabel = hide:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hideLabel:SetPoint("LEFT", hide, "RIGHT", 4, 0)
    hideLabel:SetJustifyH("LEFT")
    hideLabel:SetText("Don't show until next significant update")
    if ns.UseQuestFont then ns.UseQuestFont(hideLabel, 11) end
    frame.hideBox = hide
    frame.hideLabel = hideLabel

    local close = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    close:SetSize(80, 22)
    close:SetPoint("BOTTOMRIGHT", -16, 14)
    close:SetText("Close")
    if ns.UseButtonFont and close.GetFontString then ns.UseButtonFont(close:GetFontString(), 11) end
    close:SetScript("OnClick", function()
        if frame.hideBox:GetChecked() and ns.db then
            ns.db.splashHideUntil = ns.VersionXYLabel(ns.ADDON_VERSION)
        end
        frame:Hide()
    end)
    frame.closeBtn = close
    hideLabel:SetPoint("RIGHT", close, "LEFT", -10, 0)

    local hold = CreateFrame("Frame", nil, frame)
    hold:SetPoint("TOPLEFT", frame.heading, "BOTTOMLEFT", 0, -10)
    hold:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -46)
    hold:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 18, FOOTER_H)
    hold:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, FOOTER_H)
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
    ns.splashFrame = frame

    frame:HookScript("OnSizeChanged", function()
        LayoutBody(frame)
    end)
    frame:HookScript("OnShow", function()
        if ns.ApplyScale then ns.ApplyScale() end
        C_Timer.After(0, function()
            if frame and frame:IsShown() then LayoutBody(frame) end
        end)
    end)

    return frame
end

function ns.ShowSplash(force)
    if not ns.db then return end
    if not force and not ns.ShouldShowSplash() then return end
    local notes, key = NotesFor(ns.ADDON_VERSION)
    if not notes then
        ns.Say("No release notes for this version.")
        return
    end
    local panel = EnsureSplash()
    if ns.ApplyScale then ns.ApplyScale() end
    panel.heading:SetText("What's new in " .. tostring(key))
    local lines = {}
    for i, line in ipairs(notes) do
        lines[#lines + 1] = "• " .. line
    end
    panel.body:SetText(table.concat(lines, "\n\n"))
    panel.hideBox:SetChecked(false)
    -- Only offer dismiss when this is an automatic significant-update show.
    panel.hideBox:SetShown(not force or ns.ShouldShowSplash())
    panel.hideLabel:SetShown(panel.hideBox:IsShown())
    if panel.scroll then
        panel.scroll:SetVerticalScroll(0)
        if panel.scrollBar then panel.scrollBar:SetValue(0) end
    end
    panel:Show()
    panel:Raise()
    LayoutBody(panel)
    C_Timer.After(0, function()
        if panel:IsShown() then LayoutBody(panel) end
    end)
end

function ns.ShowNews()
    ns.ShowSplash(true)
end
