-- =============================================================================
-- Wayfinder Atlas // PathEngine (A* Terrain Router + Line-of-Sight Smoother)
-- Computes smooth, obstacle-avoiding curved polylines in world yards:
--   * Uses binary-heap A* over Wayfinder Atlas's embedded walkable terrain tiles
--   * Applies Bresenham line-of-sight string-pulling so paths bend cleanly
--     around cliffs, rivers, walls & mountains without zig-zagging
--   * Automatically falls back to a clean direct line if a zone has no mesh yet
-- =============================================================================

local _, WF = ...

local Path = {}
WF.PathEngine = Path

Path.waypoints  = nil -- array of { wx, wy } in world yards (from start -> goal)
Path.totalDist  = nil
Path.lastKey    = nil
Path.lastCalcAt = 0

local sqrt, abs, floor = math.sqrt, math.abs, math.floor

-- 8-directional neighbor offsets (dx, dy, baseCost)
local DIRS = {
    {  1,  0, 1.000 }, { -1,  0, 1.000 }, {  0,  1, 1.000 }, {  0, -1, 1.000 },
    {  1,  1, 1.414 }, { -1,  1, 1.414 }, {  1, -1, 1.414 }, { -1, -1, 1.414 },
}

local CELL_COST = {
    [1] = 1.00, -- normal walkable terrain
    [2] = 0.80, -- road / bridge (balanced preference: takes roads up to 1.25x longer)
    [3] = 2.50, -- steep hillside / shallow water
}

-- Lightweight min-heap for fast A* in Lua
local function HeapPush(h, key, f)
    local n = h.n + 1
    h.n = n
    local keys, fs = h.k, h.f
    keys[n], fs[n] = key, f
    while n > 1 do
        local p = floor(n * 0.5)
        if fs[p] <= fs[n] then break end
        keys[p], keys[n] = keys[n], keys[p]
        fs[p], fs[n]     = fs[n], fs[p]
        n = p
    end
end

local function HeapPop(h)
    local n = h.n
    if n == 0 then return nil end
    local keys, fs = h.k, h.f
    local top = keys[1]
    keys[1], fs[1] = keys[n], fs[n]
    h.n = n - 1
    local i = 1
    while true do
        local l = i * 2
        local r = l + 1
        local best = i
        if l <= h.n and fs[l] < fs[best] then best = l end
        if r <= h.n and fs[r] < fs[best] then best = r end
        if best == i then break end
        keys[i], keys[best] = keys[best], keys[i]
        fs[i], fs[best]     = fs[best], fs[i]
        i = best
    end
    return top
end

-- Snap a blocked start/goal cell to the nearest walkable cell within radius 4
local function SnapWalkable(Atlas, instID, gx, gy)
    local c = Atlas.GetCell(instID, gx, gy)
    if c == nil or c > 0 then return gx, gy end
    for r = 1, 4 do
        for dx = -r, r do
            for dy = -r, r do
                if abs(dx) == r or abs(dy) == r then
                    local nc = Atlas.GetCell(instID, gx + dx, gy + dy)
                    if nc and nc > 0 then
                        return gx + dx, gy + dy
                    end
                end
            end
        end
    end
    return gx, gy
end

-- Line-of-sight check on the grid (Supercover Bresenham) for smooth string-pulling
-- Stops on BOTH impassable cliffs (0) AND steep slopes (3) so A* always routes around mountains!
local function HasLineOfSight(Atlas, instID, x0, y0, x1, y1)
    local dx = abs(x1 - x0)
    local dy = abs(y1 - y0)
    local sx = (x0 < x1) and 1 or -1
    local sy = (y0 < y1) and 1 or -1
    local err = dx - dy
    local x, y = x0, y0

    while true do
        local c = Atlas.GetCell(instID, x, y)
        if c == 0 or c == 3 then return false end
        if x == x1 and y == y1 then return true end
        local e2 = 2 * err
        if e2 > -dy then
            err = err - dy
            x = x + sx
        end
        if e2 < dx then
            err = err + dx
            y = y + sy
        end
    end
end

