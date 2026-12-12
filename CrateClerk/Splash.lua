-- Post-release splash with plain-language notes (same text as CurseForge; no footer version).
local ADDON, ns = ...

local max, min, abs, floor = math.max, math.min, math.abs, math.floor

-- One entry per release, newest first. 2.0.0 matches docs/curseforge/CHANGELOG-2.0.0.txt.
-- Releases before 2.0.0 are not shown.
ns.SPLASH_NOTES = {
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

-- Left-edge version tabs. Corners and edges are the news window's 14px
-- Border.tga slices. Every tab is behind that window; the inner edge still
-- overlaps its border. The active tab is a bit brighter, with a gold label.
local BORDER_TEX = "Interface\\AddOns\\CrateClerk\\media\\Border"
local EDGE = 14
local TAB_W = 112
local TAB_OVERLAP = 12
local TAB_TOP = 38
local TAB_BOTTOM_MARGIN = 20
local TAB_FONT = 18
local TAB_TINT = {
    active = { 1.4, 1.4, 1.4 },
    hover = { 1.06, 1.06, 1.06 },
    idle = { 1, 1, 1 },
}
local TAB_TEXT = {
    active = { 1, 0.82, 0 },
    hover = { 1, 0.98, 0.91 },
    idle = { 1, 0.965, 0.878 },
}

local function TabMetrics(count)
    count = max(count, 1)
    local avail = SPLASH_H - TAB_TOP - TAB_BOTTOM_MARGIN
    local gap = 4
    local height = 48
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
    if height > 48 then height = 48 end
    if height % 2 == 1 then height = height - 1 end
    return height, gap
end

local function BorderPiece(parent, coords, layer, sub)
    local tex = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    tex:SetTexture(BORDER_TEX)
    if tex.SetHorizTile then tex:SetHorizTile(false) end
    if tex.SetVertTile then tex:SetVertTile(false) end
    tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    tex:SetVertexColor(1, 1, 1)
    return tex
end

local function TintParts(parts, tint)
    if not parts or not tint then return end
    for i = 1, #parts do
        parts[i]:SetVertexColor(tint[1], tint[2], tint[3], 1)
    end
end

local function ApplyTabFace(btn, mode)
    local tint = TAB_TINT[mode] or TAB_TINT.idle
    local text = TAB_TEXT[mode] or TAB_TEXT.idle
    TintParts(btn.parts, tint)
    TintParts(btn.lipParts, tint)
    if btn.label then
        btn.label:SetTextColor(text[1], text[2], text[3], 1)
    end
end

local function BuildTabFace(btn, height, withLabel)
    local parts = {}
    local function piece(coords, layer, sub)
        local tex = BorderPiece(btn, coords, layer, sub)
        parts[#parts + 1] = tex
        return tex
    end
    -- Same 9-slice corners as the news window (14px Border.tga tiles).
    local u0, u1, u2, u3 = 0, 7 / 16, 9 / 16, 1
    local tl = piece({ u0, u1, u0, u1 }, "BACKGROUND", 1)
    tl:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    tl:SetSize(EDGE, EDGE)
    local bl = piece({ u0, u1, u2, u3 }, "BACKGROUND", 1)
    bl:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
    bl:SetSize(EDGE, EDGE)
    local left = piece({ u0, u1, u1, u2 }, "BACKGROUND", 0)
    left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT", 0, 0)
    left:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT", 0, 0)
    local top = piece({ u1, u2, u0, u1 }, "BACKGROUND", 1)
    top:SetPoint("TOPLEFT", tl, "TOPRIGHT", 0, 0)
    top:SetPoint("BOTTOMRIGHT", btn, "TOPRIGHT", 0, -EDGE)
    local bottom = piece({ u1, u2, u2, u3 }, "BACKGROUND", 1)
    bottom:SetPoint("TOPLEFT", bl, "TOPRIGHT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
    local center = piece({ u1, u2, u1, u2 }, "BACKGROUND", 0)
    center:SetPoint("TOPLEFT", tl, "BOTTOMRIGHT", 0, 0)
    center:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, EDGE)
    btn.parts = parts
    if withLabel == false then return end

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    label:SetJustifyH("CENTER")
    label:SetJustifyV("MIDDLE")
    label:SetWordWrap(false)
    local textLeft = EDGE + 4
    local textRight = (TAB_W - TAB_OVERLAP) - 6
    label:SetWidth(max(textRight - textLeft, 24))
    label:SetPoint("CENTER", btn, "LEFT", (textLeft + textRight) / 2, 0)
    if ns.UseQuestFont then
        ns.UseQuestFont(label, TAB_FONT)
    else
        label:SetFont("Fonts\\FRIZQT__.TTF", TAB_FONT, "")
    end
    btn.label = label
end

-- Every tab, including the active one, stays behind the news window. The overlap
-- still tucks under the border so there is no gap.
local function StackSplashLayers(panel)
    local win = panel.face
    if not win then return end
    local base = (panel:GetFrameLevel() or 0) + 20
    win:SetFrameLevel(base)
    local tabs = panel.versionTabs
    if not tabs then return end
    for i = 1, #tabs do
        local btn = tabs[i]
        local level = max(base - 8 - i, 1)
        btn:SetFrameLevel(level)
        if btn.lip then
            btn.lip:Hide()
            btn.lip:SetFrameLevel(level)
            if btn.lipMirror then btn.lipMirror:SetFrameLevel(level) end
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
    StackSplashLayers(panel)
    if panel.scroll then
        panel.scroll:SetVerticalScroll(0)
        if panel.scrollBar then panel.scrollBar:SetValue(0) end
    end
    LayoutBody(panel)
    C_Timer.After(0, function()
        if panel:IsShown() then LayoutBody(panel) end
    end)
end

local function CreateVersionTab(panel)
    local btn = CreateFrame("Button", nil, panel)
    btn:SetSize(TAB_W, 48)
    btn:RegisterForClicks("LeftButtonUp")
    BuildTabFace(btn, 48, true)
    local lip = CreateFrame("Frame", nil, panel)
    lip:SetSize(TAB_OVERLAP + 2, 48)
    lip:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
    lip:EnableMouse(false)
    if lip.SetClipsChildren then lip:SetClipsChildren(true) end
    local mirror = CreateFrame("Frame", nil, lip)
    mirror:SetSize(TAB_W, 48)
    mirror:SetPoint("TOPRIGHT", lip, "TOPRIGHT", 0, 0)
    mirror:EnableMouse(false)
    BuildTabFace(mirror, 48, false)
    btn.lip = lip
    btn.lipMirror = mirror
    btn.lipParts = mirror.parts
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
    return btn
end

-- Show or hide z-patch tabs to match "Show minor patches", then restack.
local function LayoutVersionTabs(panel)
    local versions = SplashVersionList()
    local height, gap = TabMetrics(#versions)
    local buttons = panel.versionTabs or {}
    for i = 1, #versions do
        local btn = buttons[i]
        if not btn then
            btn = CreateVersionTab(panel)
            buttons[i] = btn
        end
        local key = versions[i]
        btn.version = key
        btn:SetSize(TAB_W, height)
        btn:ClearAllPoints()
        local y = -TAB_TOP - (i - 1) * (height + gap)
        btn:SetPoint("TOPLEFT", panel, "TOPLEFT", -(TAB_W - TAB_OVERLAP), y)
        btn.label:SetText(key)
        btn.lip:SetSize(TAB_OVERLAP + 2, height)
        btn.lipMirror:SetSize(TAB_W, height)
        btn:Show()
        btn.lip:Show()
    end
    for i = #versions + 1, #buttons do
        buttons[i]:Hide()
        if buttons[i].lip then buttons[i].lip:Hide() end
    end
    panel.versionTabs = buttons
    if panel.SetClampRectInsets then
        panel:SetClampRectInsets(-(TAB_W - TAB_OVERLAP), 0, 0, 0)
    end
    StackSplashLayers(panel)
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

local function EnsureSplash()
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
    frame:Hide()
    tinsert(UISpecialFrames, "CrateClerkSplash")

    local face = CreateFrame("Frame", "CrateClerkSplashWindow", frame, "BasicFrameTemplateWithInset")
    face:SetAllPoints(frame)
    face:SetFrameLevel(frame:GetFrameLevel() + 40)
    face:SetMovable(false)
    face:EnableMouse(true)
    face:RegisterForDrag("LeftButton")
    face:SetScript("OnDragStart", function() frame:StartMoving() end)
    face:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)
    frame.face = face
    if face.TitleText then
        face.TitleText:SetText("CrateClerk")
        if ns.UseQuestFont then ns.UseQuestFont(face.TitleText, 16) end
    end
    if ns.PaintBorder then ns.PaintBorder(face) end
    local xclose = face.CloseButton
    if not xclose and face.GetName and face:GetName() then
        xclose = _G[face:GetName() .. "Close"]
    end
    if xclose then
        xclose:SetScript("OnClick", function() frame:Hide() end)
    end

    -- Header row: right of the centered title, left of the close button.
    local patchLabel = face:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    patchLabel:SetJustifyH("RIGHT")
    patchLabel:SetJustifyV("MIDDLE")
    patchLabel:SetWordWrap(false)
    patchLabel:SetText("Show minor patches")
    if ns.UseQuestFont then ns.UseQuestFont(patchLabel, 11) end
    local rightInset = 46
    if xclose and xclose.GetWidth then
        local closeW = xclose:GetWidth() or 32
        if closeW < 16 then closeW = 32 end
        rightInset = closeW + 14
    end
    patchLabel:SetPoint("RIGHT", face, "TOPRIGHT", -rightInset, -24)

    local patch = CreateFrame("CheckButton", nil, face, "UICheckButtonTemplate")
    patch:SetSize(18, 18)
    patch:SetPoint("RIGHT", patchLabel, "LEFT", -2, 0)
    patch:SetFrameLevel((face:GetFrameLevel() or 1) + 20)
    local patchRegions = { patch:GetRegions() }
    for i = 1, #patchRegions do
        local region = patchRegions[i]
        if region.GetObjectType and region:GetObjectType() == "FontString" then
            region:Hide()
        end
    end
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

    frame.heading = face:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    frame.heading:SetPoint("TOPLEFT", 18, -36)
    frame.heading:SetPoint("TOPRIGHT", -18, -36)
    frame.heading:SetJustifyH("LEFT")
    if ns.UseQuestFont then ns.UseQuestFont(frame.heading, 14) end

    -- Footer row (checkbox + Close) stays fixed; notes scroll above it.
    local hide = CreateFrame("CheckButton", nil, face, "UICheckButtonTemplate")
    hide:SetSize(22, 22)
    hide:SetPoint("BOTTOMLEFT", 14, 14)
    local hideLabel = hide:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hideLabel:SetPoint("LEFT", hide, "RIGHT", 4, 0)
    hideLabel:SetJustifyH("LEFT")
    hideLabel:SetText("Don't show until next significant update")
    if ns.UseQuestFont then ns.UseQuestFont(hideLabel, 11) end
    frame.hideBox = hide
    frame.hideLabel = hideLabel

    local close = CreateFrame("Button", nil, face, "UIPanelButtonTemplate")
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

    local hold = CreateFrame("Frame", nil, face)
    hold:SetPoint("TOPLEFT", frame.heading, "BOTTOMLEFT", 0, -10)
    hold:SetPoint("TOPRIGHT", face, "TOPRIGHT", -14, -46)
    hold:SetPoint("BOTTOMLEFT", face, "BOTTOMLEFT", 18, FOOTER_H)
    hold:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", -14, FOOTER_H)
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
        if frame.fitPatchHit then frame.fitPatchHit() end
        StackSplashLayers(frame)
        C_Timer.After(0, function()
            if frame and frame:IsShown() then
                if frame.fitPatchHit then frame.fitPatchHit() end
                StackSplashLayers(frame)
                LayoutBody(frame)
            end
        end)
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
    if ns.ApplyScale then ns.ApplyScale() end
    panel.hideBox:SetChecked(false)
    -- Only offer dismiss when this is an automatic significant-update show.
    panel.hideBox:SetShown(not force or ns.ShouldShowSplash())
    panel.hideLabel:SetShown(panel.hideBox:IsShown())
    if panel.patchBox and ns.db then
        panel.patchBox:SetChecked(ns.db.showMinorPatches and true or false)
    end
    panel:Show()
    panel:Raise()
    ShowVisibleVersion(panel, key)
end

function ns.ShowNews()
    ns.ShowSplash(true)
end
