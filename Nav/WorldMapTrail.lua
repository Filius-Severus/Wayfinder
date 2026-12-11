-- =============================================================================
-- Wayfinder // WorldMapTrail
-- Interactive World Map (M) visualization (supports Blizzard Map & OpenMap):
--   * Constant screen-space sizing at ANY zoom level (via GetEffectiveScale)
--   * Theme-colored crisp circular badges with vector ! / ? (zero 2004 pixelation)
--   * Translucent high-contrast objective area circles with gentle pulse
--   * Curved Wayfinder Atlas route trail drawn directly on M (matches your chosen
--     style: Chevrons, Laser Line, Crystals, or Tactical Dashes!)
--   * Interactive hover tooltips + Left-click to guide + Right-click to return
-- =============================================================================

local _, WF = ...

local WMT = {}
WF.WorldMapTrail = WMT

local overlay = nil
local currentParent = nil

local areaShadow, areaFill, areaRing = nil, nil, nil
local targetBtn, targetBg, targetRing, targetGlyph = nil, nil, nil, nil

local MAX_PINS = 30
local pins = {}

local MAX_TRAIL_MARKS = 44
local trailMarks = {}

local MAX_TRAIL_LINES = 32
local trailLines = {}

local CIRCLE_TEX  = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local RING_TEX    = "Interface\\AddOns\\Wayfinder\\Media\\arrow_ring_hd.png"
local TEX_CHEVRON = "Interface\\AddOns\\Wayfinder\\Media\\trail_chevron.png"
local TEX_DIAMOND = "Interface\\AddOns\\Wayfinder\\Media\\trail_diamond.png"
local TEX_DASH    = "Interface\\AddOns\\Wayfinder\\Media\\trail_dash.png"
local PIN_ACCEPT  = "Interface\\AddOns\\Wayfinder\\Media\\pin_accept.png"
local PIN_TURNIN  = "Interface\\AddOns\\Wayfinder\\Media\\pin_turnin.png"
local PIN_CORPSE  = "Interface\\AddOns\\Wayfinder\\Media\\pin_corpse.png"

local function ShowPinTooltip(anchor, step)
    if not step then return end
    local p = WF.Theme.Get()
    GameTooltip:SetOwner(anchor, "ANCHOR_RIGHT")

    local lvlStr = step.level and ("  |cFF9AA0AA[" .. step.level .. "]|r") or ""
    GameTooltip:AddLine((step.title or "") .. lvlStr, p.accent[1], p.accent[2], p.accent[3])

    if step.kind == "turnin" then
        GameTooltip:AddLine(WF.L("Ready to Turn In", "Lista para Entregar"), p.ok[1], p.ok[2], p.ok[3])
        if step.npcName then
            GameTooltip:AddLine("NPC: |cFFFFFFFF" .. step.npcName .. "|r", 0.85, 0.85, 0.88)
        end
    elseif step.kind == "accept" then
        GameTooltip:AddLine(WF.L("Available Quest", "Misión Disponible"), p.accent[1], p.accent[2], p.accent[3])
        if step.npcName then
            GameTooltip:AddLine("NPC: |cFFFFFFFF" .. step.npcName .. "|r", 0.85, 0.85, 0.88)
        end
    elseif step.kind == "objective" then
        GameTooltip:AddLine(WF.L("Active Objective", "Objetivo Activo"), p.warn[1], p.warn[2], p.warn[3])
        if type(step.objs) == "table" and #step.objs > 0 then
            for _, o in ipairs(step.objs) do
                if o.text and o.text ~= "" then
                    if o.finished then
                        GameTooltip:AddLine("  • " .. o.text, 0.35, 0.86, 0.52)
                    else
                        GameTooltip:AddLine("  • " .. o.text, 0.92, 0.92, 0.95)
                    end
                end
            end
        elseif step.npcName then
            GameTooltip:AddLine("  • " .. step.npcName, 0.92, 0.92, 0.95)
        end
    end

    GameTooltip:AddLine(" ")
    local isManual = WF.Nav and WF.Nav.manualTarget and WF.Nav.manualTarget.questID == step.questID and WF.Nav.manualTarget.kind == step.kind
    if isManual then
        GameTooltip:AddLine(WF.L("Currently focused (Manual)", "Foco manual activo"), 0.45, 0.92, 0.85)
        GameTooltip:AddLine(WF.L("Right-click: Return to automatic route", "Clic der: Volver a la ruta automática"), 0.78, 0.80, 0.85)
    else
        GameTooltip:AddLine(WF.L("Left-click: Guide me here", "Clic izq: Llévame aquí"), 0.45, 0.92, 0.58)
        if WF.Nav and WF.Nav.manualTarget then
            GameTooltip:AddLine(WF.L("Right-click: Return to automatic route", "Clic der: Volver a la ruta automática"), 0.78, 0.80, 0.85)
        end
    end
    GameTooltip:Show()
