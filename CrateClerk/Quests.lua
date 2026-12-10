-- Writ completion from the game's permanent quest-completed flag (one-time writs).
-- Internal keys are real writ itemIDs and questIDs; titles are only for learning/UI.
local ADDON, ns = ...

local format = string.format

local function CharKey()
    return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "")
end
ns.CharKey = CharKey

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

local function IgnoredTitle(title)
    if type(title) ~= "string" or title == "" then return false end
    local bag = ns.IGNORE_QUEST_TITLES
    return bag and bag[title:lower()] == true
end

-- learned[questID] = writItemID (number). Legacy string titles are migrated in Boot.
local function QuestBook()
    return ns.db and ns.db.learned or {}
end

local function OrderForLearned(value)
    if type(value) == "number" then return ns.writByItemID[value] end
    if type(value) == "string" then return ns.writByTitle[value] end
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
ns.WritQuestInLog = InLog

local function QuestFlagged(questID)
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        return C_QuestLog.IsQuestFlaggedCompleted(questID) and true or false
    end
    if IsQuestFlaggedCompleted then
        return IsQuestFlaggedCompleted(questID) and true or false
    end
    return false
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

-- Quest→writ index and WritDone results are expensive if rebuilt per writ per bag event.
local byWritCache
local writDoneCache = {}

function ns.InvalidateQuestWritCache()
    byWritCache = nil
    wipe(writDoneCache)
end

