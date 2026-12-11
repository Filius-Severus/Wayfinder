-- =============================================================================
-- Wayfinder Atlas // Tile Registry (100% Embedded inside Wayfinder\AtlasMesh\)
-- Stores ultra-compact RLE-encoded walkability tiles per WoW ADT (533.33 yd)
-- and decodes them lazily on demand ONLY for the tiles around the player.
--
-- Cell encoding (per cell in NxN grid, default N = 32 -> ~16.67 yd/cell):
--   0 = Blocked (cliff > 50 deg, deep water, void)
--   1 = Walkable terrain (normal cost 1.0)
--   2 = Road / Bridge / Preferred path (low cost 0.65)
--   3 = Steep / Shallow water (high cost 1.8)
-- =============================================================================

local _, WF = ...

local Atlas = {}
WF.Atlas = Atlas

Atlas.TILE_SIZE = 533.333333333
Atlas.ORIGIN    = 32 * Atlas.TILE_SIZE -- 17066.6667 yd (WoW ADT 0,0 corner)
Atlas.GRID_N    = 64                   -- 64x64 cells per ADT tile (~8.33 yd/cell)

-- Raw compressed tiles: rawTiles[instID][tileKey] = rleString
Atlas.rawTiles  = {}
-- Lazily decoded byte arrays: decoded[instID][tileKey] = { [0..N*N-1] = cellType }
Atlas.decoded   = {}
Atlas.tileCount = 0

function Atlas.RegisterTile(instID, tx, ty, rleData)
    if not Atlas.rawTiles[instID] then
        Atlas.rawTiles[instID] = {}
        Atlas.decoded[instID]  = {}
    end
    local key = tx * 64 + ty
    Atlas.rawTiles[instID][key] = rleData
    Atlas.tileCount = Atlas.tileCount + 1
end

-- Convert WoW world coordinates (wx north, wy west) to global cell coordinates (gx, gy)
function Atlas.WorldToCell(wx, wy)
    local cellSize = Atlas.TILE_SIZE / Atlas.GRID_N
    local fx = (Atlas.ORIGIN - wx) / cellSize
    local fy = (Atlas.ORIGIN - wy) / cellSize
    return math.floor(fx), math.floor(fy)
end

-- Convert global cell coordinates (gx, gy) back to WoW world center (wx, wy)
function Atlas.CellToWorld(gx, gy)
    local cellSize = Atlas.TILE_SIZE / Atlas.GRID_N
    local wx = Atlas.ORIGIN - (gx + 0.5) * cellSize
    local wy = Atlas.ORIGIN - (gy + 0.5) * cellSize
    return wx, wy
end

-- Decode RLE string ("<count><digit>" or single digits, e.g. "120,41,...") into flat table
local function DecodeTile(rle)
    local out = {}
    local idx = 0
    local n = #rle
    local i = 1
    while i <= n do
        local b = string.byte(rle, i)
        -- Digits 0..3 as singletons or uppercase letter A..Z = run length + value
        -- Compact format: each char encodes (value 0..3) in low 2 bits + run length (1..16) in high 4 bits, + 35 offset
        -- ASCII 35 ('#') .. 98 ('b') -> 64 printable safe Lua chars!
        local code = b - 35
        if code >= 0 and code < 64 then
            local val = code % 4
            local run = math.floor(code / 4) + 1
            for _ = 1, run do
                out[idx] = val
                idx = idx + 1
            end
        end
        i = i + 1
    end
    return out
end

function Atlas.HasDataForInstance(instID)
    return Atlas.rawTiles[instID] ~= nil and next(Atlas.rawTiles[instID]) ~= nil
end

-- Sample cell walkability type (0=blocked, 1=walkable, 2=road, 3=slow)
-- Returns nil if no tile is baked for that coordinate (fallback to open terrain)
function Atlas.GetCell(instID, gx, gy)
    local instRaw = Atlas.rawTiles[instID]
    if not instRaw then return nil end

    local N = Atlas.GRID_N
    local tx = math.floor(gx / N)
    local ty = math.floor(gy / N)
    if tx < 0 or tx > 63 or ty < 0 or ty > 63 then return 0 end

    local key = tx * 64 + ty
    local instDec = Atlas.decoded[instID]
    local tile = instDec[key]
    if tile == nil then
        local raw = instRaw[key]
        if not raw then
            instDec[key] = false
            return nil
        end
        tile = DecodeTile(raw)
        instDec[key] = tile
    end
    if tile == false then return nil end

    local lx = gx - tx * N
    local ly = gy - ty * N
    return tile[ly * N + lx] or 0
end
