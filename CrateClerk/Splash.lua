-- Post-release splash with plain-language notes (same text as CurseForge; no footer version).
local ADDON, ns = ...

local max, min, abs, floor = math.max, math.min, math.abs, math.floor

-- One entry per release. Keep each list in sync with docs/curseforge/CHANGELOG-<version>.txt.
ns.SPLASH_NOTES = {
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
    ["1.1.1"] = {
        "The addon now shows its logo in the addon list.",
        "New minimap button to open or close CrateClerk.",
        "Corrected the Receipts evaluation logic.",
    },
    ["1.1.0"] = {
        "Improved how CrateClerk remembers your skipped writs, completed writs and crate quests. Your existing settings carry over automatically.",
        "Added the missing Leatherworking and Tailoring writs to the shopping list.",
        "Filled Crates and Notarized Shipping Containers (stamped empty crates) now hand in automatically more reliably.",
        "New \"Get from bank\" button in the plan window. Open your bank and click it to pull out the items you still need.",
        "\"Buy items for writs\" now works when you already have another copy of a writ, for example after finishing the daily.",
        "\"/clerk scan\" checks which writs you've turned in today and updates CrateClerk's records.",
        "Made wording clearer in various places.",
        "Revised the Shift-click and Ctrl-click functionality and reflected it in the tooltips.",
        "Stamp receipt now picks the best-value empty crate you are holding (same ranking as the Crates Each column).",
        "Plan and buy shows a warning when a live auction check looks unreliable (big list, short lots, or prices much higher than estimated), with a tip to enter smaller favor/rep goals.",
        "Various bug fixes.",
    },
    ["1.0.0"] = {
        "First release of the CrateClerk supply desk for WoW: Forever.",
        "Crates, Writs, Receipts, and Plan and buy tabs, with Skip ticks, Clear skips, column sorting, and a live name filter on the first three tabs.",
        "Active bottom tab uses a lighter face, gold label, and thicker gold underline.",
        "Plan and buy: scrollable steps, overflow scrollbars, AH-open price refresh, and bank stock in Have as N* / bags+bank*.",
        "Writ rows show item missing, ready to hand in, and turned in today; Alt-click marks turned in today; Ready: +N rep footer.",
        "Prices: TradeSkillMaster, else Auctionator, else a saved native AH scan.",
        "Shift-click: TSM Shopping under TSM; item link / AH search under Auctionator or native.",
        "Fill crate and Stamp receipt; optional crate hand-in.",
        "Plan and buy toward Favor or reputation; Buy items for writs (+dupes); Proceed/Buy under Auctionator/native.",
        "Options scale slider; /clerk and /crateclerk.",
    },
}

-- Base size (20% larger than the original 420×340).
local SPLASH_W, SPLASH_H = 504, 408
local FOOTER_H = 44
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

local function SplashVersionList()
    local list = {}
    for key in pairs(ns.SPLASH_NOTES) do
        list[#list + 1] = key
    end
    table.sort(list, VersionNewer)
    return list
end

-- Newest notes entry that is not newer than the running addon.
-- After a release that entry is the top tab, and it starts selected.
local function DefaultSplashVersion()
    local cur = tostring(ns.ADDON_VERSION or "")
    local best
    for key in pairs(ns.SPLASH_NOTES) do
        if not VersionNewer(key, cur) then
            if not best or VersionNewer(key, best) then best = key end
        end
    end
    if best then return best end
    for key in pairs(ns.SPLASH_NOTES) do
        if not best or VersionNewer(key, best) then best = key end
    end
    return best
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

-- Left-edge version tabs. A masked circle is the round cap; a rectangle of the
-- same color covers the right half of that circle and continues to the window,
-- so the visible left edge is a semicircle. The button is wider than the cap
-- and is anchored so that cap sits past the window's left edge.
local TAB_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local TAB_W = 100
local TAB_OVERLAP = 12
local TAB_RIM = 2
local TAB_TOP = 38
local TAB_BOTTOM_MARGIN = 20
local TAB_FACE = {
    active = {
        rim = { 1, 0.84, 0.38, 1 },
        fill = { 0.64, 0.46, 0.15, 1 },
        text = { 1, 0.96, 0.80 },
    },
    hover = {
        rim = { 0.72, 0.58, 0.28, 1 },
        fill = { 0.30, 0.23, 0.12, 1 },
        text = { 0.96, 0.90, 0.74 },
    },
    idle = {
        rim = { 0.40, 0.32, 0.18, 1 },
        fill = { 0.12, 0.10, 0.08, 1 },
        text = { 0.86, 0.80, 0.66 },
    },
}

local function TabMetrics(count)
    count = max(count, 1)
    local avail = SPLASH_H - TAB_TOP - TAB_BOTTOM_MARGIN
    local gap = 4
    local height = 56
    local function needed(h, spacing)
        return count * h + (count - 1) * spacing
    end
    if needed(height, gap) > avail then
        height = floor((avail - (count - 1) * gap) / count)
    end
    if height < 36 then
        gap = 0
        height = floor(avail / count)
    end
    if height < 28 then height = 28 end
    if height > 56 then height = 56 end
    return height, gap
end

local function SolidCircle(parent, layer)
    local tex = parent:CreateTexture(nil, layer, nil, 0)
    tex:SetColorTexture(1, 1, 1, 1)
    if tex.SetMask then
        pcall(tex.SetMask, tex, TAB_MASK)
    end
    return tex
end

local function SolidRect(parent, layer)
    local tex = parent:CreateTexture(nil, layer, nil, 1)
    tex:SetColorTexture(1, 1, 1, 1)
    return tex
end

local function TintTex(tex, color)
    if tex and color then
        tex:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
    end
end

local function ApplyTabFace(btn, mode)
    local face = TAB_FACE[mode] or TAB_FACE.idle
    TintTex(btn.rimCap, face.rim)
    TintTex(btn.rimBody, face.rim)
    TintTex(btn.fillCap, face.fill)
    TintTex(btn.fillBody, face.fill)
    if btn.label then
        btn.label:SetTextColor(face.text[1], face.text[2], face.text[3], 1)
    end
end

local function BuildTabFace(btn, height)
    local rimCap = SolidCircle(btn, "BACKGROUND")
    rimCap:SetSize(height, height)
    rimCap:SetPoint("LEFT", btn, "LEFT", 0, 0)
    btn.rimCap = rimCap

    -- Overlap the diameter by a pixel so the straight edge meets the circle.
    local rimBody = SolidRect(btn, "BACKGROUND")
    rimBody:SetPoint("TOPLEFT", btn, "TOPLEFT", height / 2 - 1, 0)
    rimBody:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
    btn.rimBody = rimBody

    local inner = height - TAB_RIM * 2
    local fillCap = SolidCircle(btn, "BORDER")
    fillCap:SetSize(inner, inner)
    fillCap:SetPoint("LEFT", btn, "LEFT", TAB_RIM, 0)
    btn.fillCap = fillCap

    local fillBody = SolidRect(btn, "BORDER")
    fillBody:SetPoint("TOPLEFT", btn, "TOPLEFT", height / 2 - 1, -TAB_RIM)
    fillBody:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, TAB_RIM)
    btn.fillBody = fillBody

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    label:SetJustifyH("CENTER")
    label:SetJustifyV("MIDDLE")
    label:SetWordWrap(false)
    local visibleW = TAB_W - TAB_OVERLAP
    label:SetWidth(max(visibleW - 12, 24))
    label:SetPoint("CENTER", btn, "CENTER", (visibleW / 2) - (TAB_W / 2), 0)
    local size = max(14, min(22, floor(height * 0.40)))
    local file = "Fonts\\FRIZQT__.TTF"
    if ns.UseQuestFont then
        ns.UseQuestFont(label, size)
        local path = label:GetFont()
        if path and path ~= "" then file = path end
    end
    label:SetFont(file, size, "OUTLINE")
    btn.label = label
