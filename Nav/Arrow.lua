-- =============================================================================
-- Wayfinder // Custom Tactical Arrow
-- Ultra-clean vector-style rotating arrow with live distance, ETA, arrival pulse,
-- and theme-synced colors. Zero external heavy sprite sheets!
-- =============================================================================

local _, WF = ...

local Arrow = {}
WF.Arrow = Arrow

local f = CreateFrame("Frame", "WayfinderArrowFrame", UIParent)
f:SetSize(74, 86)
f:SetPoint("TOP", UIParent, "TOP", 0, -130)
f:SetFrameStrata("MEDIUM")
f:SetClampedToScreen(true)
f:SetMovable(true)
f:EnableMouse(true)
f:RegisterForDrag("LeftButton")
f:Hide()

f:SetScript("OnDragStart", function(self)
    if WF.db and WF.db.arrowLocked then return end
    self:StartMoving()
end)
f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if WF.db then
        local pt, _, relPt, x, y = self:GetPoint()
        WF.db.arrowPos = { pt = pt, relPt = relPt, x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
    end
end)

-- Subtle HD 256x256 circular compass ring behind arrow
local ring = f:CreateTexture(nil, "BACKGROUND")
ring:SetSize(52, 52)
ring:SetPoint("TOP", f, "TOP", 0, -2)
ring:SetTexture("Interface\\AddOns\\Wayfinder\\Media\\arrow_ring_hd.png")
ring:SetVertexColor(0.85, 0.88, 0.94, 0.32)

-- Rotating 256x256 HD faceted spearhead pointer (razor-sharp up to 200% scale!)
local ptr = f:CreateTexture(nil, "ARTWORK")
ptr:SetSize(44, 44)
ptr:SetPoint("CENTER", ring, "CENTER", 0, 0)
ptr:SetTexture("Interface\\AddOns\\Wayfinder\\Media\\arrow_hd.png")

-- Arrival checkmark/glow ring
local arriveGlow = f:CreateTexture(nil, "OVERLAY")
arriveGlow:SetSize(34, 34)
arriveGlow:SetPoint("CENTER", ring, "CENTER", 0, 0)
arriveGlow:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
arriveGlow:SetVertexColor(0.30, 0.90, 0.55, 0.0)
arriveGlow:Hide()

local distText = f:CreateFontString(nil, "OVERLAY")
distText:SetFont(_G.STANDARD_TEXT_FONT or "Fonts\\ARIALN.TTF", 13, "OUTLINE")
distText:SetPoint("TOP", ring, "BOTTOM", 0, -2)
distText:SetShadowColor(0, 0, 0, 1)
distText:SetShadowOffset(1, -1)

local labelText = f:CreateFontString(nil, "OVERLAY")
labelText:SetFont(_G.STANDARD_TEXT_FONT or "Fonts\\ARIALN.TTF", 11, "OUTLINE")
labelText:SetPoint("TOP", distText, "BOTTOM", 0, -1)
labelText:SetWidth(190)
labelText:SetJustifyH("CENTER")
labelText:SetWordWrap(false)
labelText:SetShadowColor(0, 0, 0, 1)
labelText:SetShadowOffset(1, -1)

f:SetScript("OnEnter", function(self)
    local t = WF.Nav and WF.Nav.target
    if not t then return end
    local p = WF.Theme.Get()
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(t.title or "", p.accent[1], p.accent[2], p.accent[3])
    if t.npcName then
        GameTooltip:AddLine("NPC: " .. t.npcName, 0.9, 0.9, 0.9)
    end
    GameTooltip:AddLine(WF.L("Drag to move arrow", "Arrastra para mover la flecha"), 0.65, 0.68, 0.74)
    GameTooltip:Show()
end)
f:SetScript("OnLeave", function() GameTooltip:Hide() end)

local pulseT = 0
local arrowAcc = 0
local lastLabel, lastDistStr = nil, nil