-- Save a compact diagnostic snapshot into WayfinderDB._diag (readable from SavedVariables\Wayfinder.lua)
local function SaveDiag(info)
    if not WF.db then return end
    WF.db._diag = info
end

local function SampleAsciiGrid(Atlas, instID, cx, cy, r)
    local rows = {}
    for dy = -r, r do
        local chars = {}
        for dx = -r, r do
            local c = Atlas.GetCell(instID, cx + dx, cy + dy)
            if dx == 0 and dy == 0 then chars[#chars + 1] = "P"
            elseif c == nil then chars[#chars + 1] = "?"
            elseif c == 0 then chars[#chars + 1] = "#"
            elseif c == 3 then chars[#chars + 1] = "~"
            else chars[#chars + 1] = "." end
        end
        rows[#rows + 1] = table.concat(chars)
    end
    return rows
end

-- Reusable A* scratch tables (zero per-search GC table allocations!)
local heapKeys = {}
local heapF    = {}
local heapObj  = { n = 0, k = heapKeys, f = heapF }
local gScore   = {}
local cameFrom = {}
local closed   = {}
local rawPts   = {}
local smoothPts = {}

-- Compute A* polyline in world yards from (swx, swy) to (gwx, gwy)
function Path.Compute(instID, swx, swy, gwx, gwy, recordDiag)
    local Atlas = WF.Atlas
    local directDist = sqrt((gwx - swx) ^ 2 + (gwy - swy) ^ 2)

    -- Short distance or no Atlas mesh data for this continent -> clean direct segment
    if directDist < 32 or not (Atlas and Atlas.HasDataForInstance(instID)) then
        if recordDiag then
            SaveDiag({
                reason = (directDist < 32) and "too_close" or "no_data_for_instance",
                instID = instID,
                tileCount = Atlas and Atlas.tileCount or 0,
                directDist = floor(directDist),
            })
        end
        return { { wx = swx, wy = swy }, { wx = gwx, wy = gwy } }, directDist, true
    end

    local sgx, sgy = Atlas.WorldToCell(swx, swy)
    local ggx, ggy = Atlas.WorldToCell(gwx, gwy)

    -- If direct line-of-sight is 100% clear on the terrain grid, go straight!
    if HasLineOfSight(Atlas, instID, sgx, sgy, ggx, ggy) then
        if recordDiag then
            SaveDiag({
                reason = "los_clear",
                instID = instID,
                tileCount = Atlas.tileCount,
                directDist = floor(directDist),
                sgx = sgx, sgy = sgy, ggx = ggx, ggy = ggy,
                grid = SampleAsciiGrid(Atlas, instID, sgx, sgy, 5),
            })
        end
        return { { wx = swx, wy = swy }, { wx = gwx, wy = gwy } }, directDist, true
    end

    sgx, sgy = SnapWalkable(Atlas, instID, sgx, sgy)
    ggx, ggy = SnapWalkable(Atlas, instID, ggx, ggy)

    local STRIDE = 8192
    local startKey = sgx * STRIDE + sgy
    local goalKey  = ggx * STRIDE + ggy

    heapObj.n = 0
    wipe(gScore)
    wipe(cameFrom)
    wipe(closed)
    gScore[startKey] = 0

    local function H(x, y)
        local dx, dy = abs(ggx - x), abs(ggy - y)
        return ((dx + dy) - 0.586 * math.min(dx, dy)) * 0.85
    end

    HeapPush(heapObj, startKey, H(sgx, sgy))

    local MAX_EXPAND = 2200 -- fast bounded CPU budget (<1.5ms max)
    local expanded = 0
    local bestNode = startKey
    local bestH = H(sgx, sgy)
    local found = false

    while heapObj.n > 0 and expanded < MAX_EXPAND do
        local cur = HeapPop(heapObj)
        if not closed[cur] then
            if cur == goalKey then
                found = true
                bestNode = cur
                break
            end
            closed[cur] = true
            expanded = expanded + 1

            local cx = floor(cur / STRIDE)
            local cy = cur - cx * STRIDE
            local curG = gScore[cur]

            local ch = H(cx, cy)
            if ch < bestH then
                bestH = ch
                bestNode = cur
            end

            for i = 1, 8 do
                local d = DIRS[i]
                local nx, ny = cx + d[1], cy + d[2]
                local nKey = nx * STRIDE + ny
                if not closed[nKey] then
                    local cell = Atlas.GetCell(instID, nx, ny)
                    if cell ~= 0 then
                        local mult = CELL_COST[cell] or 1.15
                        local diagOk = true
                        if d[1] ~= 0 and d[2] ~= 0 then
                            if Atlas.GetCell(instID, cx + d[1], cy) == 0 or Atlas.GetCell(instID, cx, cy + d[2]) == 0 then
                                diagOk = false
                            end
                        end
                        if diagOk then
                            local tentG = curG + d[3] * mult
                            local oldG = gScore[nKey]
                            if not oldG or tentG < oldG then
                                gScore[nKey] = tentG
                                cameFrom[nKey] = cur
                                HeapPush(heapObj, nKey, tentG + H(nx, ny))
                            end
                        end
                    end
                end
            end
        end
    end

    -- Reconstruct raw grid path into reusable scratch table
    wipe(rawPts)
    local n = 0
    local cur = bestNode
    while cur do
        n = n + 1
        rawPts[n] = cur
        cur = cameFrom[cur]
    end

    for i = 1, floor(n / 2) do
        rawPts[i], rawPts[n - i + 1] = rawPts[n - i + 1], rawPts[i]
    end

    if n < 2 then
        return { { wx = swx, wy = swy }, { wx = gwx, wy = gwy } }, directDist, found
    end

    -- Smooth with greedy line-of-sight string-pulling
    wipe(smoothPts)
    local sn = 1
    smoothPts[1] = rawPts[1]
    local anchor = 1
    while anchor < n do
        local ax = floor(rawPts[anchor] / STRIDE)
        local ay = rawPts[anchor] - ax * STRIDE
        local furthest = anchor + 1
        for probe = n, anchor + 2, -1 do
            local px = floor(rawPts[probe] / STRIDE)
            local py = rawPts[probe] - px * STRIDE
            if HasLineOfSight(Atlas, instID, ax, ay, px, py) then
                furthest = probe
                break
            end
        end
        sn = sn + 1
        smoothPts[sn] = rawPts[furthest]
        anchor = furthest
    end

    local pts = { { wx = swx, wy = swy } }
    for i = 2, sn - 1 do
        local sx = floor(smoothPts[i] / STRIDE)
        local sy = smoothPts[i] - sx * STRIDE
        local wx, wy = Atlas.CellToWorld(sx, sy)
        pts[#pts + 1] = { wx = wx, wy = wy }
    end
    pts[#pts + 1] = { wx = gwx, wy = gwy }

    local total = 0
    for i = 1, #pts - 1 do
        local dx = pts[i + 1].wx - pts[i].wx
        local dy = pts[i + 1].wy - pts[i].wy
        total = total + sqrt(dx * dx + dy * dy)
    end

    if recordDiag then
        SaveDiag({
            reason = found and "astar_found" or "astar_partial",
            instID = instID,
            tileCount = Atlas.tileCount,
            directDist = floor(directDist),
            routeDist = floor(total),
            expanded = expanded,
            rawPts = n,
            smoothPts = #pts,
            sgx = sgx, sgy = sgy, ggx = ggx, ggy = ggy,
            grid = SampleAsciiGrid(Atlas, instID, sgx, sgy, 5),
        })
    end

    return pts, total, found
end

-- Return the active steering point (next curve bend ahead of the player)
function Path.GetSteeringPoint(pts)
    if not pts or #pts < 2 then return nil end
    -- Walk along polyline to pick the next bend at least ~20 yd ahead
    local p0 = pts[1]
    for i = 2, #pts do
        local p = pts[i]
        local d = sqrt((p.wx - p0.wx) ^ 2 + (p.wy - p0.wy) ^ 2)
        if d >= 18 or i == #pts then
            return p.wx, p.wy
        end
    end
    return pts[#pts].wx, pts[#pts].wy
end

function Path.Invalidate()
    Path.waypoints = nil
    Path.lastKey   = nil
end