end

local function HandlePinClick(step, mouseBtn)
    if not step then return end
    if mouseBtn == "RightButton" then
        if WF.Nav and WF.Nav.manualTarget then
            WF.Nav.ClearManualTarget()
            if WF.GuideFrame then WF.GuideFrame.Refresh() end
            WF.Print(WF.L("Returned to automatic route.", "De vuelta a la ruta automática."))
        end
    elseif mouseBtn == "LeftButton" then
        if WF.Nav then
            WF.Nav.SetManualTarget(step)
            if WF.GuideFrame then WF.GuideFrame.Refresh() end
            WF.Print(WF.L("Guiding to: |cFFFFFFFF", "Llevándote a: |cFFFFFFFF") .. tostring(step.title) .. "|r")
        end
    end
end

local function FindOpenMapCanvas()
    local O = _G.OpenMapAPI
    if type(O) ~= "table" or type(O.WorldFromMap) ~= "function" then return nil end
    local blizzCanvas = WorldMapFrame and WorldMapFrame.GetCanvas and WorldMapFrame:GetCanvas()
    if not blizzCanvas or blizzCanvas:GetAlpha() > 0.01 then return nil end

    local sc = blizzCanvas:GetParent()
    if not sc then return nil end

    local parents = { sc, WorldMapFrame }
    for _, parent in ipairs(parents) do
        local kids = { parent:GetChildren() }
        for _, f in ipairs(kids) do
            if f ~= sc and f ~= blizzCanvas and f ~= overlay and f:IsShown() and f:GetNumPoints() > 0 then
                local _, rel = f:GetPoint(1)
                if rel == sc then
                    local subKids = { f:GetChildren() }
                    for _, c in ipairs(subKids) do
                        if c ~= overlay and c:IsShown() and (c:GetWidth() or 0) > 80 and (c:GetHeight() or 0) > 80 then
                            return c, O
                        end
                    end
                end
            end
        end
    end
    return nil
end

local function CreateInteractivePin(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self)
        if self._step then ShowPinTooltip(self, self._step) end
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f:SetScript("OnMouseUp", function(self, btn)
        if self._step then HandlePinClick(self._step, btn) end
    end)
    f:Hide()
    return f
end

