-- =============================================================================
-- Wayfinder // NavCore
-- Pure vector geometry in world yards: computes live bearing, distance, ETA,
-- and active target selection (respects "Auto-aim Here" & manual focus).
-- =============================================================================

local _, WF = ...

local Nav = {}
WF.Nav = Nav

Nav.target       = nil -- { mapID, x, y, title, kind, questID, npcName }
Nav.manualTarget = nil -- user-clicked quest focus override
Nav.distance     = nil -- live route yards to target
Nav.angle        = nil -- relative bearing in radians toward next curve bend
Nav.polyline     = nil -- curved waypoints { { wx, wy }, ... } from Wayfinder Atlas
Nav.arrived      = false
Nav.sameMap      = false

local TWO_PI = math.pi * 2
local sharedVec = CreateVector2D and CreateVector2D(0, 0) or nil

-- Zero-allocation (mapID, x%, y%) -> world yards conversion
function Nav.MapToWorld(mapID, xPct, yPct)
    if not (mapID and xPct and yPct and C_Map and C_Map.GetWorldPosFromMapPos) then
        return nil, nil, nil
    end
    if not sharedVec and CreateVector2D then
        sharedVec = CreateVector2D(0, 0)
    end
    if not sharedVec then return nil, nil, nil end
    sharedVec:SetXY(xPct / 100, yPct / 100)
    local ok, instID, worldPos = pcall(C_Map.GetWorldPosFromMapPos, mapID, sharedVec)
    if ok and instID and not WF.IsSecret(instID) and worldPos then
        local wx, wy = worldPos:GetXY()
        if wx and wy and not WF.IsSecret(wx) and not WF.IsSecret(wy) then
            return instID, wx, wy
        end
    end
    return nil, nil, nil
end

function Nav.GetPlayerWorldPos()
    local mapID, px, py = WF.Engine.GetPlayerPosition()
    if not (mapID and px and py) then return nil, nil, nil, nil end
    local instID, wx, wy = Nav.MapToWorld(mapID, px, py)
    return instID, wx, wy, mapID
end

function Nav.SetManualTarget(step)
    Nav.manualTarget = step
    Nav.ResolveTarget()
end

function Nav.ClearManualTarget()
    Nav.manualTarget = nil
    Nav.ResolveTarget()
end

local cachedTargetInst, cachedTargetWX, cachedTargetWY = nil, nil, nil
local pathComplete = false

function Nav.ResolveTarget()
    local R = WF.Router
    local cfg = WF.db or {}
    local chosen = nil

    -- 0. Corpse Run always takes top priority when dead or ghost!
    if WF.Services and WF.Services.GetCorpseTarget then
        local corpse = WF.Services.GetCorpseTarget()
        if corpse then
            chosen = corpse
        end
    end

    -- 1. If user manually focused a quest/service and it's still active/relevant, keep it
    if not chosen and Nav.manualTarget then
        local qId = Nav.manualTarget.questID
        if qId and (WF.Engine.IsCompleted(qId) or (Nav.manualTarget.kind == "accept" and WF.Engine.IsOnQuest(qId))) then
            Nav.manualTarget = nil
        else
            chosen = Nav.manualTarget
        end
    end

    -- 2. Auto-aim "While you're here" ONLY if the nearby NPC is actually closer than our active field objective
    --    (never pull the player away from mobs they are literally standing right on top of!)
    if not chosen and cfg.autoAimHere ~= false and R and R.nearby and #R.nearby > 0 then
        local nb = R.nearby[1]
        local firstStep = R.steps and R.steps[1]
        local allowNearby = true
        if firstStep and firstStep.kind == "objective" and firstStep.mapID == nb.mapID and firstStep.x and firstStep.y then
            local pMap, px, py = WF.Engine.GetPlayerPosition()
            if pMap == firstStep.mapID and px and py then
                local dx, dy = (firstStep.x - px) * 28, (firstStep.y - py) * 19
                local objDist = math.sqrt(dx * dx + dy * dy)
                if objDist <= 95 or objDist < (nb.distYards or 9999) then
                    allowNearby = false
                end
            end
        end
        if allowNearby then
            chosen = nb
        end
    end

    -- 3. Default to current active step in Router
    if not chosen and R and R.steps and R.steps[1] and R.steps[1].kind ~= "done" then
        chosen = R.steps[1]
    end

    if chosen and chosen.mapID and chosen.x and chosen.y then
        local sameTarget = Nav.target and Nav.target.mapID == chosen.mapID
            and Nav.target.x == chosen.x and Nav.target.y == chosen.y
            and Nav.target.questID == chosen.questID and Nav.target.kind == chosen.kind
        Nav.target = chosen
        if not sameTarget then
            Nav.polyline = nil
            pathComplete = false
            cachedTargetInst, cachedTargetWX, cachedTargetWY = Nav.MapToWorld(chosen.mapID, chosen.x, chosen.y)
            if WF.PathEngine then WF.PathEngine.Invalidate() end
        end
    else
        Nav.target = nil
        Nav.polyline = nil
        cachedTargetInst, cachedTargetWX, cachedTargetWY = nil, nil, nil
    end

    WF.Emit("NAV_TARGET_CHANGED", Nav.target)
