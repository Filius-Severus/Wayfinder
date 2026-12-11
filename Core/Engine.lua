-- =============================================================================
-- Wayfinder // Engine
-- Live player state evaluation: quest status, difficulty colors, reachable
-- prereq chains, safe-level mob spawn filtering, and live unknown-quest scan.
-- =============================================================================

local _, WF = ...

local Engine = {}
WF.Engine = Engine

-- Classic / WoW Forever grey cutoff (matches Blizzard quest difficulty colors)
function Engine.GetGreyMaxLevel(playerLvl)
    if playerLvl <= 5 then return 0
    elseif playerLvl <= 39 then return playerLvl - math.floor(playerLvl / 10) - 5
    elseif playerLvl <= 59 then return playerLvl - math.floor(playerLvl / 5) - 1
    else return 51 end
end

function Engine.GetDifficultyColor(qlvl, playerLvl)
    if not qlvl then return "yellow" end
    local greyMax = Engine.GetGreyMaxLevel(playerLvl)
    if qlvl > (playerLvl + 4) then
        return "red"
    elseif qlvl > (playerLvl + 2) then
        return "orange"
    elseif qlvl >= (playerLvl - 2) then
        return "yellow"
    elseif qlvl > greyMax then
        return "green"
    else
        return "grey"
    end
end

function Engine.IsQuestInMode(qlvl, playerLvl, mode)
    if not qlvl then return true end
    local greyMax = Engine.GetGreyMaxLevel(playerLvl)
    if mode == "all" then
        return qlvl <= (playerLvl + 4)
    elseif mode == "orange" then
        return (qlvl > greyMax) and (qlvl <= (playerLvl + 4))
    else
        -- "normal": strictly Green + Yellow
        return (qlvl > greyMax) and (qlvl <= (playerLvl + 2))
    end
end

function Engine.IsCompleted(questID)
    if not questID then return false end
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local ok, res = pcall(C_QuestLog.IsQuestFlaggedCompleted, questID)
        if ok then return res == true end
    end
    return false
end

function Engine.IsOnQuest(questID)
    if not questID then return false end
    if C_QuestLog and C_QuestLog.IsOnQuest then
        local ok, res = pcall(C_QuestLog.IsOnQuest, questID)
        if ok then return res == true end
    end
    return false
end

function Engine.IsQuestReadyToTurnIn(questID)
    if not Engine.IsOnQuest(questID) then return false end

    local apiReady = false
    if C_QuestLog then
        if C_QuestLog.ReadyForTurnIn then
            local ok, r = pcall(C_QuestLog.ReadyForTurnIn, questID)
            if ok and r == true then apiReady = true end
        end
        if not apiReady and C_QuestLog.IsComplete then
            local ok, c = pcall(C_QuestLog.IsComplete, questID)
            if ok and c == true then apiReady = true end
        end
    end
    if not apiReady then return false end

    -- Classic/Forever quirk: material turn-in quests (e.g. "20x Mageweave Cloth") often report
    -- ReadyForTurnIn/IsComplete == true even when the player does not have the required items in bags!
    local q = WF.Data and WF.Data.GetQuest and WF.Data.GetQuest(questID)
    if q and type(q.objectives) == "table" then
        for _, obj in ipairs(q.objectives) do
            if obj.kind == "item" and obj.target and obj.target > 0 then
                local need = tonumber(obj.count) or 1
                -- Must be in bags (includeBank = false) to actually hand in to the NPC
                local have = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(obj.target, false))
                    or (GetItemCount and GetItemCount(obj.target, false)) or 0
                if have < need then
                    return false
                end
            end
        end
    end

    -- Also double-check live WoW objectives (if any objective is explicitly not finished, not ready!)
    local live = WF.Data and WF.Data.GetLiveObjectives and WF.Data.GetLiveObjectives(questID)
    if type(live) == "table" and #live > 0 then
        for _, lo in ipairs(live) do
            if lo.finished == false then
                return false
            end
        end
    end

    return true
end

function Engine.GetPlayerPosition()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then
        return nil, nil, nil
    end
    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID or WF.IsSecret(mapID) then return nil, nil, nil end
    local pos = C_Map.GetPlayerMapPosition(mapID, "player")
    if not pos then return mapID, nil, nil end
    local x, y = pos:GetXY()
    if not x or not y or WF.IsSecret(x) or WF.IsSecret(y) then return mapID, nil, nil end
    return mapID, x * 100, y * 100
end

