-- =============================================================================
-- Wayfinder // Router (Dynamic In-Site Zone Planner)
-- Builds an optimal, zero-cross-zone route for the active map in real time:
--   1. Ready turn-ins & nearby "While you're here" opportunities
--   2. Hub quest pickups (grouped by nearest town/camp)
--   3. Field objectives ordered by nearest-neighbor proximity (safe-level mobs)
--   4. Live WoW API fallback for any brand-new quest not yet in DB
-- =============================================================================

local _, WF = ...

local Router = {}
WF.Router = Router

Router.activeMapID = nil
Router.steps       = {}  -- ordered list of live step objects
Router.nearby      = {}  -- "While you're here" steps within hereRadius
Router.zoneEval    = nil -- latest Engine.EvaluateZone result for activeMapID
Router.rankedZones = {}  -- cached ranked list for Map Radar

-- Approximate yards per 1% map coordinate (Classic zones average ~35-45 yd per 1%)
local YARDS_PER_PCT = 40

local function DistSq(x1, y1, x2, y2)
    if not (x1 and y1 and x2 and y2) then return 1e9 end
    local dx, dy = x1 - x2, y1 - y2
    return dx * dx + dy * dy
end

local function DistYards(x1, y1, x2, y2)
    if not (x1 and y1 and x2 and y2) then return 99999 end
    local dx, dy = (x1 - x2) * YARDS_PER_PCT, (y1 - y2) * YARDS_PER_PCT
    return math.sqrt(dx * dx + dy * dy)
end

