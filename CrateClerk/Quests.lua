-- Writ turn-in memory: delivered today, ready to hand in, and quest-id learning.
local ADDON, ns = ...

local format = string.format

local function CharKey()
    return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "")
end

local function ResetDelay()
    local seconds = GetQuestResetTime and GetQuestResetTime()
    if not seconds or seconds <= 0 then seconds = 86400 end
    return seconds
end

function ns.WritDone(order)
    local book = ns.db and ns.db.done and ns.db.done[CharKey()]
    local untilWhen = book and book[order.title]
    return untilWhen ~= nil and untilWhen > time()
end

function ns.MarkWrit(order, on)
    local db = ns.db
    db.done[CharKey()] = db.done[CharKey()] or {}
    db.done[CharKey()][order.title] = on and (time() + ResetDelay()) or nil
end

function ns.DropExpiredWrits()
    local now = time()
    for _, book in pairs(ns.db.done or {}) do
        for title, untilWhen in pairs(book) do
            if untilWhen <= now then book[title] = nil end
        end
    end
end

local loose, strict

local function Indexes()
    if loose then return end
    loose, strict = {}, {}
    for _, order in ipairs(ns.WRITS) do
        local full = order.title:lower()
        local tail = full:gsub("^craftsman's writ: ", "")
        strict[full], strict[tail] = order, order
        loose[full], loose[tail], loose[order.label:lower()] = order, order, order
    end
end

local function QuestBook()
    local map = {}
    for id, title in pairs(ns.db.learned or {}) do map[id] = title end
    return map
end

local function LogIndex(questID)
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
        return C_QuestLog.GetLogIndexForQuestID(questID)
    end
    if GetQuestLogIndexByID then return GetQuestLogIndexByID(questID) end
end

local function InLog(questID)
    if C_QuestLog and C_QuestLog.IsOnQuest then
        return C_QuestLog.IsOnQuest(questID) and true or false
    end
    local index = LogIndex(questID)
    return index and index > 0
end

local function ObjectivesFinished(questID)
    local read = C_QuestLog and C_QuestLog.GetQuestObjectives
    if type(read) ~= "function" then return nil end
    local objectives = read(questID)
    if type(objectives) ~= "table" or #objectives == 0 then return nil end
    for _, objective in ipairs(objectives) do
        if type(objective) == "table" then
            if objective.finished ~= true then
                local done = tonumber(objective.numFulfilled)
                local need = tonumber(objective.numRequired)
                if not (done and need and done >= need) then return false end
            end
        end
    end
    return true
end

local function ReadyToHand(questID)
    if not InLog(questID) then return false end
    if ObjectivesFinished(questID) == false then return false end
    if C_QuestLog and C_QuestLog.ReadyForTurnIn then
        return C_QuestLog.ReadyForTurnIn(questID) == true
    end
    if C_QuestLog and C_QuestLog.IsComplete then
        return C_QuestLog.IsComplete(questID) == true
    end
    if IsQuestComplete then return IsQuestComplete(questID) and true or false end
    local index = LogIndex(questID)
    if not index or index == 0 then return false end
    if C_QuestLog and C_QuestLog.GetInfo then
        local info = C_QuestLog.GetInfo(index)
        return info and info.isComplete == true
    end
    if GetQuestLogTitle then
        local _, _, _, _, _, _, complete = GetQuestLogTitle(index)
        return complete == 1
    end
    return false
end