end

local function ShowVersion(panel, key)
    local notes = key and ns.SPLASH_NOTES[key]
    if not notes then return end
    panel.activeVersion = key
    if panel.heading then
        panel.heading:SetText("What's new in " .. tostring(key))
    end
    local lines = {}
    for i = 1, #notes do
        lines[#lines + 1] = "• " .. notes[i]
    end
    if panel.body then
        panel.body:SetText(table.concat(lines, "\n\n"))
    end
    local tabs = panel.versionTabs
    if tabs then
        for i = 1, #tabs do
            local btn = tabs[i]
            local mode = "idle"
            if btn.version == key then
                mode = "active"
            elseif btn.IsMouseOver and btn:IsMouseOver() then
                mode = "hover"
            end
            ApplyTabFace(btn, mode)
        end
    end
    if panel.scroll then
        panel.scroll:SetVerticalScroll(0)
        if panel.scrollBar then panel.scrollBar:SetValue(0) end
    end
    LayoutBody(panel)
    C_Timer.After(0, function()
        if panel:IsShown() then LayoutBody(panel) end
    end)
end

local function BuildVersionTabs(panel)
    local versions = SplashVersionList()
    local height, gap = TabMetrics(#versions)
    local buttons = {}
    local baseLevel = (panel:GetFrameLevel() or 0) + 20
    for i = 1, #versions do
        local key = versions[i]
        local btn = CreateFrame("Button", nil, panel)
        btn:SetSize(TAB_W, height)
        btn.version = key
        btn:RegisterForClicks("LeftButtonUp")
        -- Newer releases are higher on the stack and paint above the one below.
        btn:SetFrameLevel(baseLevel + (#versions - i))
        local y = -TAB_TOP - (i - 1) * (height + gap)
        btn:SetPoint("TOPLEFT", panel, "TOPLEFT", -(TAB_W - TAB_OVERLAP), y)
        BuildTabFace(btn, height)
        btn.label:SetText(key)
        ApplyTabFace(btn, "idle")
        btn:SetScript("OnClick", function(self)
            ShowVersion(panel, self.version)
        end)
        btn:SetScript("OnEnter", function(self)
            if panel.activeVersion ~= self.version then
                ApplyTabFace(self, "hover")
            end
        end)
        btn:SetScript("OnLeave", function(self)
            ApplyTabFace(self, panel.activeVersion == self.version and "active" or "idle")
        end)
        buttons[#buttons + 1] = btn
    end
    panel.versionTabs = buttons
    if panel.SetClampRectInsets then
        panel:SetClampRectInsets(-(TAB_W - TAB_OVERLAP), 0, 0, 0)
    end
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

    BuildVersionTabs(frame)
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
    if ns.ApplyScale then ns.ApplyScale() end
    panel.hideBox:SetChecked(false)
    -- Only offer dismiss when this is an automatic significant-update show.
    panel.hideBox:SetShown(not force or ns.ShouldShowSplash())
    panel.hideLabel:SetShown(panel.hideBox:IsShown())
    panel:Show()
    panel:Raise()
    ShowVersion(panel, key)
end

function ns.ShowNews()
    ns.ShowSplash(true)
end
