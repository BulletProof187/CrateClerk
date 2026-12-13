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

-- Stock bottom tabs (CharacterFrame, else PanelTab).
-- The character sheets this client uses were measured pixel by pixel
-- (128x64 active, 128x32 inactive; the template shows the top 35/64 of the
-- active sheet). Row 0 of the active sheet is empty. Rows 1-3 are an opaque
-- black band (luma about 2). The gold lip is row 30 (luma about 188), so it
-- sits near the bottom of that 35px slice. The inactive sheet's top is black
-- (row 0 luma 0) and its lip is row 24. This client's anchors put the active
-- art at the button top, 35px tall (3px below a 32px button) and the inactive
-- art 1px below the top, 32px tall. Neither hangs above the button. The panel
-- fallback pieces are 42 and 36 tall from the button top, and their right
-- edges end 8px and 7px past the button.
-- The right cap is a real side edge. Keeping it 4px left of the window is
-- what made that edge visible. The frame's top-left corner is 33px tall and
-- only 6px left of the frame, so it does not cover a tab that starts 40px
-- down and ends 4px left of the frame. The black top is the open edge of
-- the sheet. A 3px copy of that sheet's own lip is drawn there, between the
-- side caps, so the top is the same stroke as the bottom. The caps stay
-- the template's.
local TAB_W = 80
local TAB_H = 32
local TAB_TOP = 40
local TAB_CLEAR = 4
local FALLBACK_RIGHT = 8
local CHAR_DOWN = 3
local PANEL_DOWN = 10
local TITLE_REACH = 32
local LIP_H = 3
local LIP_INSET = 18

local function TextureName(tex)
    if type(tex) == "number" then return tostring(tex) end
    if type(tex) ~= "string" then return "" end
    return tex:lower():gsub("/", "\\")
end

-- Vertical window of the sheet's own lip, from the row scan above.
local function LipCoords(tex)
    local name = TextureName(tex)
    if name == "136544" or name:find("ui-character-activetab", 1, true) then
        return 29 / 64, 32 / 64
    end
    if name == "136564" or name:find("ui-character-inactivetab", 1, true) then
        return 23 / 32, 26 / 32
    end
    return nil
end

local function ShownLipSource(btn)
    local best, bestW
    local regions = { btn:GetRegions() }
    for i = 1, #regions do
        local region = regions[i]
        if region ~= btn.lip and region.IsShown and region:IsShown() and region.GetTexture and region.GetWidth then
            local v0 = LipCoords(region:GetTexture())
            local w = region:GetWidth() or 0
            if v0 and w > (bestW or 0) then
                best, bestW = region, w
            end
        end
    end
    return best
end

local function ApplyLip(btn)
    local strip = btn.lip
    if not strip then return end
    local source = ShownLipSource(btn)
    if not source then
        strip:Hide()
        return
    end
    local v0, v1 = LipCoords(source:GetTexture())
    local u0, u1 = 0.15625, 0.84375
    local ok, a, b, c, d, e = pcall(source.GetTexCoord, source)
    if ok and a and e and e > a then
        u0, u1 = a, e
    elseif ok and a and b and not e and b > a then
        u0, u1 = a, b
    end
    strip:SetTexture(source:GetTexture())
    strip:SetTexCoord(u0, u1, v0, v1)
    strip:Show()
end

local function ApplyTabFace(btn, mode)
    if not btn then return end
    if mode == "active" then
        if PanelTemplates_SelectTab then pcall(PanelTemplates_SelectTab, btn) end
    elseif PanelTemplates_DeselectTab then
        pcall(PanelTemplates_DeselectTab, btn)
    end
    ApplyLip(btn)
end

local function StackSplashLayers(panel)
    local win = panel.face
    local tabs = panel.versionTabs
    if not (win and tabs) then return end
    -- One level for every tab, above the face. Raising the selected tab let
    -- its lower art paint over the next tab's top.
    local base = (win:GetFrameLevel() or 1) + 4
    for i = 1, #tabs do
        tabs[i]:SetFrameLevel(base)
    end
end

