-- =============================================================================
-- Wayfinder // MinimapTrail (4 Signature Minimap Route Styles)
--   1. "chevron"  — Animated directional chevrons (>>>) rotating with every curve
--   2. "ribbon"   — Continuous glowing Laser Ribbon line + traveling light pulse
--   3. "diamond"  — Cascading glowing crystal diamonds (◆ ◆ ◆)
--   4. "dash"     — Sleek tactical oriented dashes (— — —) gliding forward
-- Follows Wayfinder Atlas's curved polyline on both circular & square minimaps!
-- =============================================================================

local _, WF = ...

local Trail = {}
WF.MinimapTrail = Trail

local TEX_CHEVRON = "Interface\\AddOns\\Wayfinder\\Media\\trail_chevron.png"
local TEX_DIAMOND = "Interface\\AddOns\\Wayfinder\\Media\\trail_diamond.png"
local TEX_DASH    = "Interface\\AddOns\\Wayfinder\\Media\\trail_dash.png"
local TEX_ORB     = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"

local OUTDOOR_RADII = { [0] = 233.33, [1] = 200.0, [2] = 166.67, [3] = 133.33, [4] = 100.0, [5] = 66.67 }
local INDOOR_RADII  = { [0] = 150.0,  [1] = 120.0, [2] = 90.0,   [3] = 60.0,   [4] = 40.0,  [5] = 25.0  }

local function GetMinimapRadiusYards()
    local zoom = Minimap:GetZoom() or 0
    local isIndoor = (GetCVar and GetCVar("minimapZoom") ~= GetCVar("minimapInsideZoom")) and IsIndoors and IsIndoors()
    local tbl = isIndoor and INDOOR_RADII or OUTDOOR_RADII
    return tbl[zoom] or 133.33
end

local function IsSquareMinimap()
    if _G.GetMinimapShape then
        local shape = _G.GetMinimapShape()
        if shape == "SQUARE" then return true end
    end
    return false
end

local overlay = CreateFrame("Frame", "WayfinderMinimapTrailOverlay", Minimap)
overlay:SetAllPoints(Minimap)
overlay:SetFrameLevel(Minimap:GetFrameLevel() + 4)

-- Marker pool (shared by chevron, diamond, dash)
local MAX_MARKERS = 28
local markers = {}
for i = 1, MAX_MARKERS do
    local shadow = overlay:CreateTexture(nil, "ARTWORK")
    shadow:Hide()
    local core = overlay:CreateTexture(nil, "OVERLAY")
    core:Hide()
    markers[i] = { shadow = shadow, core = core }
end

-- Ribbon vector line pool (for "ribbon" Laser Ribbon style)
local MAX_SEGS = 24
local lines = {}
for i = 1, MAX_SEGS do
    local bgLine = overlay:CreateLine(nil, "ARTWORK")
    bgLine:SetThickness(4.2)
    bgLine:SetColorTexture(0, 0, 0, 0.72)
    bgLine:Hide()

    local fgLine = overlay:CreateLine(nil, "OVERLAY")
    fgLine:SetThickness(2.2)
    fgLine:Hide()

    lines[i] = { bg = bgLine, fg = fgLine }
end

-- Traveling bright pulse spark for Laser Ribbon
local pulseHalo = overlay:CreateTexture(nil, "OVERLAY", nil, 1)
pulseHalo:SetSize(13, 13)
pulseHalo:SetTexture(TEX_ORB)
pulseHalo:Hide()

local pulseCore = overlay:CreateTexture(nil, "OVERLAY", nil, 2)
pulseCore:SetSize(6, 6)
pulseCore:SetTexture(TEX_ORB)
pulseCore:SetVertexColor(1, 1, 1, 0.98)
pulseCore:Hide()

-- Endpoint destination marker (double diamond/ring)
local endHalo = overlay:CreateTexture(nil, "ARTWORK")
endHalo:SetSize(14, 14)
endHalo:SetTexture(TEX_DIAMOND)
endHalo:SetVertexColor(0, 0, 0, 0.85)
endHalo:Hide()

local endPin = overlay:CreateTexture(nil, "OVERLAY", nil, 2)
endPin:SetSize(10, 10)
endPin:SetTexture(TEX_DIAMOND)
endPin:Hide()

local function HideMarkers()
    for i = 1, MAX_MARKERS do
        markers[i].shadow:Hide()
        markers[i].core:Hide()
    end
end

local function HideRibbon()
    for i = 1, MAX_SEGS do
        lines[i].bg:Hide()
        lines[i].fg:Hide()
    end
    pulseHalo:Hide()
    pulseCore:Hide()
end

local function HideAll()
    HideMarkers()
    HideRibbon()
    endHalo:Hide()
    endPin:Hide()
end