local function EnsureOverlay()
    if not (WorldMapFrame and WorldMapFrame.GetCanvas) then return false, nil, nil end
    local blizzCanvas = WorldMapFrame:GetCanvas()
    if not blizzCanvas then return false, nil, nil end

    local omCanvas, O = FindOpenMapCanvas()
    local targetParent = omCanvas or blizzCanvas

    if not overlay then
        overlay = CreateFrame("Frame", "WayfinderWorldMapOverlay", UIParent)

        areaShadow = overlay:CreateTexture(nil, "BACKGROUND")
        areaShadow:SetTexture(CIRCLE_TEX)
        areaShadow:SetVertexColor(0.02, 0.03, 0.05, 0.50)
        areaShadow:Hide()

        areaFill = overlay:CreateTexture(nil, "BORDER")
        areaFill:SetTexture(CIRCLE_TEX)
        areaFill:Hide()

        areaRing = overlay:CreateTexture(nil, "ARTWORK")
        areaRing:SetTexture(RING_TEX)
        areaRing:Hide()

        -- Curved route trail pools (markers & ribbon lines)
        for i = 1, MAX_TRAIL_MARKS do
            local sh = overlay:CreateTexture(nil, "ARTWORK")
            sh:Hide()
            local cr = overlay:CreateTexture(nil, "OVERLAY")
            cr:Hide()
            trailMarks[i] = { sh = sh, cr = cr }
        end

        for i = 1, MAX_TRAIL_LINES do
            local bg = overlay:CreateLine(nil, "ARTWORK")
            bg:SetColorTexture(0, 0, 0, 0.72)
            bg:Hide()
            local fg = overlay:CreateLine(nil, "OVERLAY")
            fg:Hide()
            trailLines[i] = { bg = bg, fg = fg }
        end

        -- Secondary interactive pins (theme-colored circular badge + vector ! / ?)
        for i = 1, MAX_PINS do
            local hit = CreateInteractivePin(overlay)

            local ring = hit:CreateTexture(nil, "ARTWORK")
            ring:SetTexture(CIRCLE_TEX)
            ring:SetPoint("CENTER")

            local bg = hit:CreateTexture(nil, "ARTWORK", nil, 1)
            bg:SetTexture(CIRCLE_TEX)
            bg:SetPoint("CENTER")

            local glyph = hit:CreateFontString(nil, "OVERLAY")
            WF.Theme.SetFont(glyph, 12, "OUTLINE")
            glyph:SetPoint("CENTER", 0, 0)

            pins[i] = { hit = hit, ring = ring, bg = bg, glyph = glyph }
        end

        -- Primary active target interactive badge
        targetBtn = CreateInteractivePin(overlay)
        targetRing = targetBtn:CreateTexture(nil, "ARTWORK")
        targetRing:SetTexture(CIRCLE_TEX)
        targetRing:SetPoint("CENTER")

        targetBg = targetBtn:CreateTexture(nil, "ARTWORK", nil, 1)
        targetBg:SetTexture(CIRCLE_TEX)
        targetBg:SetPoint("CENTER")

        targetGlyph = targetBtn:CreateFontString(nil, "OVERLAY")
        WF.Theme.SetFont(targetGlyph, 14, "OUTLINE")
        targetGlyph:SetPoint("CENTER", 0, 0)
    end

    if currentParent ~= targetParent then
        currentParent = targetParent
        overlay:SetParent(targetParent)
        overlay:ClearAllPoints()
        overlay:SetAllPoints(targetParent)
    end
    overlay:SetAlpha(1)

    if omCanvas and O then
        local lvl = (omCanvas:GetFrameLevel() or 10) + 40
        if type(O.ArtTopLevel) == "function" then
            local ok, top = pcall(O.ArtTopLevel)
            if ok and type(top) == "number" and top + 8 > lvl then
                lvl = top + 8
            end
        end
        overlay:SetFrameLevel(lvl)
        overlay:Show()
        return true, true, O
    else
        overlay:SetFrameLevel(math.max((blizzCanvas:GetFrameLevel() or 10) + 200, 2600))
        overlay:Show()
        return true, false, nil
    end
end

local function HideTrail()
    for i = 1, MAX_TRAIL_MARKS do
        if trailMarks[i] then
            trailMarks[i].sh:Hide()
            trailMarks[i].cr:Hide()
        end
    end
    for i = 1, MAX_TRAIL_LINES do
        if trailLines[i] then
            trailLines[i].bg:Hide()
            trailLines[i].fg:Hide()
        end
    end
end

local function HideAll()
    HideTrail()
    if areaShadow then areaShadow:Hide() end
    if areaFill then areaFill:Hide() end
    if areaRing then areaRing:Hide() end
    if targetBtn then targetBtn._step = nil; targetBtn:Hide() end
    for i = 1, MAX_PINS do
        if pins[i] then
            pins[i].hit._step = nil
            pins[i].hit:Hide()
        end
    end
end

local sharedProjVec = CreateVector2D and CreateVector2D(0, 0) or nil