end

-- Distance from point (px,py) to segment (ax,ay)-(bx,by) squared (zero allocation)
local function DistToSegmentSq(px, py, ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local lenSq = dx * dx + dy * dy
    if lenSq < 0.001 then
        return (px - ax) ^ 2 + (py - ay) ^ 2
    end
    local t = ((px - ax) * dx + (py - ay) * dy) / lenSq
    if t < 0 then t = 0 elseif t > 1 then t = 1 end
    local cx, cy = ax + t * dx, ay + t * dy
    return (px - cx) ^ 2 + (py - cy) ^ 2
end

-- Ultra-lightweight live geometry (~16 Hz steering, A* ONLY on target change or off-route deviation!)
local acc = 0
local partialAcc = 0
local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    partialAcc = partialAcc + dt
    if acc < 0.06 then return end
    acc = 0

    local t = Nav.target
    if not (t and t.mapID and t.x and t.y) or (IsInInstance and select(1, IsInInstance())) then
        Nav.distance = nil
        Nav.angle    = nil
        Nav.polyline = nil
        Nav.arrived  = false
        Nav.sameMap  = false
        return
    end

    local pInst, pwx, pwy, pMap = Nav.GetPlayerWorldPos()
    if not cachedTargetInst then
        cachedTargetInst, cachedTargetWX, cachedTargetWY = Nav.MapToWorld(t.mapID, t.x, t.y)
    end
    local tInst, twx, twy = cachedTargetInst, cachedTargetWX, cachedTargetWY

    if not (pInst and pwx and pwy and tInst and twx and twy and pInst == tInst) then
        Nav.distance = nil
        Nav.angle    = nil
        Nav.polyline = nil
        Nav.arrived  = false
        Nav.sameMap  = (pMap == t.mapID)
        return
    end

    -- Check if we need to run A*: ONLY when no path yet, strayed >45yd off current segment, or partial path refresh
    local needRecompute = (Nav.polyline == nil)
    if not needRecompute and Nav.polyline and #Nav.polyline >= 2 then
        -- Advance past reached intermediate waypoints smoothly without rerunning A*!
        while #Nav.polyline > 2 do
            local p2 = Nav.polyline[2]
            if ((p2.wx - pwx) ^ 2 + (p2.wy - pwy) ^ 2) <= 324 then -- 18 yd
                table.remove(Nav.polyline, 2)
            else
                break
            end
        end
        Nav.polyline[1].wx = pwx
        Nav.polyline[1].wy = pwy

        local p2 = Nav.polyline[2]
        local offDistSq = DistToSegmentSq(pwx, pwy, pwx, pwy, p2.wx, p2.wy)
        if not pathComplete and partialAcc >= 3.5 then
            needRecompute = true
        elseif #Nav.polyline > 2 then
            -- If player moved far off the planned corridor (>55 yd from next bend while moving away)
            local dNext = (p2.wx - pwx) ^ 2 + (p2.wy - pwy) ^ 2
            if dNext > 600 * 600 then needRecompute = true end
        end
    end

    if needRecompute and WF.PathEngine then
        partialAcc = 0
        local pts, totalDist, complete = WF.PathEngine.Compute(pInst, pwx, pwy, twx, twy, false)
        Nav.polyline = pts
        Nav.distance = totalDist
        pathComplete = complete
    elseif Nav.polyline and #Nav.polyline >= 2 then
        -- Recompute remaining distance cheaply along existing polyline
        local rem = 0
        for i = 1, #Nav.polyline - 1 do
            local a, b = Nav.polyline[i], Nav.polyline[i + 1]
            rem = rem + math.sqrt((b.wx - a.wx) ^ 2 + (b.wy - a.wy) ^ 2)
        end
        Nav.distance = rem
    end

    local directDist = math.sqrt((twx - pwx) ^ 2 + (twy - pwy) ^ 2)
    if not Nav.distance then Nav.distance = directDist end

    local steerX, steerY = twx, twy
    if WF.PathEngine and Nav.polyline and #Nav.polyline >= 2 then
        local sx, sy = WF.PathEngine.GetSteeringPoint(Nav.polyline)
        if sx and sy then steerX, steerY = sx, sy end
    end

    local dx = steerX - pwx
    local dy = steerY - pwy
    local facing = GetPlayerFacing and GetPlayerFacing() or 0
    if WF.IsSecret(facing) then facing = 0 end

    local bearing = math.atan2(dy, dx)
    local rel = bearing - facing
    while rel > math.pi do rel = rel - TWO_PI end
    while rel < -math.pi do rel = rel + TWO_PI end

    Nav.angle    = rel
    Nav.arrived  = (directDist <= 14)
    Nav.sameMap  = (pMap == t.mapID)
end)

WF.On("ROUTE_UPDATED", function()
    Nav.ResolveTarget()
end)