f:SetScript("OnUpdate", function(_, dt)
    arrowAcc = arrowAcc + dt
    if arrowAcc < 0.05 then return end -- crisp 20 Hz, zero per-frame string churn!
    local stepDt = arrowAcc
    arrowAcc = 0

    if not (WF.db and WF.db.customArrow) then
        f:Hide()
        return
    end
    local N = WF.Nav
    local t = N and N.target
    if not t then
        f:Hide()
        return
    end

    local p = WF.Theme.Get()
    local curLbl = t.title or ""
    if curLbl ~= lastLabel then
        lastLabel = curLbl
        labelText:SetText(curLbl)
        labelText:SetTextColor(p.text[1], p.text[2], p.text[3])
    end

    if not N.distance then
        ptr:SetRotation(0)
        ptr:SetVertexColor(p.textDim[1], p.textDim[2], p.textDim[3], 0.65)
        local zName = WF.Data.GetMapName(t.mapID)
        if zName ~= lastDistStr then
            lastDistStr = zName
            distText:SetText(zName)
            distText:SetTextColor(p.textDim[1], p.textDim[2], p.textDim[3])
        end
        arriveGlow:Hide()
        return
    end

    if N.arrived then
        pulseT = pulseT + stepDt * 4
        local a = 0.25 + 0.20 * math.sin(pulseT)
        arriveGlow:SetVertexColor(p.ok[1], p.ok[2], p.ok[3], a)
        arriveGlow:Show()
        ptr:SetVertexColor(p.ok[1], p.ok[2], p.ok[3], 1.0)
        local arrStr = WF.L("Arrived", "Llegaste")
        if arrStr ~= lastDistStr then
            lastDistStr = arrStr
            distText:SetText(arrStr)
            distText:SetTextColor(p.ok[1], p.ok[2], p.ok[3])
        end
    else
        arriveGlow:Hide()
        ptr:SetRotation(N.angle or 0)
        if N.distance <= 45 then
            ptr:SetVertexColor(p.ok[1], p.ok[2], p.ok[3], 1.0)
            distText:SetTextColor(p.ok[1], p.ok[2], p.ok[3])
        else
            ptr:SetVertexColor(p.accent[1], p.accent[2], p.accent[3], 1.0)
            distText:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
        end

        local distYd = math.floor(N.distance + 0.5)
        local speed = GetUnitSpeed and GetUnitSpeed("player") or 0
        local etaStr = ""
        if speed and not WF.IsSecret(speed) and type(speed) == "number" and speed > 1 and distYd > 25 then
            local secs = math.floor((distYd / speed) + 0.5)
            if secs < 60 then
                etaStr = string.format("  |cFF9AA0AA(%ds)|r", secs)
            else
                etaStr = string.format("  |cFF9AA0AA(%dm%02ds)|r", math.floor(secs / 60), secs % 60)
            end
        end
        local dStr = distYd .. " yd" .. etaStr
        if dStr ~= lastDistStr then
            lastDistStr = dStr
            distText:SetText(dStr)
        end
    end
end)

function Arrow.ApplyScale()
    local sc = (WF.db and tonumber(WF.db.arrowScale)) or 1.25
    sc = math.max(0.60, math.min(2.00, sc))
    f:SetScale(sc)
end

function Arrow.RefreshVisibility()
    Arrow.ApplyScale()
    if WF.db and WF.db.customArrow and WF.Nav and WF.Nav.target then
        f:Show()
    else
        f:Hide()
    end
end

function Arrow.ResetPosition()
    f:ClearAllPoints()
    f:SetPoint("TOP", UIParent, "TOP", 0, -130)
    if WF.db then WF.db.arrowPos = nil end
end

WF.On("DB_READY", function()
    if WF.db and WF.db.arrowPos then
        local ap = WF.db.arrowPos
        f:ClearAllPoints()
        f:SetPoint(ap.pt or "TOP", UIParent, ap.relPt or "TOP", ap.x or 0, ap.y or -130)
    end
    Arrow.RefreshVisibility()
end)

WF.On("NAV_TARGET_CHANGED", function()
    Arrow.RefreshVisibility()
end)