local function ProjectToCanvas(mapID, xPct, yPct, w, h, isOpenMap, O, shownMapID)
    if not (mapID and xPct and yPct) then return nil, nil end
    if isOpenMap and O then
        local ok, u, v = pcall(O.WorldFromMap, mapID, xPct / 100, yPct / 100)
        if ok and type(u) == "number" and type(v) == "number" then
            return u * w, -(v * h)
        end
        return nil, nil
    else
        if mapID == shownMapID then
            return (xPct / 100) * w, -((yPct / 100) * h)
        end
        -- When viewing parent continent/world zoom, project quest's world coords onto shownMapID!
        if shownMapID and WF.Nav and WF.Nav.MapToWorld and C_Map and C_Map.GetMapPosFromWorldPos then
            local instID, wx, wy = WF.Nav.MapToWorld(mapID, xPct, yPct)
            if instID and wx and wy then
                if not sharedProjVec and CreateVector2D then sharedProjVec = CreateVector2D(0, 0) end
                if sharedProjVec then
                    sharedProjVec:SetXY(wx, wy)
                    local ok, _, mPos = pcall(C_Map.GetMapPosFromWorldPos, instID, sharedProjVec, shownMapID)
                    if ok and mPos then
                        local mx, my = mPos:GetXY()
                        if mx and my and not WF.IsSecret(mx) and not WF.IsSecret(my) and mx >= 0 and mx <= 1 and my >= 0 and my <= 1 then
                            return mx * w, -(my * h)
                        end
                    end
                end
            end
        end
        return nil, nil
    end
end

-- Project a world yard point (wx, wy) onto the current map canvas using C_Map.GetMapPosFromWorldPos
local sharedWorldVec = CreateVector2D and CreateVector2D(0, 0) or nil
local function ProjectWorldToCanvas(instID, wx, wy, mapIDHint, w, h, isOpenMap, O, shownMapID)
    if not (instID and wx and wy and C_Map and C_Map.GetMapPosFromWorldPos) then return nil, nil end
    if not sharedWorldVec and CreateVector2D then sharedWorldVec = CreateVector2D(0, 0) end
    if not sharedWorldVec then return nil, nil end
    sharedWorldVec:SetXY(wx, wy)
    local targetMap = isOpenMap and (mapIDHint or shownMapID) or shownMapID
    if not targetMap then return nil, nil end
    local ok, mID, mPos = pcall(C_Map.GetMapPosFromWorldPos, instID, sharedWorldVec, targetMap)
    if ok and mPos then
        local mx, my = mPos:GetXY()
        if mx and my and not WF.IsSecret(mx) and not WF.IsSecret(my) then
            return ProjectToCanvas(mID or targetMap, mx * 100, my * 100, w, h, isOpenMap, O, shownMapID)
        end
    end
    return nil, nil
end