local function Unclip(frame)
    if frame.SetClipsChildren then frame:SetClipsChildren(false) end
    if not frame.GetChildren then return end
    local kids = { frame:GetChildren() }
    for i = 1, #kids do
        Unclip(kids[i])
    end
end

local function HoldSplashTabWidth(btn)
    if btn._clerkHold then return end
    btn._clerkHold = true
    btn:HookScript("OnSizeChanged", function(self)
        if self._clerkSizing then return end
        local w = self:GetWidth()
        if w and abs(w - TAB_W) < 0.5 then return end
        self._clerkSizing = true
        self:SetWidth(TAB_W)
        self._clerkSizing = false
    end)
end

-- Right, down, up, and left past the button. The lip strip is ours and is skipped.
-- Hidden pieces have no edges until they show, so both states are read from
-- whichever tabs are showing them.
local function ArtOverhang(btn)
    local btnTop = btn:GetTop()
    local btnRight, btnBottom, btnLeft = btn:GetRight(), btn:GetBottom(), btn:GetLeft()
    if not btnTop or not btnRight or not btnBottom then return nil end
    local right, down, up, left = 0, 0, 0, 0
    local function Take(region)
        if not region or region == btn.lip or not region.GetTop then return end
        local top, r, bottom, lft = region:GetTop(), region:GetRight(), region:GetBottom(), region:GetLeft()
        if not top or not r or not bottom then return end
        right = max(right, r - btnRight)
        down = max(down, btnBottom - bottom)
        up = max(up, top - btnTop)
        if btnLeft and lft then left = max(left, btnLeft - lft) end
    end
    local regions = { btn:GetRegions() }
    for i = 1, #regions do Take(regions[i]) end
    if btn.GetChildren then
        local kids = { btn:GetChildren() }
        for i = 1, #kids do
            local more = { kids[i]:GetRegions() }
            for j = 1, #more do Take(more[j]) end
        end
    end
    return right, down, up, left
end

-- How far a short piece of the face sticks below the top while also sticking
-- out to the left. The full-height side border is ignored: shifting under
-- that would drop the tabs off the window. 32px is this frame's corner.
local function HeaderReach(panel)
    local face = panel.face
    if not face or not face:IsShown() or not face.GetTop then return TITLE_REACH end
    local faceTop, faceLeft = face:GetTop(), face:GetLeft()
    local faceH = face:GetHeight() or 0
    if not faceTop or not faceLeft or faceH < 1 then return TITLE_REACH end
    local reach = 0
    local regions = { face:GetRegions() }
    for i = 1, #regions do
        local region = regions[i]
        local top, bottom, left = region:GetTop(), region:GetBottom(), region:GetLeft()
        if top and bottom and left and left < faceLeft - 0.5 then
            local height = top - bottom
            local depth = faceTop - bottom
            if height > 0 and height < faceH * 0.45 and depth > reach then
                reach = depth
            end
        end
    end
    if reach < 1 then return TITLE_REACH end
    return reach
end

local function PieceFloors(btn)
    if btn.LeftActive or btn.RightActive or btn.MiddleActive then
        return FALLBACK_RIGHT, PANEL_DOWN
    end
    return FALLBACK_RIGHT, CHAR_DOWN
end