local function IsInsideMinimap(x, y, halfW, halfH, isSq)
    local inset = 7
    if isSq then
        return math.abs(x) <= (halfW - inset) and math.abs(y) <= (halfH - inset)
    else
        local r = math.min(halfW, halfH) - inset
        return (x * x + y * y) <= (r * r)
    end
end

-- Clamp segment (x1,y1)->(x2,y2) to minimap face (returns nil if completely outside)
local function ClipSegmentToFace(x1, y1, x2, y2, halfW, halfH, isSq)
    local in1 = IsInsideMinimap(x1, y1, halfW, halfH, isSq)
    local in2 = IsInsideMinimap(x2, y2, halfW, halfH, isSq)
    if in1 and in2 then return x1, y1, x2, y2 end
    if not in1 and not in2 then return nil end

    -- Binary search exact boundary crossing
    local lo, hi = 0.0, 1.0
    for _ = 1, 8 do
        local mid = (lo + hi) * 0.5
        local mx = x1 + (x2 - x1) * mid
        local my = y1 + (y2 - y1) * mid
        if IsInsideMinimap(mx, my, halfW, halfH, isSq) == in1 then
            lo = mid
        else
            hi = mid
        end
    end
    local cx = x1 + (x2 - x1) * lo
    local cy = y1 + (y2 - y1) * lo
    if in1 then
        return x1, y1, cx, cy
    else
        return cx, cy, x2, y2
    end
end

local flowPhase = 0
local waveT = 0
local acc = 0
local appliedStyle = nil