-- Draw curved Wayfinder Atlas route polyline on the big World Map (M)
local function DrawWorldTrail(w, h, invScale, isOpenMap, O, shownMapID, p)
    local N = WF.Nav
    local t = N and N.target
    local pts = N and N.polyline
    if not (t and pts and #pts >= 2) then
        HideTrail()
        return
    end

    local pInst = N.GetPlayerWorldPos()
    if not pInst then
        HideTrail()
        return
    end

    local col = (t.kind == "turnin") and p.ok or p.accent
    local style = (WF.db and WF.db.trailStyle) or "chevron"

    -- Project polyline vertices onto canvas
    local cPts = {}
    for i = 1, #pts do
        local cx, cy = ProjectWorldToCanvas(pInst, pts[i].wx, pts[i].wy, t.mapID, w, h, isOpenMap, O, shownMapID)
        if cx and cy then
            cPts[#cPts + 1] = { x = cx, y = cy }
        end
    end
    if #cPts < 2 then
        HideTrail()
        return
    end

    if style == "ribbon" then
        for i = 1, MAX_TRAIL_MARKS do
            trailMarks[i].sh:Hide()
            trailMarks[i].cr:Hide()
        end
        local lIdx = 0
        for i = 1, #cPts - 1 do
            if lIdx < MAX_TRAIL_LINES then
                lIdx = lIdx + 1
                local l = trailLines[lIdx]
                l.bg:SetThickness(math.max(1.5, 4.5 * invScale))
                l.bg:SetStartPoint("TOPLEFT", overlay, cPts[i].x, cPts[i].y)
                l.bg:SetEndPoint("TOPLEFT", overlay, cPts[i + 1].x, cPts[i + 1].y)
                l.bg:Show()

                l.fg:SetThickness(math.max(1.0, 2.4 * invScale))
                l.fg:SetColorTexture(col[1], col[2], col[3], 0.94)
                l.fg:SetStartPoint("TOPLEFT", overlay, cPts[i].x, cPts[i].y)
                l.fg:SetEndPoint("TOPLEFT", overlay, cPts[i + 1].x, cPts[i + 1].y)
                l.fg:Show()
            end
        end
        for i = lIdx + 1, MAX_TRAIL_LINES do
            trailLines[i].bg:Hide()
            trailLines[i].fg:Hide()
        end
    else
        for i = 1, MAX_TRAIL_LINES do
            trailLines[i].bg:Hide()
            trailLines[i].fg:Hide()
        end
        local tex, sz, shSz, useRot
        if style == "diamond" then
            tex, sz, shSz, useRot = TEX_DIAMOND, 8 * invScale, 11 * invScale, false
        elseif style == "dash" then
            tex, sz, shSz, useRot = TEX_DASH, 9 * invScale, 12 * invScale, true
        else
            tex, sz, shSz, useRot = TEX_CHEVRON, 10 * invScale, 13 * invScale, true
        end

        local spacing = 14 * invScale
        local mIdx = 0
        local carry = 10 * invScale

        for i = 1, #cPts - 1 do
            local x1, y1 = cPts[i].x, cPts[i].y
            local x2, y2 = cPts[i + 1].x, cPts[i + 1].y
            local dx, dy = x2 - x1, y2 - y1
            local segLen = math.sqrt(dx * dx + dy * dy)
            if segLen > 0.5 then
                local dirX, dirY = dx / segLen, dy / segLen
                local rot = useRot and math.atan2(-dirX, dirY) or 0
                local pos = carry
                while pos <= segLen and mIdx < MAX_TRAIL_MARKS do
                    mIdx = mIdx + 1
                    local m = trailMarks[mIdx]
                    local px = x1 + dirX * pos
                    local py = y1 + dirY * pos

                    m.sh:SetTexture(tex)
                    m.sh:SetSize(shSz, shSz)
                    m.sh:SetRotation(rot)
                    m.sh:ClearAllPoints()
                    m.sh:SetPoint("CENTER", overlay, "TOPLEFT", px, py)
                    m.sh:SetVertexColor(0, 0, 0, 0.78)
                    m.sh:Show()

                    m.cr:SetTexture(tex)
                    m.cr:SetSize(sz, sz)
                    m.cr:SetRotation(rot)
                    m.cr:ClearAllPoints()
                    m.cr:SetPoint("CENTER", overlay, "TOPLEFT", px, py)
                    m.cr:SetVertexColor(col[1], col[2], col[3], 0.96)
                    m.cr:Show()

                    pos = pos + spacing
                end
                carry = pos - segLen
            end
            if mIdx >= MAX_TRAIL_MARKS then break end
        end
        for i = mIdx + 1, MAX_TRAIL_MARKS do
            trailMarks[i].sh:Hide()
            trailMarks[i].cr:Hide()
        end
    end
end

function WMT.Draw()
    if not (WorldMapFrame and WorldMapFrame:IsShown()) then return end
    local okOv, isOpenMap, O = EnsureOverlay()
    if not okOv then return end

    if not (WF.db and WF.db.minimapDots) then
        HideAll()
        return
    end

    local shownMapID = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
    local w = overlay:GetWidth() or 0
    local h = overlay:GetHeight() or 0
    if w < 10 or h < 10 then
        HideAll()
        return
    end

    -- TRUE zoom-invariant scale using GetEffectiveScale() relative to UIParent!
    -- Works identically at 1x continent zoom AND 10x close-up OpenMap zoom!
    local uiEff = (UIParent and UIParent:GetEffectiveScale()) or 1
    local ovEff = overlay:GetEffectiveScale() or uiEff
    local relZoom = ovEff / math.max(0.01, uiEff)
    local invScale = math.max(0.05, math.min(2.0, 1 / math.max(0.1, relZoom)))

    local p = WF.Theme.Get()
    local N = WF.Nav
    local t = N and N.target

    -- 0. Draw curved Wayfinder Atlas route trail on the big map!
    DrawWorldTrail(w, h, invScale, isOpenMap, O, shownMapID, p)

    -- 1. Secondary steps (theme-colored circular badges with crisp vector ! / ?)
    local pinIdx = 0
    if WF.Router and WF.Router.steps then
        for i = 1, #WF.Router.steps do
            local st = WF.Router.steps[i]
            local isSameAsTarget = (t and st.questID == t.questID and st.kind == t.kind)
            if st and st.kind ~= "done" and not isSameAsTarget and st.mapID and st.x and st.y and pinIdx < MAX_PINS then
                local cx, cy = ProjectToCanvas(st.mapID, st.x, st.y, w, h, isOpenMap, O, shownMapID)
                if cx and cy then
                    pinIdx = pinIdx + 1
                    local slot = pins[pinIdx]
                    slot.hit._step = st
                    slot.hit:SetScale(invScale)
                    slot.hit:ClearAllPoints()
                    slot.hit:SetPoint("CENTER", overlay, "TOPLEFT", cx / invScale, cy / invScale)

                    if st.kind == "objective" then
                        slot.hit:SetSize(26, 26)
                        slot.ring:SetTexture(CIRCLE_TEX)
                        slot.ring:SetSize(26, 26)
                        slot.ring:SetVertexColor(p.warn[1], p.warn[2], p.warn[3], 0.34)
                        slot.ring:Show()

                        slot.bg:SetTexture(CIRCLE_TEX)
                        slot.bg:SetSize(9, 9)
                        slot.bg:SetVertexColor(p.warn[1], p.warn[2], p.warn[3], 0.92)
                        slot.bg:Show()
                        slot.glyph:Hide()
                    else
                        local c = (st.kind == "turnin") and p.ok or p.accent
                        slot.hit:SetSize(20, 20)
                        slot.ring:SetTexture((st.kind == "turnin") and PIN_TURNIN or PIN_ACCEPT)
                        slot.ring:SetSize(20, 20)
                        slot.ring:SetVertexColor(c[1], c[2], c[3], 0.96)
                        slot.ring:Show()
                        slot.bg:Hide()
                        slot.glyph:Hide()
                    end
                    slot.hit:Show()
                end
            end
        end
    end
    for i = pinIdx + 1, MAX_PINS do
        pins[i].hit._step = nil
        pins[i].hit:Hide()
    end

    -- 2. Primary active target visualization
    local tx, ty = nil, nil
    if t and t.mapID and t.x and t.y then
        tx, ty = ProjectToCanvas(t.mapID, t.x, t.y, w, h, isOpenMap, O, shownMapID)
    end

    if not (tx and ty) then
        areaShadow:Hide()
        areaFill:Hide()
        areaRing:Hide()
        targetBtn._step = nil
        targetBtn:Hide()
        return
    end

    targetBtn._step = t
    targetBtn:SetScale(invScale)
    targetBtn:ClearAllPoints()
    targetBtn:SetPoint("CENTER", overlay, "TOPLEFT", tx / invScale, ty / invScale)

    if t.kind == "objective" then
        local pulse = 0.5 + 0.5 * math.sin((GetTime and GetTime() or 0) * 3.0)
        local zoneSize = 48 * invScale

        areaShadow:SetSize(zoneSize + (5 * invScale), zoneSize + (5 * invScale))
        areaShadow:ClearAllPoints()
        areaShadow:SetPoint("CENTER", overlay, "TOPLEFT", tx, ty)
        areaShadow:SetVertexColor(0.02, 0.03, 0.05, 0.45)
        areaShadow:Show()

        areaFill:SetSize(zoneSize, zoneSize)
        areaFill:ClearAllPoints()
        areaFill:SetPoint("CENTER", overlay, "TOPLEFT", tx, ty)
        areaFill:SetVertexColor(p.accent[1], p.accent[2], p.accent[3], 0.30 + 0.10 * pulse)
        areaFill:Show()

        areaRing:SetSize(zoneSize * 1.12, zoneSize * 1.12)
        areaRing:ClearAllPoints()
        areaRing:SetPoint("CENTER", overlay, "TOPLEFT", tx, ty)
        areaRing:SetVertexColor(p.accent[1], p.accent[2], p.accent[3], 0.90)
        areaRing:Show()

        -- Make the entire translucent objective circle hoverable & clickable above Blizzard/OpenMap 3D waypoint pin!
        targetBtn:SetSize(52, 52)
        targetBtn:SetFrameLevel(math.max((overlay:GetFrameLevel() or 50) + 450, 2650))
        targetRing:SetTexture(CIRCLE_TEX)
        targetRing:SetSize(14, 14)
        targetRing:SetVertexColor(0.02, 0.03, 0.05, 0.85)
        targetRing:Show()

        targetBg:SetTexture(CIRCLE_TEX)
        targetBg:SetSize(9, 9)
        targetBg:SetVertexColor(p.accent[1], p.accent[2], p.accent[3], 1.0)
        targetBg:Show()
        targetGlyph:Hide()
    else
        areaShadow:Hide()
        areaFill:Hide()
        areaRing:Hide()

        local c = (t.kind == "turnin") and p.ok or ((t.kind == "corpse") and p.danger or p.accent)
        local tex = (t.kind == "turnin") and PIN_TURNIN or ((t.kind == "corpse") and PIN_CORPSE or PIN_ACCEPT)

        targetBtn:SetSize(28, 28)
        targetBtn:SetFrameLevel(math.max((overlay:GetFrameLevel() or 50) + 450, 2650))
        targetRing:SetTexture(tex)
        targetRing:SetSize(26, 26)
        targetRing:SetVertexColor(c[1], c[2], c[3], 1.0)
        targetRing:Show()

        targetBg:Hide()
        targetGlyph:Hide()
    end
    targetBtn:Show()
end

local acc = 0
local hoverForced = false
local watcher = CreateFrame("Frame")
watcher:SetScript("OnUpdate", function(_, dt)
    if not (WorldMapFrame and WorldMapFrame:IsShown()) then
        if hoverForced then
            hoverForced = false
            if GameTooltip and GameTooltip:GetOwner() == targetBtn then GameTooltip:Hide() end
        end
        return
    end
    acc = acc + dt
    if acc >= 0.10 then
        acc = 0
        WMT.Draw()
        -- Failsafe: even if Blizzard/OpenMap's 3D UserWaypoint diamond sits on a higher layer
        -- and steals OnEnter, IsMouseOver() still detects the cursor over our active target!
        if targetBtn and targetBtn:IsShown() and targetBtn._step and targetBtn:IsMouseOver() then
            if not GameTooltip:IsShown() or GameTooltip:GetOwner() ~= targetBtn then
                ShowPinTooltip(targetBtn, targetBtn._step)
                hoverForced = true
            end
        elseif hoverForced then
            hoverForced = false
            if GameTooltip and GameTooltip:GetOwner() == targetBtn then
                GameTooltip:Hide()
            end
        end
    end
end)

if WorldMapFrame and WorldMapFrame.HookScript then
    WorldMapFrame:HookScript("OnShow", function()
        currentParent = nil
        C_Timer.After(0.05, function() WMT.Draw() end)
    end)
end

WF.On("NAV_TARGET_CHANGED", function() WMT.Draw() end)
WF.On("ROUTE_UPDATED", function() WMT.Draw() end)
WF.On("THEME_CHANGED", function() WMT.Draw() end)