local function FitVersionTabs(panel)
    local tabs = panel.versionTabs
    if not tabs then return end
    local right, down, up, left = 0, 0, 0, 0
    local downFloor = CHAR_DOWN
    for i = 1, #tabs do
        local btn = tabs[i]
        if btn:IsShown() then
            local _, pieceDown = PieceFloors(btn)
            downFloor = max(downFloor, pieceDown)
            if panel:IsShown() then
                local r, d, u, l = ArtOverhang(btn)
                if r then
                    right = max(right, r)
                    down = max(down, d)
                    up = max(up, u)
                    left = max(left, l or 0)
                end
            end
        end
    end
    right = max(right, FALLBACK_RIGHT)
    down = max(down, downFloor)
    local y0 = max(TAB_TOP, HeaderReach(panel) + TAB_CLEAR) + up
    local step = TAB_H + down + up + TAB_CLEAR
    local x = -(right + TAB_CLEAR)
    for i = 1, #tabs do
        local btn = tabs[i]
        if btn:IsShown() then
            btn:ClearAllPoints()
            btn:SetPoint("TOPRIGHT", panel, "TOPLEFT", x, -(y0 + (i - 1) * step))
            if btn.lip then
                btn.lip:ClearAllPoints()
                btn.lip:SetPoint("TOPLEFT", btn, "TOPLEFT", LIP_INSET, up)
                btn.lip:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -LIP_INSET, up)
                btn.lip:SetHeight(LIP_H)
            end
        end
    end
    if panel.SetClampRectInsets then
        panel:SetClampRectInsets(-(TAB_W + right + left + 2), 0, -(up + 2), -(down + 2))
    end
    if panel.SetClipsChildren then panel:SetClipsChildren(false) end
    local face = panel.face
    if face and face.SetClipsChildren then face:SetClipsChildren(false) end
    StackSplashLayers(panel)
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
    FitVersionTabs(panel)
    if panel.scroll then
        panel.scroll:SetVerticalScroll(0)
        if panel.scrollBar then panel.scrollBar:SetValue(0) end
    end
    LayoutBody(panel)
    C_Timer.After(0, function()
        if panel:IsShown() then
            FitVersionTabs(panel)
            LayoutBody(panel)
        end
    end)
end

local function CreateVersionTab(panel, index)
    local name = "CrateClerkSplashTab" .. index
    local ok, btn = pcall(CreateFrame, "Button", name, panel, "CharacterFrameTabButtonTemplate")
    if not ok or not btn then
        btn = CreateFrame("Button", name, panel, "PanelTabButtonTemplate")
    end
    btn:SetID(index)
    btn:SetSize(TAB_W, TAB_H)
    btn:RegisterForClicks("LeftButtonUp")
    Unclip(btn)
    HoldSplashTabWidth(btn)
    local lip = btn:CreateTexture(nil, "ARTWORK")
    lip:SetPoint("TOPLEFT", btn, "TOPLEFT", LIP_INSET, 0)
    lip:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -LIP_INSET, 0)
    lip:SetHeight(LIP_H)
    lip:Hide()
    btn.lip = lip
    btn:SetScript("OnClick", function(self)
        ShowVersion(panel, self.version)
    end)
    return btn
end

-- Show or hide z-patch tabs to match "Show minor patches", then restack.
local function LayoutVersionTabs(panel)
    local versions = SplashVersionList()
    local buttons = panel.versionTabs or {}
    for i = 1, #versions do
        local btn = buttons[i]
        if not btn then
            btn = CreateVersionTab(panel, i)
            buttons[i] = btn
        end
        local key = versions[i]
        btn.version = key
        btn:SetText(key)
        btn:SetWidth(TAB_W)
        btn:Show()
    end
    for i = #versions + 1, #buttons do
        buttons[i]:Hide()
    end
    panel.versionTabs = buttons
    if panel.SetClipsChildren then panel:SetClipsChildren(false) end
    FitVersionTabs(panel)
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

    -- Below the title bar, in the content area, clear of the close button and the heading.
    local patchLabel = face:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    patchLabel:SetJustifyH("RIGHT")
    patchLabel:SetJustifyV("MIDDLE")
    patchLabel:SetWordWrap(false)
    patchLabel:SetText("Show minor patches")
    if ns.UseQuestFont then ns.UseQuestFont(patchLabel, 11) end
    patchLabel:SetPoint("RIGHT", face, "TOPRIGHT", -18, -46)

    local patch = CreateFrame("CheckButton", nil, face, "UICheckButtonTemplate")
    patch:SetSize(18, 18)
    patch:SetPoint("RIGHT", patchLabel, "LEFT", -4, 0)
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
    frame.heading:SetPoint("TOPLEFT", face, "TOPLEFT", 18, -36)
    frame.heading:SetPoint("TOPRIGHT", patch, "LEFT", -12, 10)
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
    hold:SetPoint("TOPLEFT", face, "TOPLEFT", 18, -62)
    hold:SetPoint("TOPRIGHT", face, "TOPRIGHT", -14, -62)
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
                FitVersionTabs(frame)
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