overlay:SetScript("OnUpdate", function(_, dt)
    if not (WF.db and WF.db.minimapDots) then
        HideAll()
        return
    end
    local N = WF.Nav
    local t = N and N.target
    local pts = N and N.polyline
    if not (t and pts and #pts >= 2 and N.distance and N.distance > 12) then
        HideAll()
        return
    end

    acc = acc + dt
    if acc < 0.065 then return end -- silky 15 Hz, zero stutter
    local stepDt = acc
    acc = 0

    local pwx, pwy = pts[1].wx, pts[1].wy
    if not (pwx and pwy) then
        HideAll()
        return
    end

    local rotateMM = (GetCVar and GetCVar("rotateMinimap") == "1")
    local cosF, sinF = 1, 0
    if rotateMM then
        local facing = GetPlayerFacing and GetPlayerFacing() or 0
        if not WF.IsSecret(facing) then
            cosF, sinF = math.cos(facing), math.sin(facing)
        end
    end

    local halfW = (Minimap:GetWidth() or 140) * 0.5
    local halfH = (Minimap:GetHeight() or 140) * 0.5
    local pxPerYard = halfW / GetMinimapRadiusYards()
    local isSq = IsSquareMinimap()

    local function WorldToPx(wx, wy)
        local dNorth = wx - pwx
        local dEast  = -(wy - pwy)
        if rotateMM then
            local rx = dEast * cosF - dNorth * sinF
            local ry = dEast * sinF + dNorth * cosF
            dEast, dNorth = rx, ry
        end
        return dEast * pxPerYard, dNorth * pxPerYard
    end

    local p = WF.Theme.Get()
    local col = (t.kind == "turnin") and p.ok or p.accent
    local style = (WF.db and WF.db.trailStyle) or "chevron"
    waveT = waveT + stepDt * 5.0

    local lastVisX, lastVisY = nil, nil

    if style == "ribbon" then
        HideMarkers()
        local segIdx = 0
        local visSegs = {}
        local totalVisLen = 0

        for i = 1, #pts - 1 do
            local x1, y1 = WorldToPx(pts[i].wx, pts[i].wy)
            local x2, y2 = WorldToPx(pts[i + 1].wx, pts[i + 1].wy)
            local cx1, cy1, cx2, cy2 = ClipSegmentToFace(x1, y1, x2, y2, halfW, halfH, isSq)
            if cx1 and segIdx < MAX_SEGS then
                local len = math.sqrt((cx2 - cx1) ^ 2 + (cy2 - cy1) ^ 2)
                if len > 1.5 then
                    segIdx = segIdx + 1
                    local l = lines[segIdx]
                    l.bg:SetStartPoint("CENTER", overlay, cx1, cy1)
                    l.bg:SetEndPoint("CENTER", overlay, cx2, cy2)
                    l.bg:Show()

                    l.fg:SetStartPoint("CENTER", overlay, cx1, cy1)
                    l.fg:SetEndPoint("CENTER", overlay, cx2, cy2)
                    l.fg:SetColorTexture(col[1], col[2], col[3], 0.92)
                    l.fg:Show()

                    visSegs[segIdx] = { x1 = cx1, y1 = cy1, x2 = cx2, y2 = cy2, len = len }
                    totalVisLen = totalVisLen + len
                    lastVisX, lastVisY = cx2, cy2
                end
            end
        end
        for i = segIdx + 1, MAX_SEGS do
            lines[i].bg:Hide()
            lines[i].fg:Hide()
        end

        -- Traveling light pulse gliding smoothly from player to target along the ribbon
        if totalVisLen > 12 then
            flowPhase = (flowPhase + stepDt * 62) % totalVisLen
            local rem = flowPhase
            local px, py = nil, nil
            for i = 1, segIdx do
                local s = visSegs[i]
                if rem <= s.len then
                    local f = rem / math.max(0.01, s.len)
                    px = s.x1 + (s.x2 - s.x1) * f
                    py = s.y1 + (s.y2 - s.y1) * f
                    break
                end
                rem = rem - s.len
            end
            if px and py then
                pulseHalo:ClearAllPoints()
                pulseHalo:SetPoint("CENTER", overlay, "CENTER", px, py)
                pulseHalo:SetVertexColor(col[1], col[2], col[3], 0.55)
                pulseHalo:Show()

                pulseCore:ClearAllPoints()
                pulseCore:SetPoint("CENTER", overlay, "CENTER", px, py)
                pulseCore:Show()
            else
                pulseHalo:Hide()
                pulseCore:Hide()
            end
        else
            pulseHalo:Hide()
            pulseCore:Hide()
        end
    else
        HideRibbon()
        local tex, sz, shSz, spacing, useRot
        if style == "diamond" then
            tex, sz, shSz, spacing, useRot = TEX_DIAMOND, 7.5, 10.5, 11, false
        elseif style == "dash" then
            tex, sz, shSz, spacing, useRot = TEX_DASH, 8.5, 11.0, 12, true
        else
            -- "chevron" (default signature style)
            tex, sz, shSz, spacing, useRot = TEX_CHEVRON, 9.0, 11.5, 11, true
        end

        if appliedStyle ~= style then
            appliedStyle = style
            for k = 1, MAX_MARKERS do
                markers[k].shadow:SetTexture(tex)
                markers[k].shadow:SetSize(shSz, shSz)
                markers[k].core:SetTexture(tex)
                markers[k].core:SetSize(sz, sz)
            end
        end

        flowPhase = (flowPhase + stepDt * 20) % spacing
        local mIdx = 0
        local carry = 9 + flowPhase

        for i = 1, #pts - 1 do
            local x1, y1 = WorldToPx(pts[i].wx, pts[i].wy)
            local x2, y2 = WorldToPx(pts[i + 1].wx, pts[i + 1].wy)
            local dx, dy = x2 - x1, y2 - y1
            local segLen = math.sqrt(dx * dx + dy * dy)

            if segLen > 0.5 then
                local dirX, dirY = dx / segLen, dy / segLen
                local rot = useRot and math.atan2(-dirX, dirY) or 0
                local pos = carry
                while pos <= segLen and mIdx < MAX_MARKERS do
                    local px = x1 + dirX * pos
                    local py = y1 + dirY * pos
                    if IsInsideMinimap(px, py, halfW, halfH, isSq) then
                        mIdx = mIdx + 1
                        local m = markers[mIdx]
                        local wave = 0.68 + 0.32 * math.sin(waveT - mIdx * 0.65)

                        m.shadow:SetRotation(rot)
                        m.shadow:SetPoint("CENTER", overlay, "CENTER", px, py)
                        m.shadow:SetVertexColor(0, 0, 0, 0.72 * wave)
                        m.shadow:Show()

                        m.core:SetRotation(rot)
                        m.core:SetPoint("CENTER", overlay, "CENTER", px, py)
                        m.core:SetVertexColor(col[1], col[2], col[3], wave)
                        m.core:Show()

                        lastVisX, lastVisY = px, py
                    end
                    pos = pos + spacing
                end
                carry = pos - segLen
            end
            if mIdx >= MAX_MARKERS then break end
        end

        for i = mIdx + 1, MAX_MARKERS do
            markers[i].shadow:Hide()
            markers[i].core:Hide()
        end
    end

    -- Destination endpoint diamond pin
    local gx, gy = WorldToPx(pts[#pts].wx, pts[#pts].wy)
    local ex, ey = gx, gy
    if not IsInsideMinimap(gx, gy, halfW, halfH, isSq) then
        ex, ey = lastVisX, lastVisY
    end
    if ex and ey then
        endHalo:ClearAllPoints()
        endHalo:SetPoint("CENTER", overlay, "CENTER", ex, ey)
        endHalo:Show()

        endPin:ClearAllPoints()
        endPin:SetPoint("CENTER", overlay, "CENTER", ex, ey)
        endPin:SetVertexColor(col[1], col[2], col[3], 1.0)
        endPin:Show()
    else
        endHalo:Hide()
        endPin:Hide()
    end
end)

function Trail.Refresh()
    if not (WF.db and WF.db.minimapDots) then
        HideAll()
    end
end
