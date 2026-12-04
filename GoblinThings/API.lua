local _, ns = ...

-- The ONLY file that calls Blizzard game APIs (spec 2026-10-13-goblin-things-
-- design.md). Everything is defensive: a missing API or an odd return means
-- "no answer", never an error. Every Blizzard call goes through attempt(),
-- which pcalls it and remembers the message under the call's name so
-- /gt probe can say why a call went quiet.
local API = {}
ns.API = API

local errors = {}

local function finish(name, ok, ...)
    if ok then
        return ...
    end
    errors[name] = tostring((...))
    return nil
end

local function attempt(name, fn, ...)
    return finish(name, pcall(fn, ...))
end

-- attempt() for a function that may not exist on this client.
local function call(name, fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    return attempt(name, fn, ...)
end

-- name -> message for every call that has thrown since login.
function API.Errors()
    local copy = {}
    for name, message in pairs(errors) do
        copy[name] = message
    end
    return copy
end

function API.ShiftDown()
    return call("IsShiftKeyDown", IsShiftKeyDown) and true or false
end

-- ---- NPC quest windows (from GoblinQuest's API.lua) ----

local function count(n)
    return (type(n) == "number" and n > 0) and math.floor(n) or 0
end

local function str(t)
    return (type(t) == "string") and t or nil
end

local function gossipList(fn, name, keep)
    local out = {}
    local list = call(name, fn)
    if type(list) == "table" then
        for _, q in ipairs(list) do
            if type(q) == "table" and type(q.questID) == "number" then
                out[#out + 1] = keep(q)
            end
        end
    end
    return out
end

-- The window the client just opened, as the plain table Hands.Decide reads.
-- A number the client will not give stays nil, and the Hands wait on nil.
-- An unknown isTrivial counts as trivial: never taken.
function API.NpcView(kind)
    local view = { kind = kind }
    if kind == "gossip" then
        local g = C_GossipInfo or {}
        view.active = gossipList(g.GetActiveQuests, "GetActiveQuests",
            function(q) return { arg = q.questID, questID = q.questID, complete = q.isComplete and true or false } end)
        view.available = gossipList(g.GetAvailableQuests, "GetAvailableQuests",
            function(q)
                return {
                    arg = q.questID,
                    questID = q.questID,
                    trivial = (q.isTrivial ~= false),
                    repeatable = q.repeatable and true or false,
                    ignored = q.isIgnored and true or false,
                    tag = (type(q.questInfoID) == "number") and q.questInfoID or nil,
                    title = str(q.title),
                }
            end)
        local n = call("GetNumActiveQuests", g.GetNumActiveQuests)
        view.numActive = (type(n) == "number") and n or nil
        n = call("GetNumAvailableQuests", g.GetNumAvailableQuests)
        view.numAvailable = (type(n) == "number") and n or nil
        local options = call("GetOptions", g.GetOptions)
        if type(options) == "table" then
            view.options = {}
            for i, o in ipairs(options) do
                if type(o) == "table" then
                    view.options[i] = { orderIndex = o.orderIndex, icon = o.icon, status = o.status }
                end
            end
        end
    elseif kind == "greeting" then
        view.active, view.available = {}, {}
        for i = 1, count(call("GetNumActiveQuests", GetNumActiveQuests)) do
            local _, complete = call("GetActiveTitle", GetActiveTitle, i)
            local activeQuestID = call("GetActiveQuestID", GetActiveQuestID, i)
            view.active[#view.active + 1] = {
                arg = i,
                questID = (type(activeQuestID) == "number") and activeQuestID or nil,
                complete = complete and true or false,
            }
        end
        for i = 1, count(call("GetNumAvailableQuests", GetNumAvailableQuests)) do
            local trivial, _, repeatable, _, questID, _, _, questInfoID =
                call("GetAvailableQuestInfo", GetAvailableQuestInfo, i)
            local title = call("GetAvailableTitle", GetAvailableTitle, i)
            view.available[#view.available + 1] = {
                arg = i,
                questID = (type(questID) == "number") and questID or nil,
                trivial = (trivial ~= false),
                repeatable = repeatable and true or false,
                tag = (type(questInfoID) == "number") and questInfoID or nil,
                title = str(title),
            }
        end
    elseif kind == "detail" or kind == "progress" or kind == "complete" then
        local questID = call("GetQuestID", GetQuestID)
        if kind == "detail" then
            view.pvp = call("QuestFlagsPVP", QuestFlagsPVP) and true or false
            view.auto = call("QuestGetAutoAccept", QuestGetAutoAccept) and true or false
            view.group = call("GetSuggestedGroupSize", GetSuggestedGroupSize)
            if type(view.group) ~= "number" then view.group = nil end
            view.title = str(call("GetTitleText", GetTitleText))
            local tagInfo
            if type(questID) == "number" and C_QuestLog and C_QuestLog.GetQuestTagInfo then
                tagInfo = call("GetQuestTagInfo", C_QuestLog.GetQuestTagInfo, questID)
            end
            view.tag = (type(tagInfo) == "table" and type(tagInfo.tagID) == "number") and tagInfo.tagID or nil
        elseif kind == "progress" then
            view.completable = call("IsQuestCompletable", IsQuestCompletable) and true or false
            local money = call("GetQuestMoneyToGet", GetQuestMoneyToGet)
            view.money = (type(money) == "number") and money or nil
        elseif kind == "complete" then
            local choices = call("GetNumQuestChoices", GetNumQuestChoices)
            view.choices = (type(choices) == "number") and choices or nil
            local money = call("GetQuestMoneyToGet", GetQuestMoneyToGet)
            view.money = (type(money) == "number") and money or nil
        end
        view.questID = questID
    end
    return view
end

-- What each Hands op calls. Gossip selects by questID, the greeting pane by
-- index, as Blizzard's own buttons do.
local ACT = {
    selectActive = function(kind, arg)
        if kind == "gossip" then return C_GossipInfo.SelectActiveQuest(arg) end
        return SelectActiveQuest(arg)
    end,
    selectAvailable = function(kind, arg)
        if kind == "gossip" then return C_GossipInfo.SelectAvailableQuest(arg) end
        return SelectAvailableQuest(arg)
    end,
    accept = function() return AcceptQuest() end,
    acknowledge = function() return AcknowledgeAutoAcceptQuest() end,
    complete = function() return CompleteQuest() end,
    reward = function(_, arg) return GetQuestReward(arg) end,
}

function API.SelectGossipOption(orderIndex)
    call("SelectOptionByIndex", C_GossipInfo and C_GossipInfo.SelectOptionByIndex, orderIndex)
end

function API.NpcAct(kind, op, arg)
    local fn = ACT[op]
    if fn then
        attempt("NpcAct " .. op, fn, kind, arg)
    end
end

-- ---- vendor (from GoblinQuest's API.lua) ----

-- Sell price (copper) of an item: the 11th return of GetItemInfo.
local function sellPrice(itemID)
    if type(itemID) ~= "number" then
        return nil
    end
    local _, _, _, _, _, _, _, _, _, _, price = call("GetItemInfo", C_Item and C_Item.GetItemInfo, itemID)
    return (type(price) == "number") and price or nil
end

-- The bags and the window as the plain table Vendor.Plan reads. Money is
-- read here, so call this before any selling.
function API.MerchantView()
    local view = { slots = {}, shift = API.ShiftDown() }
    local c = C_Container or {}
    for bag = 0, 4 do
        local n = call("GetContainerNumSlots", c.GetContainerNumSlots, bag)
        for slot = 1, (type(n) == "number") and n or 0 do
            local info = call("GetContainerItemInfo", c.GetContainerItemInfo, bag, slot)
            if type(info) == "table" then
                view.slots[#view.slots + 1] = {
                    bag = bag,
                    slot = slot,
                    quality = info.quality,
                    hasNoValue = info.hasNoValue == true,
                    locked = info.isLocked == true,
                    count = info.stackCount or 1,
                    price = sellPrice(info.itemID),
                }
            end
        end
    end
    view.canRepair = call("CanMerchantRepair", CanMerchantRepair) and true or false
    local cost = call("GetRepairAllCost", GetRepairAllCost)
    view.repairCost = (type(cost) == "number") and cost or nil
    local money = call("GetMoney", GetMoney)
    view.money = (type(money) == "number") and money or nil
    return view
end

function API.SellSlot(bag, slot)
    call("UseContainerItem", C_Container and C_Container.UseContainerItem, bag, slot)
end

function API.RepairAll()
    call("RepairAllItems", RepairAllItems)  -- no argument: own gold
end

-- ---- trainer (Blizzard_TrainerUI/Mainline: GetNumTrainerServices, GetTrainerServiceInfo,
-- GetTrainerServiceCost, BuyTrainerService; TrainerDocumentation.lua: C_Trainer.GetTrainerType) ----

-- The window as the plain table Trainer.Next reads; the list is what the
-- trainer's filters show. Money is read here, after the last purchase landed.
function API.TrainerView()
    local view = { shift = API.ShiftDown() }
    view.trainerType = call("GetTrainerType", C_Trainer and C_Trainer.GetTrainerType)
    local money = call("GetMoney", GetMoney)
    view.money = (type(money) == "number") and money or nil
    local n = call("GetNumTrainerServices", GetNumTrainerServices)
    if type(n) ~= "number" then
        return view  -- no count is no list, not an empty one (Trainer.Confirm)
    end
    view.services = {}
    for index = 1, count(n) do
        local name, serviceType, _, _, rank = call("GetTrainerServiceInfo", GetTrainerServiceInfo, index)
        local cost, isProfession = call("GetTrainerServiceCost", GetTrainerServiceCost, index)
        view.services[index] = {
            index = index,
            name = str(name),
            rank = str(rank),
            type = str(serviceType),
            cost = (type(cost) == "number") and cost or nil,
            isProfession = isProfession and isProfession ~= 0 or false,
        }
    end
    return view
end

function API.BuyTrainerService(index)
    call("BuyTrainerService", BuyTrainerService, index)
end

-- ---- loot (Mainline/LootFrame.lua: GetNumLootItems, GetLootSlotInfo, LootSlot) ----

-- { { slot, locked } ... }. locked is GetLootSlotInfo's sixth return, read
-- truthy as LootFrame does; nil when the game would not describe the slot.
function API.LootView()
    local view = {}
    local n = call("GetNumLootItems", GetNumLootItems)
    for slot = 1, count(n) do
        local texture, _, _, _, _, locked = call("GetLootSlotInfo", GetLootSlotInfo, slot)
        local entry = { slot = slot }
        if texture ~= nil then
            entry.locked = locked and true or false
        end
        view[#view + 1] = entry
    end
    return view
end

function API.TakeLoot(slot)
    call("LootSlot", LootSlot, slot)
end

-- ---- camera (CVarDocumentation.lua: C_CVar.GetCVar / SetCVar) ----

function API.GetCVar(name)
    return call("GetCVar", C_CVar and C_CVar.GetCVar, name)
end

function API.SetCVar(name, value)
    call("SetCVar", C_CVar and C_CVar.SetCVar, name, value)
end

-- ---- /gt probe's candidates (docs/cvar-candidates.md): read only, nothing is set ----

function API.GetCVarDefault(name)
    return call("GetCVarDefault", C_CVar and C_CVar.GetCVarDefault, name)
end

-- ContainerDocumentation.lua: "sort" is sort right to left, "insert" is new items left to right.
local BAG = {
    sort = { get = "GetSortBagsRightToLeft", set = "SetSortBagsRightToLeft" },
    insert = { get = "GetInsertItemsLeftToRight", set = "SetInsertItemsLeftToRight" },
}

-- true or false; nil is no answer.
function API.BagDirection(which)
    local names = BAG[which]
    return names and call(names.get, C_Container and C_Container[names.get])
end

function API.SetBagDirection(which, on)
    local names = BAG[which]
    if names then
        call(names.set, C_Container and C_Container[names.set], on == true)
    end
end

-- ConsoleDocumentation.lua:59: how many commands and CVars the game lists for an addon, or nil.
function API.ConsoleCommandCount()
    local list = call("ConsoleGetAllCommands", ConsoleGetAllCommands)
    return type(list) == "table" and #list or nil
end

-- ---- declines: what Blizzard's own popups call ----

-- Blizzard_StaticPopup_Game/GameDialogDefs.lua, DUEL_REQUESTED's decline.
function API.CancelDuel()
    call("CancelDuel", CancelDuel)
end

-- Blizzard_FrameXML/GuildInviteFrame.xml, the Decline button.
function API.DeclineGuild()
    call("DeclineGuild", DeclineGuild)
end

-- ---- accepts: what Blizzard's own popups call ----

-- A PARTY_INVITE_REQUEST as Accept.Invite reads it. Guild and friend are
-- read from the inviter's GUID the way Blizzard_UIPanels_Game/Shared/
-- SocialQueue.lua does; a Battle.net friend counts as a friend. plain: no
-- roles offered and no party sync, so Blizzard shows PARTY_INVITE
-- (Blizzard_Game/*/EventImplementation.lua, HandlePartyInviteRequest).
-- dropsQueue: Blizzard's own "accepting will remove you from the queue" test.
function API.InviterView(name, roles, questSession, guid)
    local view = {
        name = str(name),
        plain = not (roles or questSession),  -- Classic's handler never reads questSession: unsent is none
    }
    if type(guid) == "string" and guid ~= "" then
        view.guild = call("IsGuildMember", IsGuildMember, guid) and true or false
        local friend = call("IsFriend", C_FriendList and C_FriendList.IsFriend, guid)
        local bnet = call("GetGameAccountInfoByGUID", C_BattleNet and C_BattleNet.GetGameAccountInfoByGUID, guid)
        view.friend = friend == true or type(bnet) == "table"
    end
    local drops = call("WillAcceptInviteRemoveQueues", WillAcceptInviteRemoveQueues)  -- true or false; nil: no answer
    if type(drops) == "boolean" then
        view.dropsQueue = drops
    end
    return view
end

-- PARTY_INVITE's Accept (Blizzard_StaticPopup_Game/GameDialogDefs.lua).
function API.AcceptInvite()
    call("AcceptGroup", AcceptGroup)
end

-- Closes PARTY_INVITE after API.AcceptInvite. Its OnHide declines an invite
-- its own button did not accept, so it is marked accepted first, as its
-- OnAccept does.
function API.HideInvitePopup()
    local dialog = call("StaticPopup_FindVisible", StaticPopup_FindVisible, "PARTY_INVITE")
    if type(dialog) == "table" then
        dialog.inviteAccepted = 1
        call("StaticPopup_Hide", StaticPopup_Hide, "PARTY_INVITE")
    end
end

-- A CONFIRM_SUMMON as Accept.Summon reads it. plain: the CONFIRM_SUMMON
-- popup, not the scenario or starting-area one (ShowSummonConfirmationDialog).
function API.SummonView(reason, skipping)
    local info = C_SummonInfo or {}
    local scenario = Enum and Enum.SummonReason and Enum.SummonReason.Scenario
    local inCombat = call("UnitAffectingCombat", UnitAffectingCombat, "player")
    if type(inCombat) ~= "boolean" then
        inCombat = nil  -- no answer: Accept.Summon waits on the player
    end
    return {
        summoner = str(call("GetSummonConfirmSummoner", info.GetSummonConfirmSummoner)),
        area = str(call("GetSummonConfirmAreaName", info.GetSummonConfirmAreaName)),
        plain = skipping == false and type(reason) == "number" and type(scenario) == "number" and reason ~= scenario,
        inCombat = inCombat,
        canTeleport = call("PlayerCanTeleport", PlayerCanTeleport) == true,
    }
end

-- CONFIRM_SUMMON's Accept, then the popup closed; it has no OnHide.
function API.ConfirmSummon()
    call("ConfirmSummon", C_SummonInfo and C_SummonInfo.ConfirmSummon)
    call("StaticPopup_Hide", StaticPopup_Hide, "CONFIRM_SUMMON")
end

-- The calls the accepts need that this client does not have, for the probe.
function API.MissingAcceptCalls()
    local have = {
        AcceptGroup = AcceptGroup, IsGuildMember = IsGuildMember,
        WillAcceptInviteRemoveQueues = WillAcceptInviteRemoveQueues,
        StaticPopup_FindVisible = StaticPopup_FindVisible, StaticPopup_Hide = StaticPopup_Hide,
        PlayerCanTeleport = PlayerCanTeleport,
        ["C_FriendList.IsFriend"] = C_FriendList and C_FriendList.IsFriend,
        ["C_BattleNet.GetGameAccountInfoByGUID"] = C_BattleNet and C_BattleNet.GetGameAccountInfoByGUID,
        ["C_SummonInfo.ConfirmSummon"] = C_SummonInfo and C_SummonInfo.ConfirmSummon,
    }
    local missing = {}
    for name, fn in pairs(have) do
        if type(fn) ~= "function" then
            missing[#missing + 1] = name
        end
    end
    table.sort(missing)
    return missing
end

-- ---- cinematics ----

-- CinematicFrame_CancelCinematic's call for a real (cancellable) cinematic.
function API.StopCinematic()
    call("StopCinematic", StopCinematic)
end

-- MovieFrameMixin:FinishMovie (Blizzard_FrameXML/MovieFrame.lua), what its
-- own confirm-skip button calls; only while the movie frame is up.
function API.FinishMovie()
    if MovieFrame and call("MovieFrame:IsShown", MovieFrame.IsShown, MovieFrame) then
        call("MovieFrame:FinishMovie", MovieFrame.FinishMovie, MovieFrame)
    end
end

function API.CinematicSummary()
    return str(call("GetCurrentCinematicSummary", GetCurrentCinematicSummary))
end

-- The English race file name (UnitRace's second return), or nil.
function API.Race()
    local _, race = call("UnitRace", UnitRace, "player")
    return str(race)
end

-- The map the client places the player on, or nil.
function API.PlayerMap()
    local map = call("GetBestMapForUnit", C_Map and C_Map.GetBestMapForUnit, "player")
    return (type(map) == "number" and map ~= 0) and map or nil
end

-- fn after `seconds`; at once if the client has no timer.
function API.After(seconds, fn)
    if C_Timer and C_Timer.After then
        call("C_Timer.After", C_Timer.After, seconds, fn)
    else
        fn()
    end
end

-- fn on the next frame, after Blizzard's own handler for the same event has
-- shown its frame; at once if the client has no timer.
function API.Later(fn)
    API.After(0, fn)
end

-- ---- quest tracker (spec 2026-10-13-tracker-sort-and-tabs-design.md) ----

-- The quests the game lists on a map (C_QuestLog.GetQuestsOnMap), raw; nil
-- when it gives no answer. TrackerSort.HereSet reads them.
function API.QuestsOnMap(mapID)
    if type(mapID) ~= "number" or not C_QuestLog then
        return nil
    end
    local pois = call("GetQuestsOnMap", C_QuestLog.GetQuestsOnMap, mapID)
    return type(pois) == "table" and pois or nil
end

-- What a tracked quest is sorted by. Only the ID is read from the tracker's
-- quest object; the rest is asked of the game, nil when it gives no answer.
-- here: TrackerSort.HereSet for the player's map, or nil when unknown.
function API.TrackerFacts(quest, here)
    if type(quest) ~= "table" or type(quest.GetID) ~= "function" then
        return {}
    end
    local id = attempt("quest:GetID", quest.GetID, quest)
    if type(id) ~= "number" or not C_QuestLog then
        return {}
    end
    local logIndex = call("GetLogIndexForQuestID", C_QuestLog.GetLogIndexForQuestID, id)
    local info = type(logIndex) == "number" and call("GetInfo", C_QuestLog.GetInfo, logIndex) or nil
    local onMap  -- nil: no answer, so Only this zone keeps it
    if type(here) == "table" then
        onMap = here[id] == true
    end
    return {
        level = (type(info) == "table" and type(info.level) == "number") and info.level or nil,
        finished = call("IsComplete", C_QuestLog.IsComplete, id) == true,
        onMap = onMap,
    }
end

-- The player's level, nil when the game gives no answer.
function API.PlayerLevel()
    local level = call("UnitLevel", UnitLevel, "player")
    return type(level) == "number" and level or nil
end

local trackerSorter

-- Whether every entry of shown is one of infos, none twice: a filter may
-- drop quests, but never invent or repeat one.
local function drawnFrom(shown, infos)
    if type(shown) ~= "table" then
        return false
    end
    local left = {}
    for _, info in ipairs(infos) do
        left[info] = true
    end
    for _, info in ipairs(shown) do
        if not left[info] then
            return false
        end
        left[info] = nil
    end
    return true
end

-- Stands in for QuestObjectiveTrackerMixin:BuildQuestWatchInfos: Blizzard's
-- list, filtered and reordered. A sorter that errors, or shows a quest
-- Blizzard did not give or one twice, gives Blizzard's list.
local function sortedWatchInfos(self)
    local infos = QuestObjectiveTrackerMixin.BuildQuestWatchInfos(self)
    if not trackerSorter then
        return infos
    end
    local ok, sorted = pcall(trackerSorter, infos)
    if ok and drawnFrom(sorted, infos) then
        return sorted
    end
    errors["Tracker sort"] = ok and "the sort showed a quest Blizzard did not give" or tostring(sorted)
    return infos
end

function API.RedrawTracker()
    if QuestObjectiveTracker and QuestObjectiveTracker.MarkDirty then
        attempt("QuestObjectiveTracker:MarkDirty", QuestObjectiveTracker.MarkDirty, QuestObjectiveTracker)
    end
end

-- sorter(infos) -> a reordered copy, or nil for Blizzard's order. XML
-- mixin= copies the mixin's methods onto the frame (no __index back to it),
-- so the wrapper, once in, stays in: setting the field to nil would delete
-- the tracker's own method. With no sorter it passes Blizzard's list through.
-- False when this client has no such tracker.
function API.SetTrackerSort(sorter)
    if not (QuestObjectiveTracker and QuestObjectiveTrackerMixin
        and type(QuestObjectiveTrackerMixin.BuildQuestWatchInfos) == "function") then
        errors["Tracker"] = "QuestObjectiveTracker or its BuildQuestWatchInfos is missing"
        return false
    end
    trackerSorter = sorter
    if sorter then
        QuestObjectiveTracker.BuildQuestWatchInfos = sortedWatchInfos
    end
    API.RedrawTracker()
    return true
end

-- The quest tracker's blocks for /gt probe, laid-out chain first (firstBlock
-- -> nextBlock), then any the module still holds outside it:
-- { id, shown, alpha, height, top, cached, inChain }. Also the module's cached
-- count and whether its container is stuck dirty (Blizzard_ObjectiveTracker-
-- Module.lua's CheckCachedBlocks re-places a turned-in quest's block by the
-- last layout's order while it fades). Nil when the tracker is missing.
function API.TrackerBlocks()
    local module = QuestObjectiveTracker
    if type(module) ~= "table" or type(module.usedBlocks) ~= "table" then
        return nil
    end
    local out, seen = {}, {}
    local function view(block, inChain)
        seen[block] = true
        out[#out + 1] = {
            id = block.id,
            shown = attempt("block:IsShown", block.IsShown, block) == true,
            alpha = attempt("block:GetAlpha", block.GetAlpha, block),
            height = block.height,
            top = attempt("block:GetTop", block.GetTop, block),
            cached = block.cached == true,
            inChain = inChain,
        }
    end
    local block = module.firstBlock
    while type(block) == "table" and not seen[block] do
        view(block, true)
        block = block.nextBlock
    end
    for _, blocks in pairs(module.usedBlocks) do
        for _, held in pairs(blocks) do
            if type(held) == "table" and not seen[held] then
                view(held, false)
            end
        end
    end
    local container = module.parentContainer
    return out, module.numCachedBlocks, type(container) == "table" and container.dirty == true
end

-- ---- world map (spec 2026-11-10-map-zone-readout-design.md) ----
-- As Blizzard's own area label finds the zone under the cursor
-- (Blizzard_SharedMapDataProviders/AreaLabelDataProvider.lua):
-- MapCanvasMixin's GetMapID, IsCanvasMouseFocusOrPinFocus (so a flight
-- point or quest pin under the cursor keeps its zone shown),
-- GetNormalizedCursorPosition and C_Map.GetMapInfoAtPosition.

local mapHover = { asked = 0, answered = 0 }

-- WorldMapFrame and its canvas container (the frame the map's own overlays
-- anchor to), or nil while the map is not loaded or lacks either.
function API.WorldMap()
    local map = WorldMapFrame
    if type(map) ~= "table" then
        return nil
    end
    local canvas = call("WorldMapFrame:GetCanvasContainer", map.GetCanvasContainer, map)
    if type(canvas) ~= "table" then
        return nil
    end
    return map, canvas
end

-- The ID of the map the world map shows, or nil.
function API.MapID(map)
    local shown = call("map:GetMapID", map.GetMapID, map)
    return type(shown) == "number" and shown or nil
end

-- The canvas the map's art and pins sit on, and its scale (it grows as the
-- map zooms; 1 when the game gives none), or nil without a canvas
-- (Blizzard_MapCanvas.lua: GetCanvas, GetCanvasScale).
function API.MapCanvas(map)
    local canvas = call("map:GetCanvas", map.GetCanvas, map)
    if type(canvas) ~= "table" then
        return nil
    end
    local scale = call("map:GetCanvasScale", map.GetCanvasScale, map)
    return canvas, (type(scale) == "number" and scale > 0) and scale or 1
end

-- The game's own entrance swirl for a kind of door: an atlas name the client
-- has just answered for, or nil (the pin then draws a coloured square). The
-- addon's one use of Blizzard art; seen in game 2026-11-19: both answer.
local ENTRANCE_ATLAS = { dungeon = "Dungeon", raid = "Raid" }

function API.EntranceIcon(kind)
    local atlas = ENTRANCE_ATLAS[kind]
    if not atlas then
        return nil
    end
    local info = call("GetAtlasInfo", C_Texture and C_Texture.GetAtlasInfo, atlas)
    return type(info) == "table" and atlas or nil
end

-- The player's map and spot on it in map percent, or nil where the game
-- gives none (an instance).
function API.PlayerPosition()
    local mapID = API.PlayerMap()
    if not mapID then
        return nil
    end
    local position = call("GetPlayerMapPosition", C_Map and C_Map.GetPlayerMapPosition, mapID, "player")
    if type(position) ~= "table" then
        return nil
    end
    local x, y = call("position:GetXY", position.GetXY, position)
    if type(x) ~= "number" or type(y) ~= "number" then
        return nil
    end
    return mapID, x * 100, y * 100
end

-- The shown map's ID and the one under the cursor (nil off the canvas, or
-- when the game names none there); nil, nil when the map gives no ID.
function API.MapUnderCursor(map)
    local shown = API.MapID(map)
    if not shown then
        return nil, nil
    end
    if not call("map:IsCanvasMouseFocusOrPinFocus", map.IsCanvasMouseFocusOrPinFocus, map) then
        return shown, nil
    end
    local x, y = call("map:GetNormalizedCursorPosition", map.GetNormalizedCursorPosition, map)
    if type(x) ~= "number" or type(y) ~= "number" then
        return shown, nil
    end
    mapHover.asked = mapHover.asked + 1
    local info = call("GetMapInfoAtPosition", C_Map and C_Map.GetMapInfoAtPosition, shown, x, y)
    if type(info) == "table" and type(info.mapID) == "number" then
        mapHover.answered = mapHover.answered + 1
        return shown, info.mapID
    end
    return shown, nil
end

-- How often MapUnderCursor asked the game this session, and how often a map came back.
function API.MapHoverCounts()
    return mapHover.asked, mapHover.answered
end

-- A map's name in the client's language, or nil.
function API.MapName(mapID)
    local info = call("GetMapInfo", C_Map and C_Map.GetMapInfo, mapID)
    return type(info) == "table" and str(info.name) or nil
end

-- The Apprentice spell of each gathering profession. Seen in game 2026-11-14:
-- each gives its profession's own icon.
local PROFESSION_SPELL = { herbs = 2366, ore = 2575, fish = 7620, skins = 8613 }

-- The game's icon for a gathering profession (C_Spell.GetSpellTexture,
-- SpellDocumentation.lua: nothing for a spell it does not know), or nil.
function API.ProfessionIcon(kind)
    local spell = PROFESSION_SPELL[kind]
    if not spell then
        return nil
    end
    local icon = call("GetSpellTexture", C_Spell and C_Spell.GetSpellTexture, spell)
    if type(icon) == "number" or type(icon) == "string" then
        return icon
    end
    return nil
end

-- ---- experience (spec 2026-11-11-kills-to-level-design.md) ----

-- The player's XP into this level and the level's size (UnitDocumentation.lua),
-- or nil unless the game gives both.
function API.PlayerXP()
    local xp = call("UnitXP", UnitXP, "player")
    local xpMax = call("UnitXPMax", UnitXPMax, "player")
    if type(xp) ~= "number" or type(xpMax) ~= "number" then
        return nil
    end
    return xp, xpMax
end

-- False at max level or with XP turned off, as Blizzard's ExpBar.lua asks
-- before drawing rested XP; a call this client lacks does not disqualify.
function API.CanEarnXP()
    if call("IsXPUserDisabled", IsXPUserDisabled) then
        return false
    end
    local rules = GameRulesUtil
    if type(rules) == "table" and call("IsPlayerAtEffectiveMaxLevel", rules.IsPlayerAtEffectiveMaxLevel) then
        return false
    end
    return true
end

-- Whether the game marks a value secret (SecureTypes.lua's issecretvalue): a
-- secret may not be compared, so ask before any `==`.
local function secret(v)
    return call("issecretvalue", issecretvalue, v) == true
end

-- text when it is a string the addon may read; nil for a secret value (asked
-- first) or anything else.
function API.Readable(text)
    if secret(text) then
        return nil
    end
    return str(text)
end

-- A global string by name (the game's own format strings), or nil.
function API.GlobalText(name)
    return str(_G[name])
end

-- ---- flyout bars (from Goblin Flyout's API.lua, folded in 2026-11-22; spec
-- 2026-11-22-flyout-merge-design.md): professions, action slots, macros, bags, spells ----

-- Whether another addon is loaded (AddOnsDocumentation.lua): false on no answer.
function API.AddOnLoaded(name)
    return call("IsAddOnLoaded", C_AddOns and C_AddOns.IsAddOnLoaded, name) == true
end

function API.InCombat()
    if not InCombatLockdown then
        return false
    end
    return attempt("InCombatLockdown", InCombatLockdown) and true or false
end

-- ---- professions ----

local MAX_SPELLS = 10  -- a profession lists one to three spells; this only bounds a junk count

local function spellBank()
    return Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
end

-- Enum.SpellBookItemType.Spell (1 in SpellBookConstantsDocumentation).
local function spellItemType()
    return Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell or 1
end

-- Whether casting the spell opens a crafting window: the check Blizzard's
-- Camelot profession tabs make (Blizzard_Professions\Camelot\
-- Blizzard_ProfessionsFrame.lua RefreshRightTab). nil when unknown.
local function opensCraftingUI(spellID)
    if not (C_TradeSkillUI and C_TradeSkillUI.CanTradeSkillShowCraftingUI) then
        return nil
    end
    local canShow = attempt("CanTradeSkillShowCraftingUI", C_TradeSkillUI.CanTradeSkillShowCraftingUI, spellID)
    if canShow == nil then
        return nil
    end
    return canShow and true or false
end

-- One profession as Professions.lua takes it, or nil.
local function rawProfession(index)
    local name, icon, rank, maxRank, numSpells, spellOffset, skillLine =
        attempt("GetProfessionInfo", GetProfessionInfo, index)
    if type(name) ~= "string" then
        return nil
    end
    local raw = { name = name, icon = icon, rank = rank, maxRank = maxRank, skillLine = skillLine,
        numSpells = numSpells, spells = {} }
    if type(numSpells) ~= "number" or type(spellOffset) ~= "number" then
        return raw
    end
    for i = 1, math.min(numSpells, MAX_SPELLS) do
        local info = attempt("GetSpellBookItemInfo", C_SpellBook.GetSpellBookItemInfo, spellOffset + i, spellBank())
        -- spellID only: actionID can be a flyout's ID (SpellBookDocumentation).
        if type(info) == "table" and type(info.spellID) == "number" then
            raw.spells[#raw.spells + 1] = {
                spellID = info.spellID, name = info.name, icon = info.iconID,
                isPassive = info.isPassive and true or false,
                isSpell = info.itemType == spellItemType(),
                craftingUI = opensCraftingUI(info.spellID),
            }
        end
    end
    return raw
end

-- The known professions in Blizzard's tab order (Professions.Indices): on
-- Camelot GetProfessions() returns prof1, prof2, firstAid, fishing, cooking.
-- Which of them get an entry is Professions.Pick's call, as it is the tabs'.
function API.RawProfessions()
    if not (GetProfessions and GetProfessionInfo and C_SpellBook and C_SpellBook.GetSpellBookItemInfo) then
        return {}
    end
    local raws = {}
    for _, index in ipairs(ns.Professions.Indices(attempt("GetProfessions", GetProfessions))) do
        local raw = rawProfession(index)
        if raw then
            raws[#raws + 1] = raw
        end
    end
    return raws
end

-- ---- action slots ----

-- Blizzard's own list (Blizzard_ActionBar\Shared\ActionButtonUtil.lua), copied
-- in case the table is missing.
local BAR_BUTTON_NAMES = {
    "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarLeftButton",
    "MultiBarRightButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button",
}
local BUTTONS_PER_BAR = 12

-- Every visible stock action button whose slot holds the macro at macroIndex.
function API.MacroButtons(macroIndex)
    local found = {}
    if type(macroIndex) ~= "number" or not GetActionInfo then
        return found
    end
    local names = BAR_BUTTON_NAMES
    if ActionButtonUtil and type(ActionButtonUtil.ActionBarButtonNames) == "table" then
        names = ActionButtonUtil.ActionBarButtonNames
    end
    for _, prefix in ipairs(names) do
        for i = 1, BUTTONS_PER_BAR do
            local button = _G[prefix .. i]
            if button and type(button.action) == "number" and button:IsVisible() then
                local kind, id = attempt("GetActionInfo", GetActionInfo, button.action)
                if kind == "macro" and id == macroIndex then
                    found[#found + 1] = button
                end
            end
        end
    end
    return found
end

-- ---- macros ----

-- The first account macro whose body passes test(body), or nil.
function API.FindMacro(test)
    if not (GetNumMacros and GetMacroInfo) then
        return nil
    end
    local numAccount = attempt("GetNumMacros", GetNumMacros)
    if type(numAccount) ~= "number" then
        return nil
    end
    for i = 1, numAccount do
        local _, _, body = attempt("GetMacroInfo", GetMacroInfo, i)
        if test(body) then
            return i
        end
    end
    return nil
end

local ACCOUNT_MACRO_LIMIT = 120  -- MacroConstantsDocumentation's value, if the table is missing

-- The account macro cap: Constants.MacroConsts, as Blizzard's macro UI reads it.
local function accountMacroLimit()
    local consts = Constants and Constants.MacroConsts
    local limit = consts and consts.MAX_ACCOUNT_MACROS
    return type(limit) == "number" and limit or ACCOUNT_MACRO_LIMIT
end

function API.AccountMacrosFull()
    local numAccount = GetNumMacros and attempt("GetNumMacros", GetNumMacros)
    if type(numAccount) ~= "number" then
        return false
    end
    return numAccount >= accountMacroLimit()
end

-- Makes an account-wide macro; its index, or nil.
function API.CreateMacro(name, icon, body)
    if not CreateMacro then
        return nil
    end
    local index = attempt("CreateMacro", CreateMacro, name, icon, body, false)
    return type(index) == "number" and index or nil
end

function API.PickupMacro(index)
    if PickupMacro then
        attempt("PickupMacro", PickupMacro, index)
    end
end

-- The name of the account macro at index, or nil.
function API.MacroName(index)
    if not GetMacroInfo then
        return nil
    end
    local name = attempt("GetMacroInfo", GetMacroInfo, index)
    return type(name) == "string" and name or nil
end

-- The icon (a file ID or a path) of the account macro at index, or nil.
function API.MacroIcon(index)
    if not GetMacroInfo then
        return nil
    end
    local _, icon = attempt("GetMacroInfo", GetMacroInfo, index)
    if type(icon) == "number" or type(icon) == "string" then
        return icon
    end
    return nil
end

-- Opens Blizzard's macro window (Esc > Macros) on the account macro at index,
-- with its "Change Name/Icon" picker open, as if the player had clicked it:
-- the General tab (macroBase 0, so the index is the macro's own), the macro
-- selected, then the Edit button (Blizzard_MacroUI.lua). Not protected.
function API.OpenMacroEditor(index)
    if not ShowMacroFrame then
        return
    end
    attempt("ShowMacroFrame", ShowMacroFrame)
    if not (MacroFrame and MacroFrame.ChangeTab and MacroFrame.SelectMacro) then
        return
    end
    attempt("MacroFrame:ChangeTab", MacroFrame.ChangeTab, MacroFrame, 1)
    attempt("MacroFrame:SelectMacro", MacroFrame.SelectMacro, MacroFrame, index, true)
    if MacroEditButton_OnClick and MacroEditButton then
        attempt("MacroEditButton_OnClick", MacroEditButton_OnClick, MacroEditButton)
    end
end

-- Renames a macro. A nil icon and body keep theirs, as Blizzard's macro UI
-- relies on (Blizzard_MacroUI.lua EditMacro(actualIndex, nil, nil, body)).
function API.RenameMacro(index, name)
    if EditMacro then
        attempt("EditMacro", EditMacro, index, name, nil, nil)
    end
end

-- ---- bags and items ----

-- The backpack and the four bags: Enum.BagIndex.Backpack (0) to Bag_4 (4).
local BAGS = { 0, 1, 2, 3, 4 }

-- One raw item per occupied bag slot, as Kinds.lua and Items.lua take them:
-- { itemID, name, icon, count, classID, subclassID, itemLevel, minLevel, spellName }.
-- An item the client hasn't cached yet comes back without a name.
function API.BagItems()
    local items = {}
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo
        and C_Item and C_Item.GetItemInfo) then
        return items
    end
    for _, bag in ipairs(BAGS) do
        local slots = attempt("GetContainerNumSlots", C_Container.GetContainerNumSlots, bag)
        for slot = 1, type(slots) == "number" and slots or 0 do
            local info = attempt("GetContainerItemInfo", C_Container.GetContainerItemInfo, bag, slot)
            if type(info) == "table" and type(info.itemID) == "number" then
                local name, _, _, itemLevel, minLevel, _, _, _, _, icon, _, classID, subclassID =
                    attempt("GetItemInfo", C_Item.GetItemInfo, info.itemID)
                local spellName
                if C_Item.GetItemSpell then
                    spellName = attempt("GetItemSpell", C_Item.GetItemSpell, info.itemID)
                end
                items[#items + 1] = {
                    itemID = info.itemID, name = name, icon = icon or info.iconFileID, count = info.stackCount,
                    classID = classID, subclassID = subclassID, itemLevel = itemLevel, minLevel = minLevel,
                    spellName = spellName,
                }
            end
        end
    end
    return items
end

-- ---- stock (spec 2026-11-23-stock-design.md) ----

-- Enum.BagIndex Backpack (0), Bag_1..Bag_4 (1..4) and ReagentBag (5); the keyring (-1) is not read.
local STOCK_BAGS = { 0, 1, 2, 3, 4, 5 }

-- One { itemID, count, name, icon, quality, classID } per filled slot of the given bags, read
-- straight from the slot (no item cache needed); nil when the calls are missing.
local function stockSlots(bagIDs)
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo
        and C_Item and C_Item.GetItemInfoInstant) then
        return nil
    end
    local out, any = {}, false
    for _, bag in ipairs(bagIDs) do
        local slots = attempt("GetContainerNumSlots", C_Container.GetContainerNumSlots, bag)
        slots = type(slots) == "number" and slots or 0
        any = any or slots > 0
        for slot = 1, slots do
            local info = attempt("GetContainerItemInfo", C_Container.GetContainerItemInfo, bag, slot)
            if type(info) == "table" and type(info.itemID) == "number" then
                local classID = select(6, attempt("GetItemInfoInstant", C_Item.GetItemInfoInstant, info.itemID))
                out[#out + 1] = { itemID = info.itemID, count = info.stackCount, name = info.itemName,
                    icon = info.iconFileID, quality = info.quality, classID = classID }
            end
        end
    end
    -- Bags that all answer no slots were not readable (a bank away from its banker): no answer,
    -- so the saved record stays rather than being wiped to empty.
    return any and out or nil
end

function API.StockBags()
    return stockSlots(STOCK_BAGS)
end

-- An item's subtype as the game names it (Herb, Leather, Junk), else its type; nil for neither.
function API.ItemType(itemID)
    if not (C_Item and C_Item.GetItemInfoInstant) then
        return nil
    end
    local _, itemType, subType = attempt("GetItemInfoInstant", C_Item.GetItemInfoInstant, itemID)
    if type(subType) == "string" and subType ~= "" then
        return subType
    end
    if type(itemType) == "string" and itemType ~= "" then
        return itemType
    end
    return nil
end

-- kind "character" or "account": every bought tab of that bank (the first is the bank itself,
-- Camelot/BankFrame.lua). Readable only while the bank is open; nil when the game says nothing,
-- and for the account bank unless the game says it can be viewed.
function API.StockBank(kind)
    local types = Enum and Enum.BankType
    local bankType = types and (kind == "account" and types.Account or types.Character)
    if bankType == nil or not (C_Bank and C_Bank.FetchPurchasedBankTabData) then
        return nil
    end
    if kind == "account" and call("CanViewBank", C_Bank.CanViewBank, bankType) ~= true then
        return nil
    end
    local tabs = attempt("FetchPurchasedBankTabData", C_Bank.FetchPurchasedBankTabData, bankType)
    local ids = {}
    for _, tab in ipairs(type(tabs) == "table" and tabs or {}) do
        if type(tab) == "table" and type(tab.ID) == "number" then
            ids[#ids + 1] = tab.ID
        end
    end
    if #ids == 0 then
        return nil
    end
    return stockSlots(ids)
end

-- The character playing as "First Last", or nil. Forever has one realm (GetRealmName answers
-- blank, seen 2026-11-23) and names a first name and a surname, unique across the region:
-- UnitName's second return is the surname (Camelot/NameUtil.lua). The first may carry it already.
function API.Me()
    local name, surname = call("UnitName", UnitName, "player")
    if type(name) ~= "string" or name == "" then
        return nil
    end
    if type(surname) == "string" and surname ~= "" and name:sub(-#surname - 1) ~= " " .. surname then
        return name .. " " .. surname
    end
    return name
end

local function plainNumber(v)
    return type(v) == "number" and not (issecretvalue and issecretvalue(v))
end

local tooltipHooked = false

-- fn(tooltip, itemID) after the game fills GameTooltip or ItemRefTooltip with an item;
-- added once. False when this client has no tooltip processor.
function API.HookItemTooltip(fn)
    if tooltipHooked then
        return true
    end
    local kinds = Enum and Enum.TooltipDataType
    if not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and kinds and kinds.Item) then
        return false
    end
    attempt("AddTooltipPostCall", TooltipDataProcessor.AddTooltipPostCall, kinds.Item, function(tooltip, data)
        if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then
            return
        end
        local id = type(data) == "table" and data.id or nil
        if not plainNumber(id) and type(tooltip) == "table" and tooltip.GetItem then
            local _, link = tooltip:GetItem()
            local readable = type(link) == "string" and not (issecretvalue and issecretvalue(link))
            id = readable and tonumber(string.match(link, "item:(%d+)")) or nil
        end
        if plainNumber(id) then
            fn(tooltip, id)
        end
    end)
    tooltipHooked = true
    return true
end

-- lines { { left, right } ... }, left and right as { r, g, b }.
function API.AddTooltipLines(tooltip, lines, left, right)
    if #lines == 0 then
        return
    end
    for _, line in ipairs(lines) do
        tooltip:AddDoubleLine(line.left, line.right, left[1], left[2], left[3], right[1], right[2], right[3])
    end
    tooltip:Show()
end

local FOOD_SPELL, DRINK_SPELL = 433, 430  -- the spells food and drink cast (seen in game 2026-10-12)

-- The client's own names for the Food and Drink spells, so food and drink are
-- told apart in any locale. {} when the client can't say.
function API.FoodDrinkNames()
    if not (C_Spell and C_Spell.GetSpellName) then
        return {}
    end
    return {
        food = attempt("GetSpellName", C_Spell.GetSpellName, FOOD_SPELL),
        drink = attempt("GetSpellName", C_Spell.GetSpellName, DRINK_SPELL),
    }
end

-- How many of the item are in the bags; 0 when unknown.
function API.ItemCount(itemID)
    if not (C_Item and C_Item.GetItemCount) then
        return 0
    end
    local n = attempt("GetItemCount", C_Item.GetItemCount, itemID)
    return type(n) == "number" and n or 0
end

-- start, duration, enable for the item's cooldown, or nil.
function API.ItemCooldown(itemID)
    if not (C_Container and C_Container.GetItemCooldown) then
        return nil
    end
    return attempt("GetItemCooldown", C_Container.GetItemCooldown, itemID)
end

-- start, duration, enable for a spell's cooldown (C_Spell.GetSpellCooldown's
-- SpellCooldownInfo), or nil.
function API.SpellCooldown(spellID)
    if not (C_Spell and C_Spell.GetSpellCooldown) then
        return nil
    end
    local info = attempt("GetSpellCooldown", C_Spell.GetSpellCooldown, spellID)
    if type(info) ~= "table" then
        return nil
    end
    return info.startTime, info.duration, info.isEnabled
end

-- { [spellID] = { name, icon } } for the spells in ids the player knows.
function API.KnownSpells(ids)
    local known = {}
    if not (C_SpellBook and C_SpellBook.IsSpellKnown and C_Spell and C_Spell.GetSpellName) then
        return known
    end
    for _, id in ipairs(ids) do
        if attempt("IsSpellKnown", C_SpellBook.IsSpellKnown, id) then
            local icon = C_Spell.GetSpellTexture and attempt("GetSpellTexture", C_Spell.GetSpellTexture, id)
            known[id] = { name = attempt("GetSpellName", C_Spell.GetSpellName, id), icon = icon }
        end
    end
    return known
end

-- { [itemID] = { name, icon, count } } for the items in ids in the bags. An
-- item the client hasn't cached yet comes back without a name.
function API.Carried(ids)
    local carried = {}
    if not (C_Item and C_Item.GetItemInfo) then
        return carried
    end
    for _, id in ipairs(ids) do
        local n = API.ItemCount(id)
        if n > 0 then
            local name, _, _, _, _, _, _, _, _, icon = attempt("GetItemInfo", C_Item.GetItemInfo, id)
            carried[id] = { name = name, icon = icon, count = n }
        end
    end
    return carried
end

-- Whether secure snippets run on this build (the 69913 bug left
-- loadstring_untainted nil and broke them all). Out of combat only; called
-- once, at setup.
function API.SnippetsWork()
    if not (CreateFrame and SecureHandlerExecute) then
        return false
    end
    local frame = attempt("CreateFrame", CreateFrame, "Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    if not frame then
        return false
    end
    attempt("SecureHandlerExecute", SecureHandlerExecute, frame, "self:SetAttribute('goblinflyout', 1)")
    return frame:GetAttribute("goblinflyout") == 1
end

-- ---- screen (from Goblin Flyout's API.lua) ----

-- Physical pixels per UI unit at scale 1 (the UI is 768 units tall), so a
-- glyph picks a copy that is sharp from 1080p to 4K; nil when unknown.
function API.ScreenPixelsPerUnit()
    local _, height = call("GetPhysicalScreenSize", GetPhysicalScreenSize)
    if type(height) ~= "number" or height <= 0 then
        return nil
    end
    return height / 768
end

-- The cursor's x, y in screen units at scale 1, or nil.
function API.CursorPosition()
    return call("GetCursorPosition", GetCursorPosition)
end

-- ---- nameplates (spec 2026-11-21-quest-marks-on-nameplates-design.md) ----

-- The plate frame the game shows for a nameplate unit, or nil (a forbidden
-- plate, or no C_NamePlate).
function API.NamePlate(unit)
    local plate = call("GetNamePlateForUnit", C_NamePlate and C_NamePlate.GetNamePlateForUnit, unit)
    return type(plate) == "table" and plate or nil
end

-- The plate's name text (Blizzard_NamePlates.xml: UnitFrame's "name"), or nil.
-- The game pools unit frames, so a plate's next tenant may bring another:
-- asked at every mark, never kept.
function API.NamePlateName(plate)
    local unitFrame = type(plate) == "table" and plate.UnitFrame
    local name = type(unitFrame) == "table" and unitFrame.name
    return type(name) == "table" and name or nil
end

-- A tooltip line's kind by the game's own enum, asked at call time; every
-- line is "other" without it.
local function lineKind(lineType)
    local types = Enum and Enum.TooltipDataLineType
    if type(types) ~= "table" or secret(lineType) then
        return "other"
    end
    if lineType == types.QuestObjective then
        return "objective"
    elseif lineType == types.QuestTitle then
        return "title"
    end
    return "other"
end

-- The unit's tooltip lines as QuestPlates.Remaining reads them:
-- { kind, text, completed }, text and completed nil when secret (the game
-- hands a secret finished flag in some places: seen 2026-12-04, the owner's
-- screenshot of the error a compare raised), the kind "other" for a secret
-- type. nil when the game says the
-- unit is no active quest's (C_QuestLog.UnitIsRelatedToActiveQuest), or gives
-- no tooltip data (C_TooltipInfo.GetUnit); an unknown answer to the first
-- still asks the second.
function API.UnitQuestLines(unit)
    if call("UnitIsRelatedToActiveQuest", C_QuestLog and C_QuestLog.UnitIsRelatedToActiveQuest, unit) == false then
        return nil
    end
    local data = call("C_TooltipInfo.GetUnit", C_TooltipInfo and C_TooltipInfo.GetUnit, unit)
    if type(data) ~= "table" or type(data.lines) ~= "table" then
        return nil
    end
    local out = {}
    for _, line in ipairs(data.lines) do
        if type(line) == "table" then
            local completed
            if not secret(line.completed) then
                completed = line.completed == true
            end
            out[#out + 1] = { kind = lineKind(line.type), text = API.Readable(line.leftText),
                completed = completed }
        end
    end
    return out
end

-- ---- events (from Goblin Flyout's API.lua) ----

local eventFrame
local handlers = {}

-- fn(event, ...) for each name. An unknown name is a hard error in the
-- client, so each registration is pcalled and a failure is kept for the probe.
function API.OnEvents(names, fn)
    if not eventFrame then
        eventFrame = CreateFrame("Frame")
        eventFrame:SetScript("OnEvent", function(_, event, ...)
            for _, handler in ipairs(handlers[event] or {}) do
                handler(event, ...)
            end
        end)
    end
    for _, name in ipairs(names) do
        local ok, err = pcall(eventFrame.RegisterEvent, eventFrame, name)
        if ok then
            handlers[name] = handlers[name] or {}
            table.insert(handlers[name], fn)
        else
            errors["RegisterEvent " .. name] = tostring(err)
        end
    end
end

return API