local function QuestsForWrits()
    if byWritCache then return byWritCache end
    local byWrit = {}
    for questID, writID in pairs(QuestBook()) do
        local key = type(writID) == "number" and writID or (OrderForLearned(writID) and ns.WritKey(OrderForLearned(writID)))
        if key then
            byWrit[key] = byWrit[key] or {}
            byWrit[key][#byWrit[key] + 1] = questID
        end
    end
    byWritCache = byWrit
    return byWrit
end
ns.QuestsForWrits = QuestsForWrits

-- Permanent completion from the client's quest-completed flag (per character).
-- Optional byWrit avoids a map rebuild when the caller already has one.
function ns.WritDone(order, byWrit)
    local key = ns.WritKey(order)
    if not key then return false end
    local cached = writDoneCache[key]
    if cached ~= nil then return cached end
    byWrit = byWrit or QuestsForWrits()
    local quests = byWrit[key]
    local done = false
    if quests then
        for _, questID in ipairs(quests) do
            if QuestFlagged(questID) then
                done = true
                break
            end
        end
    end
    writDoneCache[key] = done
    return done
end

-- Owns the writ item (bags and/or bank) and has not completed that writ.
function ns.OwnsIncompleteWrit(order, byWrit, ownedSet)
    if not order or ns.WritDone(order, byWrit) then return false end
    local writID = ns.WritItemID and ns.WritItemID(order) or ns.WritKey(order)
    if not writID then return false end
    if ownedSet then return ownedSet[writID] and true or false end
    local bags, bank = ns.CountStock(writID, true)
    return ((bags or 0) + (bank or 0)) > 0
end

-- On the writ quest (quest log), incomplete.
function ns.OnWritQuest(order, byWrit)
    if not order or ns.WritDone(order, byWrit) then return false end
    local key = ns.WritKey(order)
    if not key then return false end
    for _, questID in ipairs((byWrit or QuestsForWrits())[key] or {}) do
        if InLog(questID) then return true, questID end
    end
    return false
end

-- Quest-log state wins over "owned but not started" when both apply.
-- Optional byWrit / ownedSet let callers batch bag work once per refresh.
function ns.IncompleteWritEngagement(order, byWrit, ownedSet)
    if not order or ns.WritDone(order, byWrit) then return nil end
    if ns.OnWritQuest(order, byWrit) then return "quest" end
    if ns.OwnsIncompleteWrit(order, byWrit, ownedSet) then return "owned" end
    return nil
end

function ns.WritStatus(order, byWrit)
    byWrit = byWrit or QuestsForWrits()
    if ns.WritDone(order, byWrit) then return "done" end
    local key = ns.WritKey(order)
    if not key then return end
    local found
    for _, questID in ipairs(byWrit[key] or {}) do
        if InLog(questID) then
            if ReadyToHand(questID) then return "ready" end
            found = "short"
        end
    end
    return found
end

-- Bags first, then bank: where the required delivery item sits.
function ns.WritRequiredItemWhere(order)
    if not order or not order.item then return nil end
    local bags, bank = ns.CountStock(order.item, true)
    if (bags or 0) > 0 then return "bags" end
    if (bank or 0) > 0 then return "bank" end
    return nil
end

function ns.CheckWritsToday(announce)
    local flagged = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted
    if not flagged and not IsQuestFlaggedCompleted then
        if announce then ns.Say("|cffff4040This client cannot check quest completion.|r") end
        return
    end
    local known, found, seen = 0, 0, {}
    for questID, value in pairs(QuestBook()) do
        local order = OrderForLearned(value)
        local key = order and ns.WritKey(order)
        if key and not seen[key] then
            seen[key] = true
            known = known + 1
            if ns.WritDone(order) then found = found + 1 end
        end
    end
    if announce then
        if known == 0 then
            ns.Say("No writ quests learned yet. They learn in the background at login, or when you accept/turn in a writ.")
        else
            ns.Say(format("Scanned %d writ quest(s): %d completed.", known, found))
        end
    end
    if ns.InvalidateQuestWritCache then ns.InvalidateQuestWritCache() end
    if ns.Refresh then ns.Refresh() end
    if ns.RefreshItemTints then ns.RefreshItemTints() end
end

local scanning, quietScan, recheck

local function LearnQuest(questID, title)
    if IgnoredTitle(title) then return end
    Indexes()
    local order = title and strict[title:lower()]
    local writID = order and ns.WritKey(order)
    if not writID or ns.db.learned[questID] == writID then return end
    ns.db.learned[questID] = writID
    if ns.InvalidateQuestWritCache then ns.InvalidateQuestWritCache() end
    if not quietScan then ns.Say(format("Quest %d = item %d (%s)", questID, writID, order.title)) end
    if not recheck then
        recheck = true
        C_Timer.After(2, function()
            recheck = false
            ns.CheckWritsToday(false)
        end)
    end
end

-- Internal background learning of writ questID -> writ itemID. Not a user slash command.
function ns.LearnWritQuestRange(fromID, toID, quiet)
    if not (C_QuestLog and C_QuestLog.GetTitleForQuestID) then return end
    if not fromID or not toID or toID < fromID or (toID - fromID) > 5000 then return end
    scanning, quietScan = true, quiet and true or false
    for questID = fromID, toID do
        local title = C_QuestLog.GetTitleForQuestID(questID)
        if title then
            LearnQuest(questID, title)
        elseif C_QuestLog.RequestLoadQuestByID then
            C_QuestLog.RequestLoadQuestByID(questID)
        end
    end
end

function ns.OnQuestData(questID, success)
    if not scanning or not success then return end
    if C_QuestLog and C_QuestLog.GetTitleForQuestID then
        LearnQuest(questID, C_QuestLog.GetTitleForQuestID(questID))
    end
end

function ns.OnQuestAccepted(questID)
    questID = tonumber(questID)
    if not questID then return end
    Indexes()
    quietScan = true
    if C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local title = C_QuestLog.GetTitleForQuestID(questID)
        if IgnoredTitle(title) then return end
        if title then
            LearnQuest(questID, title)
        elseif C_QuestLog.RequestLoadQuestByID then
            C_QuestLog.RequestLoadQuestByID(questID)
            scanning = true
        end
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
    for _, title in ipairs(titles) do
        if IgnoredTitle(title) then
            if ns.Refresh then ns.Refresh() end
            return
        end
    end
    local mapped = QuestBook()[questID]
    local order = OrderForLearned(mapped)
    if not order then
        for _, title in ipairs(titles) do
            order = loose[title:lower()]
            if order then break end
        end
        local writID = order and ns.WritKey(order)
        if writID and questID then ns.db.learned[questID] = writID end
    end
    if ns.db.debug then
        ns.Say(format("turned in %s (%s) -> %s", tostring(questID),
            #titles > 0 and table.concat(titles, " / ") or "no title",
            order and order.title or "no writ"))
    end
    if order then
        if ns.InvalidateQuestWritCache then ns.InvalidateQuestWritCache() end
        if ns.Refresh then ns.Refresh() end
        if ns.RefreshItemTints then ns.RefreshItemTints() end
    end
end

function ns.KnownWritCount()
    local seen, count = {}, 0
    for _, value in pairs(QuestBook()) do
        local order = OrderForLearned(value)
        local key = order and ns.WritKey(order)
        if key and not seen[key] then
            seen[key] = true
            count = count + 1
        end
    end
    return count
end

-- Clear legacy daily-expiry "done" timestamps (writs are one-time now).
function ns.ClearLegacyWritDone(db)
    db = db or ns.db
    if not db or db.writOnce then return end
    db.done = {}
    db.writOnce = 1
end

local function QuestFlaggedAny(questID)
    questID = tonumber(questID)
    if not questID then return false end
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        return C_QuestLog.IsQuestFlaggedCompleted(questID) and true or false
    end
    if IsQuestFlaggedCompleted then
        return IsQuestFlaggedCompleted(questID) and true or false
    end
    return false
end

local function PlayerFaction()
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    if faction == "Alliance" or faction == "Horde" then return faction end
end

-- Faction-specific one-time trade-post quests (not writ catalog rows).
function ns.TradeQuestID(spec)
    if type(spec) ~= "table" then return nil end
    local faction = PlayerFaction()
    if faction and spec[faction] then return spec[faction] end
    -- Fallback: either ID completed counts if faction APIs are unavailable.
    return spec.Alliance or spec.Horde
end

function ns.TradeQuestDone(spec)
    if type(spec) ~= "table" then return false end
    local faction = PlayerFaction()
    if faction and spec[faction] then
        return QuestFlaggedAny(spec[faction])
    end
    -- No faction: treat done if either side's ID is flagged (rare).
    return QuestFlaggedAny(spec.Alliance) or QuestFlaggedAny(spec.Horde)
end

function ns.YoureHiredDone()
    return ns.TradeQuestDone(ns.YOURE_HIRED)
end

function ns.SpecialDeliveriesDone()
    return ns.TradeQuestDone(ns.SPECIAL_DELIVERIES)
end

-- True when the corner warning icon should show.
function ns.TradeQuestWarningNeeded()
    return not ns.YoureHiredDone() or not ns.SpecialDeliveriesDone()
end