local function QuestsForWrits()
    local byTitle = {}
    for questID, title in pairs(QuestBook()) do
        byTitle[title] = byTitle[title] or {}
        byTitle[title][#byTitle[title] + 1] = questID
    end
    return byTitle
end
ns.QuestsForWrits = QuestsForWrits

function ns.WritStatus(order, byTitle)
    if ns.WritDone(order) then return "done" end
    local found
    for _, questID in ipairs((byTitle or QuestsForWrits())[order.title] or {}) do
        if InLog(questID) then
            if ReadyToHand(questID) then return "ready" end
            found = "short"
        end
    end
    return found
end

function ns.CheckWritsToday(announce)
    local flagged = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted
    if not flagged then
        if announce then ns.Say("|cffff4040This client cannot check quest completion.|r") end
        return
    end
    local known, found = 0, 0
    for _, title in pairs(QuestBook()) do
        local order = ns.writByTitle[title]
        if order then
            known = known + 1
        end
    end
    for questID, title in pairs(QuestBook()) do
        local order = ns.writByTitle[title]
        if order and flagged(questID) then
            found = found + 1
            ns.MarkWrit(order, true)
        end
    end
    if announce then
        if known == 0 then
            ns.Say("No writ quests learned yet. Use /clerk scan <from> <to>.")
        else
            ns.Say(format("Checked %d writ quest(s): %d turned in today.", known, found))
        end
    end
    if ns.Refresh then ns.Refresh() end
end

local scanning, quietScan, recheck

local function LearnQuest(questID, title)
    Indexes()
    local order = title and strict[title:lower()]
    if not order or ns.db.learned[questID] == order.title then return end
    ns.db.learned[questID] = order.title
    if not quietScan then ns.Say(format("Quest %d = %s", questID, order.title)) end
    if not recheck then
        recheck = true
        C_Timer.After(2, function()
            recheck = false
            ns.CheckWritsToday(false)
        end)
    end
end

function ns.ScanQuestRange(fromID, toID, quiet)
    if not (C_QuestLog and C_QuestLog.GetTitleForQuestID) then
        if not quiet then ns.Say("|cffff4040This client cannot look up quest titles.|r") end
        return
    end
    if not fromID or not toID or toID < fromID or (toID - fromID) > 5000 then
        ns.Say("Usage: /clerk scan <from> <to>  (at most 5000 ids)")
        return
    end
    scanning, quietScan = true, quiet and true or false
    for questID = fromID, toID do
        local title = C_QuestLog.GetTitleForQuestID(questID)
        if title then
            LearnQuest(questID, title)
        elseif C_QuestLog.RequestLoadQuestByID then
            C_QuestLog.RequestLoadQuestByID(questID)
        end
    end
    if not quiet then
        ns.Say(format("Scanning quests %d-%d. Matches print as they load.", fromID, toID))
    end
end

function ns.OnQuestData(questID, success)
    if not scanning or not success then return end
    if C_QuestLog and C_QuestLog.GetTitleForQuestID then
        LearnQuest(questID, C_QuestLog.GetTitleForQuestID(questID))
    end
end

local lastTitle

function ns.NoteQuestTitle(title)
    if type(title) == "string" and title ~= "" then lastTitle = title end
end

function ns.OnQuestTurnedIn(questID)
    Indexes()
    local titles = {}
    if lastTitle then titles[#titles + 1] = lastTitle end
    if C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local title = C_QuestLog.GetTitleForQuestID(questID)
        if title then titles[#titles + 1] = title end
    end
    lastTitle = nil
    local mapped = QuestBook()[questID]
    local order = mapped and ns.writByTitle[mapped]
    if not order then
        for _, title in ipairs(titles) do
            order = loose[title:lower()]
            if order then break end
        end
        if order and questID then ns.db.learned[questID] = order.title end
    end
    if ns.db.debug then
        ns.Say(format("turned in %s (%s) -> %s", tostring(questID),
            #titles > 0 and table.concat(titles, " / ") or "no title",
            order and order.title or "no writ"))
    end
    if order then
        ns.MarkWrit(order, true)
        if ns.Refresh then ns.Refresh() end
    end
end

function ns.KnownWritCount()
    local seen, count = {}, 0
    for _, title in pairs(QuestBook()) do
        if ns.writByTitle[title] and not seen[title] then
            seen[title] = true
            count = count + 1
        end
    end
    return count
end