-- Nearest-neighbor ordering of steps starting from (startX, startY)
local function OrderNearest(list, startX, startY)
    if #list <= 1 then return list end
    local ordered = {}
    local used = {}
    local cx, cy = startX or 50, startY or 50

    for _ = 1, #list do
        local bestIdx, bestD = nil, 1e12
        for i = 1, #list do
            if not used[i] then
                local s = list[i]
                local d = DistSq(cx, cy, s.x, s.y)
                if d < bestD then
                    bestD = d
                    bestIdx = i
                end
            end
        end
        if not bestIdx then break end
        used[bestIdx] = true
        local chosen = list[bestIdx]
        ordered[#ordered + 1] = chosen
        if chosen.x and chosen.y then
            cx, cy = chosen.x, chosen.y
        end
    end
    return ordered
end

-- Build a clean step object
local function MakeStep(kind, questID, level, mapID, pt, extra)
    local title = WF.Data.GetQuestTitle(questID)
    local s = {
        kind     = kind, -- "turnin" | "accept" | "objective" | "done"
        questID  = questID,
        title    = title,
        level    = level,
        mapID    = (pt and pt.mapID) or mapID,
        x        = pt and pt.x or nil,
        y        = pt and pt.y or nil,
        npcName  = pt and pt.name or nil,
        npcId    = pt and pt.id or nil,
        mobMax   = pt and pt.maxLvl or nil,
        isLive   = pt and pt.live or false,
        isGroup  = extra and extra.isGroup or false,
        objs     = extra and extra.objs or nil,
        inZone   = (not pt or not pt.mapID or pt.mapID == mapID),
    }
    return s
end

-- Select active zone
function Router.SetActiveMap(mapID, silent)
    if not mapID then return end
    Router.activeMapID = mapID
    if WF.char then
        WF.char.activeMapID = mapID
    end
    -- Clear any previous manual target so navigation immediately locks onto the new zone's 1st step
    if WF.Nav then
        WF.Nav.manualTarget = nil
    end
    Router.Rebuild()
    if WF.Nav then
        WF.Nav.ResolveTarget()
    end
    if WF.Waypoint3D then
        WF.Waypoint3D.Sync(true)
    end
    if WF.Arrow then
        WF.Arrow.RefreshVisibility()
    end
    if not silent then
        WF.Print(string.format(
            WF.L("Active In-Site guide: |cFFFFFFFF%s|r", "Guía In-Site activa: |cFFFFFFFF%s|r"),
            WF.Data.GetMapName(mapID)
        ))
    end
end

function Router.SkipQuest(questID)
    if not questID or not WF.char then return end
    WF.char.skippedQuests[questID] = true
    Router.Rebuild()
end

function Router.ClearSkipped()
    if WF.char then
        wipe(WF.char.skippedQuests)
    end
    Router.Rebuild()
end

function Router.CountSkippedInMap(mapID)
    if not (mapID and WF.char and WF.char.skippedQuests) then return 0 end
    local z = WF.ZoneIndex and WF.ZoneIndex.zones and WF.ZoneIndex.zones[mapID]
    if not (z and z.questById) then return 0 end
    local n = 0
    for qId in pairs(WF.char.skippedQuests) do
        if z.questById[qId] then n = n + 1 end
    end
    return n
end

function Router.ClearSkippedInMap(mapID)
    if not (mapID and WF.char and WF.char.skippedQuests) then return end
    local z = WF.ZoneIndex and WF.ZoneIndex.zones and WF.ZoneIndex.zones[mapID]
    if z and z.questById then
        for qId in pairs(z.questById) do
            WF.char.skippedQuests[qId] = nil
        end
    end
    Router.Rebuild()
    if WF.Nav then WF.Nav.ResolveTarget() end
end

-- Recompute dynamic In-Site route for Router.activeMapID
function Router.Rebuild()
    wipe(Router.steps)
    wipe(Router.nearby)

    local pMap, px, py = WF.Engine.GetPlayerPosition()
    local mapID = Router.activeMapID or (WF.char and WF.char.activeMapID) or pMap

    -- If current map isn't a leveling zone (e.g. inside a capital city), pick best ranked zone if none selected
    if mapID and not WF.ZoneIndex.zones[mapID] and WF.ZoneIndex.ready then
        if WF.char and WF.char.activeMapID and WF.ZoneIndex.zones[WF.char.activeMapID] then
            mapID = WF.char.activeMapID
        end
    end

    Router.activeMapID = mapID
    if not mapID then
        WF.Emit("ROUTE_UPDATED")
        return
    end

    local cfg       = WF.db or {}
    local playerLvl = UnitLevel("player") or 1
    local mode      = cfg.mode or "normal"
    local elites    = cfg.elites == true
    local safeMobs  = cfg.safeMobs ~= false
    local radius    = tonumber(cfg.hereRadius) or 260

    local zone = WF.ZoneIndex.zones[mapID]
    local eval = zone and WF.Engine.EvaluateZone(zone, playerLvl, mode, elites) or nil
    Router.zoneEval = eval

    local startX = (pMap == mapID and px) or 50
    local startY = (pMap == mapID and py) or 50

    local turnIns   = {}
    local accepts   = {}
    local fieldWork = {}

    -- 1. Active quests on this map (DB + Live WoW API fallback)
    local activeList = WF.Engine.GetActiveQuestsForMap(mapID)
    for _, aq in ipairs(activeList) do
        local qId = aq.id
        if aq.ready then
            local finPt = aq.entry and aq.entry.finishPt or nil
            if (not finPt) or (finPt.mapID ~= mapID) then
                local live = WF.Data.GetLiveWaypoint(qId)
                if live and live.mapID == mapID then finPt = live end
            end
            -- Only include turn-in if it is on this map (strict In-Site!)
            if finPt and finPt.mapID == mapID then
                turnIns[#turnIns + 1] = MakeStep("turnin", qId, aq.level, mapID, finPt, {
                    isGroup = aq.entry and aq.entry.isGroup,
                })
            end
        else
            local objPt = WF.Engine.ResolveObjectivePoint(qId, mapID, playerLvl, mode, safeMobs)
            if not objPt and aq.liveWp then objPt = aq.liveWp end
            local liveObjs = WF.Data.GetLiveObjectives(qId)
            fieldWork[#fieldWork + 1] = MakeStep("objective", qId, aq.level, mapID, objPt, {
                isGroup = aq.entry and aq.entry.isGroup,
                objs    = liveObjs,
            })
        end
    end

    -- 2. Immediately acceptable quests in this zone (prereqs already met right now)
    if eval and eval.reachable then
        for _, entry in pairs(eval.reachable) do
            if WF.Engine.ArePrereqsMet(entry.prereqs, nil) then
                local pt = entry.startPt
                if pt and pt.mapID == mapID then
                    accepts[#accepts + 1] = MakeStep("accept", entry.id, entry.level, mapID, pt, {
                        isGroup = entry.isGroup,
                    })
                end
            end
        end
    end

    -- Order each bucket by nearest-neighbor proximity
    turnIns   = OrderNearest(turnIns, startX, startY)
    accepts   = OrderNearest(accepts, startX, startY)
    fieldWork = OrderNearest(fieldWork, startX, startY)

    -- 3. Populate "While you're here" (nearby turn-ins & accepts within hereRadius)
    local usedNearby = {}
    if pMap == mapID and px and py then
        for _, s in ipairs(turnIns) do
            local d = DistYards(px, py, s.x, s.y)
            if d <= radius then
                s.distYards = math.floor(d + 0.5)
                Router.nearby[#Router.nearby + 1] = s
                usedNearby[s] = true
            end
        end
        for _, s in ipairs(accepts) do
            local d = DistYards(px, py, s.x, s.y)
            if d <= radius then
                s.distYards = math.floor(d + 0.5)
                Router.nearby[#Router.nearby + 1] = s
                usedNearby[s] = true
            end
        end
        table.sort(Router.nearby, function(a, b)
            if a.kind ~= b.kind then return a.kind == "turnin" end
            return (a.distYards or 9999) < (b.distYards or 9999)
        end)
    end

    -- 4. Assemble final In-Site route:
    --    * True geographic nearest-neighbor across turn-ins, accepts, and field objectives
    --      (if you are standing right on top of your field mobs, finish them before walking 200yd away
    --      to an NPC; if you are standing right in a town hub next to NPCs, hub actions win naturally!).
    local closestFieldDist = (#fieldWork > 0 and fieldWork[1].x and fieldWork[1].y)
        and DistYards(startX, startY, fieldWork[1].x, fieldWork[1].y) or math.huge
    local closestNearbyDist = (#Router.nearby > 0 and Router.nearby[1].distYards) or math.huge
    local nearHub = (#fieldWork == 0) or (closestNearbyDist <= 90 and closestNearbyDist <= closestFieldDist)

    local function AppendList(src)
        for _, s in ipairs(src) do
            Router.steps[#Router.steps + 1] = s
        end
    end

    if nearHub then
        AppendList(turnIns)
        AppendList(accepts)
        AppendList(fieldWork)
    else
        local pool = {}
        for _, s in ipairs(turnIns)   do pool[#pool + 1] = s end
        for _, s in ipairs(accepts)   do pool[#pool + 1] = s end
        for _, s in ipairs(fieldWork) do pool[#pool + 1] = s end

        local cx, cy = startX, startY
        while #pool > 0 do
            local bestIdx, bestScore = 1, math.huge
            for i, s in ipairs(pool) do
                local d = DistYards(cx, cy, s.x, s.y)
                local mult = (s.kind == "turnin") and 0.78 or ((s.kind == "accept") and 0.88 or 1.0)
                local score = d * mult
                if score < bestScore then
                    bestScore = score
                    bestIdx = i
                end
            end
            local pick = table.remove(pool, bestIdx)
            Router.steps[#Router.steps + 1] = pick
            if pick.x and pick.y then
                cx, cy = pick.x, pick.y
            end
        end
    end

    -- 5. Clean end-of-zone summary step if nothing left
    if #Router.steps == 0 then
        local skippedHere = Router.CountSkippedInMap(mapID)
        Router.steps[1] = {
            kind  = "done",
            title = (skippedHere > 0)
                and WF.L("All Steps Skipped", "Pasos omitidos")
                or  WF.L("Zone Completed", "Mapa completado"),
            note  = (skippedHere > 0)
                and WF.L("Click below to restore skipped quests.", "Haz clic abajo para restaurar las omitidas.")
                or  WF.L("Open Radar (/wf) to pick your next zone.", "Abre el Radar (/wf) para elegir otra zona."),
            mapID = mapID,
        }
    end

    WF.Emit("ROUTE_UPDATED")
end

-- Build ranked list of all zones for Map Radar
function Router.BuildRankedZones()
    local list = {}
    if not WF.ZoneIndex.ready then return list end

    local cfg       = WF.db or {}
    local playerLvl = UnitLevel("player") or 1
    local mode      = cfg.mode or "normal"
    local elites    = cfg.elites == true
    local sameCont  = cfg.sameContFirst ~= false

    local curMap = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local curCont = WF.Data.GetContinentKey(curMap)

    for _, z in ipairs(WF.ZoneIndex.zoneList) do
        local ev = WF.Engine.EvaluateZone(z, playerLvl, mode, elites)
        if ev.avail > 0 or ev.active > 0 or z.mapID == curMap or z.mapID == Router.activeMapID then
            ev.isCurrentMap  = (z.mapID == curMap)
            ev.isSelected    = (z.mapID == Router.activeMapID)
            ev.sameContinent = (curCont ~= nil and z.continent == curCont)
            list[#list + 1] = ev
        end
    end

    table.sort(list, function(a, b)
        if sameCont and (a.sameContinent ~= b.sameContinent) then return a.sameContinent end
        if a.avail ~= b.avail then return a.avail > b.avail end
        if a.active ~= b.active then return a.active > b.active end
        return a.zone.name < b.zone.name
    end)

    Router.rankedZones = list
    return list
end

function Router.GetCurrentStep()
    return Router.steps[1]
end

-- Auto-update hooks
WF.On("INDEX_READY", function()
    Router.Rebuild()
end)

WF.On("STATE_CHANGED", function()
    if WF.ZoneIndex.ready then
        Router.Rebuild()
    end
end)

WF.On("ZONE_CHANGED", function()
    if not WF.ZoneIndex.ready then return end
    local curMap = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if WF.db and WF.db.autoOpenZone and curMap and WF.ZoneIndex.zones[curMap] and curMap ~= Router.activeMapID then
        Router.SetActiveMap(curMap, false)
    else
        Router.Rebuild()
    end
end)