-- Check whether a quest's prerequisites are satisfied (supports "all" and "any" modes)
function Engine.ArePrereqsMet(prereqs, extraReachable)
    if type(prereqs) ~= "table" or #prereqs == 0 then return true end
    local hasAnyGroup = false
    local anySatisfied = false

    for _, p in ipairs(prereqs) do
        local pid = p.quest
        if pid then
            -- For immediate acceptance (extraReachable == nil), prerequisite MUST be COMPLETED, not merely active!
            local met = Engine.IsCompleted(pid) or (extraReachable and (Engine.IsOnQuest(pid) or extraReachable[pid]))
            if p.mode == "any" then
                hasAnyGroup = true
                if met then anySatisfied = true end
            else
                -- "all" mode (ignore optional breadcrumbs if another prereq isn't needed)
                if not met and not p.breadcrumb then
                    return false
                end
            end
        end
    end
    if hasAnyGroup and not anySatisfied then
        return false
    end
    return true
end

-- Evaluate a zone's live quest counts (for Map Radar)
function Engine.EvaluateZone(zone, playerLvl, mode, includeElites)
    local candidates = {}
    local activeCount = 0
    local readyCount  = 0
    local doneCount   = 0
    local hiddenOpt, hiddenHigh, hiddenGrey, hiddenPre = 0, 0, 0, 0

    local greyMax = Engine.GetGreyMaxLevel(playerLvl)

    for _, entry in ipairs(zone.quests) do
        local qId = entry.id
        if Engine.IsCompleted(qId) then
            doneCount = doneCount + 1
        elseif Engine.IsOnQuest(qId) then
            activeCount = activeCount + 1
            if Engine.IsQuestReadyToTurnIn(qId) then
                readyCount = readyCount + 1
            end
        else
            local skipped = WF.char and WF.char.skippedQuests and WF.char.skippedQuests[qId]
            if not skipped and entry.startPt then
                local ql = entry.level
                if entry.isGroup and not includeElites then
                    hiddenOpt = hiddenOpt + 1
                elseif entry.minLevel and entry.minLevel > playerLvl then
                    hiddenHigh = hiddenHigh + 1
                elseif not Engine.IsQuestInMode(ql, playerLvl, mode) then
                    if ql <= greyMax then
                        hiddenGrey = hiddenGrey + 1
                    else
                        hiddenHigh = hiddenHigh + 1
                    end
                else
                    candidates[#candidates + 1] = entry
                end
            end
        end
    end

    -- Iterative reachability pass (handles chains inside the same zone)
    local reachable = {}
    local changed = true
    while changed do
        changed = false
        for _, entry in ipairs(candidates) do
            if not reachable[entry.id] and Engine.ArePrereqsMet(entry.prereqs, reachable) then
                reachable[entry.id] = entry
                changed = true
            end
        end
    end

    local orange, yellow, green, grey = 0, 0, 0, 0
    for _, entry in ipairs(candidates) do
        if reachable[entry.id] then
            local col = Engine.GetDifficultyColor(entry.level, playerLvl)
            if col == "orange" then orange = orange + 1
            elseif col == "yellow" then yellow = yellow + 1
            elseif col == "green" then green = green + 1
            else grey = grey + 1 end
        else
            hiddenPre = hiddenPre + 1
        end
    end

    local avail = orange + yellow + green + grey
    return {
        zone        = zone,
        avail       = avail,
        active      = activeCount,
        ready       = readyCount,
        done        = doneCount,
        total       = #zone.quests,
        orange      = orange,
        yellow      = yellow,
        green       = green,
        grey        = grey,
        hiddenOpt   = hiddenOpt,
        hiddenHigh  = hiddenHigh,
        hiddenGrey  = hiddenGrey,
        hiddenPre   = hiddenPre,
        reachable   = reachable,
    }
end

-- Pick the CLOSEST safe spawn point on `targetMapID` for a quest's incomplete objectives
-- Respects "Mobs de mi nivel" (`safeMobs`) and falls back to live WoW API (`GetNextWaypoint`)!
function Engine.ResolveObjectivePoint(questID, targetMapID, playerLvl, mode, safeMobs)
    local DB = WF.Data
    local q = DB.GetQuest(questID)
    local maxMobLvl = (mode == "normal") and (playerLvl + 2) or (playerLvl + 4)
    local pMap, px, py = Engine.GetPlayerPosition()
    local refX = (pMap == targetMapID and px) or 50
    local refY = (pMap == targetMapID and py) or 50

    if q and type(q.objectives) == "table" and #q.objectives > 0 then
        local liveObjs = DB.GetLiveObjectives(questID)
        local bestSafe, bestSafeDist = nil, 1e12
        local bestAny,  bestAnyDist  = nil, 1e12

        for idx, obj in ipairs(q.objectives) do
            local isFinished = liveObjs and liveObjs[idx] and liveObjs[idx].finished
            if not isFinished then
                local candidates = {}
                if obj.kind == "kill" or obj.kind == "talk" then
                    local npc = DB.GetNPC(obj.target)
                    if npc then candidates[#candidates + 1] = { rec = npc, kind = "npc" } end
                elseif obj.kind == "object" then
                    local o = DB.GetObject(obj.target)
                    if o then candidates[#candidates + 1] = { rec = o, kind = "object" } end
                elseif obj.kind == "item" then
                    local it = DB.GetItem(obj.target)
                    if it and type(it.sources) == "table" then
                        for _, src in ipairs(it.sources) do
                            if src.kind == "npc" then
                                local npc = DB.GetNPC(src.id)
                                if npc then candidates[#candidates + 1] = { rec = npc, kind = "npc", chance = src.chance } end
                            elseif src.kind == "object" then
                                local o = DB.GetObject(src.id)
                                if o then candidates[#candidates + 1] = { rec = o, kind = "object", chance = src.chance } end
                            end
                        end
                    end
                end

                for _, c in ipairs(candidates) do
                    local rec = c.rec
                    local sp = rec.spawns and rec.spawns[targetMapID]
                    if type(sp) == "table" and #sp >= 2 then
                        local mobMax = rec.maxLevel or rec.minLevel
                        local isSafe = (not safeMobs) or (not mobMax) or (mobMax <= maxMobLvl)
                        -- Evaluate EVERY spawn pair on this map to pick the genuinely closest one!
                        for k = 1, #sp - 1, 2 do
                            local sx, sy = sp[k], sp[k + 1]
                            if sx and sy then
                                local dSq = (sx - refX) ^ 2 + (sy - refY) ^ 2
                                if dSq < bestAnyDist then
                                    bestAnyDist = dSq
                                    bestAny = {
                                        mapID  = targetMapID,
                                        x      = sx,
                                        y      = sy,
                                        name   = rec.name,
                                        kind   = c.kind,
                                        id     = rec.id,
                                        minLvl = rec.minLevel,
                                        maxLvl = rec.maxLevel,
                                    }
                                end
                                if isSafe and dSq < bestSafeDist then
                                    bestSafeDist = dSq
                                    bestSafe = {
                                        mapID  = targetMapID,
                                        x      = sx,
                                        y      = sy,
                                        name   = rec.name,
                                        kind   = c.kind,
                                        id     = rec.id,
                                        minLvl = rec.minLevel,
                                        maxLvl = rec.maxLevel,
                                    }
                                end
                            end
                        end
                    end
                end
            end
        end

        if bestSafe then return bestSafe end
        if bestAny then return bestAny end
    end

    -- Layer 2 fallback: ask WoW Forever directly! (Works for newly patched quests!)
    local live = DB.GetLiveWaypoint(questID)
    if live then
        return live
    end
    return nil
end

-- Scan player's Quest Log for ANY active quests on `mapID` (including newly patched quests not in DB!)
function Engine.GetActiveQuestsForMap(mapID)
    local result = {}
    local seen = {}
    local zone = WF.ZoneIndex.zones[mapID]

    -- 1. Active quests known to belong to this zone from ZoneIndex
    if zone then
        for _, entry in ipairs(zone.quests) do
            if Engine.IsOnQuest(entry.id) then
                seen[entry.id] = true
                result[#result + 1] = {
                    id      = entry.id,
                    level   = entry.level,
                    entry   = entry,
                    ready   = Engine.IsQuestReadyToTurnIn(entry.id),
                    inDB    = true,
                }
            end
        end
    end

    -- 2. Live Quest Log scan (catches brand-new Blizzard quests not yet in DB!)
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
        local num = C_QuestLog.GetNumQuestLogEntries() or 0
        for i = 1, num do
            local info = C_QuestLog.GetInfo(i)
            if info and not info.isHeader and not info.isHidden and info.questID and not seen[info.questID] then
                local qId = info.questID
                local liveWp = WF.Data.GetLiveWaypoint(qId)
                if liveWp and liveWp.mapID == mapID then
                    seen[qId] = true
                    result[#result + 1] = {
                        id      = qId,
                        level   = info.level or UnitLevel("player") or 1,
                        entry   = nil,
                        ready   = Engine.IsQuestReadyToTurnIn(qId),
                        inDB    = false,
                        liveWp  = liveWp,
                    }
                end
            end
        end
    end

    return result
end

-- Event watcher that notifies UI/Router whenever player state changes
local watcher = CreateFrame("Frame")
watcher:RegisterEvent("QUEST_LOG_UPDATE")
watcher:RegisterEvent("QUEST_ACCEPTED")
watcher:RegisterEvent("QUEST_TURNED_IN")
watcher:RegisterEvent("PLAYER_LEVEL_UP")
watcher:RegisterEvent("ZONE_CHANGED_NEW_AREA")
watcher:RegisterEvent("BAG_UPDATE_DELAYED")

local pendingRefresh = false
watcher:SetScript("OnEvent", function(_, event)
    if event == "ZONE_CHANGED_NEW_AREA" then
        WF.Emit("ZONE_CHANGED")
    end
    if not pendingRefresh then
        pendingRefresh = true
        C_Timer.After(0.35, function()
            pendingRefresh = false
            WF.Emit("STATE_CHANGED")
        end)
    end
end)
