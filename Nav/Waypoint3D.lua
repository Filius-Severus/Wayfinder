-- =============================================================================
-- Wayfinder // Waypoint3D
-- Blizzard Native 3D In-World Pin Bridge (C_Map.SetUserWaypoint + C_SuperTrack)
-- Locks SuperTrackedFrame alpha at 100% so the 3D beacon never fades out.
-- =============================================================================

local _, WF = ...

local WP3D = {}
WF.Waypoint3D = WP3D

local lastSig = nil
local pendingCVar = nil

local function EnsureAlphaHook()
    local st = _G.SuperTrackedFrame
    if not st or st._wfAlphaHooked then return end
    st._wfAlphaHooked = true
    local function KeepSolid(self)
        if self._wfSettingAlpha then return end
        if WF.db and WF.db.nav3D then
            local hasPos = C_Navigation and C_Navigation.HasValidScreenPosition and C_Navigation.HasValidScreenPosition()
            local tracking = C_SuperTrack and C_SuperTrack.IsSuperTrackingAnything and C_SuperTrack.IsSuperTrackingAnything()
            if hasPos and tracking and self:GetAlpha() < 0.99 then
                self._wfSettingAlpha = true
                self:SetAlpha(1)
                self._wfSettingAlpha = false
            end
        end
    end
    if st.UpdateAlpha then hooksecurefunc(st, "UpdateAlpha", KeepSolid) end
    hooksecurefunc(st, "SetAlpha", KeepSolid)
end

local function ApplyCVar(enabled)
    if InCombatLockdown and InCombatLockdown() then
        pendingCVar = enabled and true or false
        return
    end
    pendingCVar = nil
    local val = enabled and "1" or "0"
    if C_CVar and C_CVar.SetCVar then
        pcall(C_CVar.SetCVar, "showInGameNavigation", val)
    elseif SetCVar then
        pcall(SetCVar, "showInGameNavigation", val)
    end
    if ConsoleExec then
        pcall(ConsoleExec, "showInGameNavigation " .. val)
    end
    EnsureAlphaHook()
end

function WP3D.Clear()
    lastSig = nil
    if C_Map and C_Map.ClearUserWaypoint and C_Map.HasUserWaypoint and C_Map.HasUserWaypoint() then
        pcall(C_Map.ClearUserWaypoint)
    end
end

function WP3D.Sync(force)
    if not (WF.db and WF.db.nav3D) then
        WP3D.Clear()
        return
    end
    local t = WF.Nav and WF.Nav.target
    if not (t and t.mapID and t.x and t.y) then
        return
    end

    local x = math.max(0.001, math.min(0.999, t.x / 100))
    local y = math.max(0.001, math.min(0.999, t.y / 100))
    local sig = string.format("%d:%.3f:%.3f", t.mapID, x, y)

    local hasWp = C_Map and C_Map.HasUserWaypoint and C_Map.HasUserWaypoint()
    local isTracking = C_SuperTrack and C_SuperTrack.IsSuperTrackingUserWaypoint and C_SuperTrack.IsSuperTrackingUserWaypoint()

    if force or sig ~= lastSig or not hasWp or not isTracking then
        if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
            local canSet = (not C_Map.CanSetUserWaypointOnMap) or C_Map.CanSetUserWaypointOnMap(t.mapID)
            if canSet then
                lastSig = sig
                local pt = UiMapPoint.CreateFromCoordinates(t.mapID, x, y)
                pcall(C_Map.SetUserWaypoint, pt)
                if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                    pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
                end
            end
        end
    end
end

function WP3D.Apply()
    local on = WF.db and WF.db.nav3D == true
    ApplyCVar(on)
    if on then
        WP3D.Sync(true)
    else
        WP3D.Clear()
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:RegisterEvent("QUEST_TURNED_IN")
ev:RegisterEvent("QUEST_ACCEPTED")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if pendingCVar ~= nil then
            ApplyCVar(pendingCVar)
        end
    else
        if WF.db and WF.db.nav3D then
            C_Timer.After(0.35, function() WP3D.Sync(false) end)
        end
    end
end)

WF.On("NAV_TARGET_CHANGED", function()
    WP3D.Sync(true)
end)

WF.On("WORLD_ENTER", function()
    C_Timer.After(1.2, function()
        WP3D.Apply()
    end)
end)
