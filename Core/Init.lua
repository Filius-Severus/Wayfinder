-- =============================================================================
-- Wayfinder // Core Init, Defaults, Locale & Slash Commands
-- 100% Standalone In-Site Leveling Guide for World of Warcraft: Forever
-- =============================================================================

local ADDON_NAME, WF = ...
_G.Wayfinder = WF

WF.Name    = ADDON_NAME
WF.Version = "1.0.0-beta"

local locale = (GetLocale and GetLocale()) or "enUS"
WF.IsSpanish = (locale == "esES" or locale == "esMX")

function WF.L(en, es)
    if WF.IsSpanish and es then return es end
    return en
end

function WF.IsSecret(v)
    if _G.issecretvalue and _G.issecretvalue(v) then return true end
    if _G.canaccessvalue and not _G.canaccessvalue(v) then return true end
    return false
end

-- 53-bit safe bitmask check (handles Forever race masks > 2^32 cleanly in Lua 5.1)
function WF.HasBit(mask, bitIndex1Based)
    if not mask or mask == 0 then return true end
    if not bitIndex1Based or bitIndex1Based < 1 then return true end
    local pow = 2 ^ (bitIndex1Based - 1)
    return (math.floor(mask / pow) % 2) == 1
end

local DEFAULTS = {
    -- Quest Filters
    mode             = "normal",   -- "normal" | "orange" | "all"
    elites           = false,
    safeMobs         = true,
    sameContFirst    = true,
    autoOpenZone     = false,
    -- Navigation & HUD
    nav3D            = true,       -- Blizzard native 3D UserWaypoint
    customArrow      = true,       -- Wayfinder tactical arrow
    minimapDots      = true,       -- Animated minimap route trail
    trailStyle       = "chevron",  -- "chevron" | "ribbon" | "diamond" | "dash"
    autoAimHere      = true,       -- Auto-point to nearby "While you're here" turn-ins/accepts
    hideBlizzTracker = false,      -- Hide Blizzard Objective Tracker cleanly
    autoQuest        = true,       -- Auto-accept / auto-turn-in (hold Shift to pause)
    hereRadius       = 260,        -- 60..500 yd
    -- Appearance
    theme            = "nebula",
    bgOpacity        = 0.94,
    guideLocked      = false,
    guideShown       = true,
    guideExpanded    = false,      -- Tactical HUD drawer collapsed by default
    arrowLocked      = false,
    arrowScale       = 1.25,       -- Custom Arrow scale (0.60 .. 2.00)
    minimapAngle     = 215,
    hideMinimap      = false,
}

local CHAR_DEFAULTS = {
    activeMapID   = nil,
    skippedQuests = {},
}

function WF.InitDB()
    if type(WayfinderDB) ~= "table" then WayfinderDB = {} end
    for k, v in pairs(DEFAULTS) do
        if WayfinderDB[k] == nil then WayfinderDB[k] = v end
    end
    if type(WayfinderCharDB) ~= "table" then WayfinderCharDB = {} end
    for k, v in pairs(CHAR_DEFAULTS) do
        if WayfinderCharDB[k] == nil then
            WayfinderCharDB[k] = (type(v) == "table") and {} or v
        end
    end
    WF.db   = WayfinderDB
    WF.char = WayfinderCharDB
end

local listeners = {}
function WF.On(event, fn)
    if not listeners[event] then listeners[event] = {} end
    listeners[event][#listeners[event] + 1] = fn
end

function WF.Emit(event, ...)
    local list = listeners[event]
    if not list then return end
    for i = 1, #list do
        local ok, err = pcall(list[i], ...)
        if not ok and WF.db and WF.db.debug then
            print("|cFFFF5555[Wayfinder Error]|r " .. tostring(event) .. ": " .. tostring(err))
        end
    end
end

function WF.Print(msg)
    print("|cFFE0B450[Wayfinder]|r " .. tostring(msg))
end

-- Live diagnostic ring-buffer persisted to SavedVariables (Wayfinder.lua)
function WF.Log(tag, msg)
    if not WF.db then return end
    if type(WF.db._log) ~= "table" then WF.db._log = {} end
    local log = WF.db._log
    local stamp = date and date("%H:%M:%S") or "00:00:00"
    log[#log + 1] = string.format("[%s] %s: %s", stamp, tostring(tag), tostring(msg))
    while #log > 60 do
        table.remove(log, 1)
    end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
boot:RegisterEvent("PLAYER_ENTERING_WORLD")
boot:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        WF.InitDB()
        WF.Emit("DB_READY")
    elseif event == "PLAYER_LOGIN" then
        WF.InitDB()
        WF.Emit("PLAYER_READY")
    elseif event == "PLAYER_ENTERING_WORLD" then
        WF.Emit("WORLD_ENTER")
    end
end)

SLASH_WAYFINDER1 = "/wf"
SLASH_WAYFINDER2 = "/wayfinder"
SlashCmdList["WAYFINDER"] = function(msg)
    local cmd = strtrim((msg or ""):lower())
    if cmd == "guide" or cmd == "g" then
        if WF.GuideFrame then WF.GuideFrame.Toggle() end
    elseif cmd == "minimap" or cmd == "mm" then
        if WF.db then
            WF.db.hideMinimap = not WF.db.hideMinimap
            if _G.WayfinderMinimapButton then
                _G.WayfinderMinimapButton:SetShown(not WF.db.hideMinimap)
            end
            WF.Print(WF.db.hideMinimap
                and WF.L("Minimap button hidden (/wf minimap to show).", "Botón de minimapa oculto (/wf minimap para mostrar).")
                or  WF.L("Minimap button shown.", "Botón de minimapa visible."))
        end
    elseif cmd == "reset" then
        if WF.GuideFrame then WF.GuideFrame.ResetPosition() end
        if WF.RadarFrame then WF.RadarFrame.ResetPosition() end
        if WF.Arrow then WF.Arrow.ResetPosition() end
        WF.Print(WF.L("Window positions reset.", "Posiciones de ventanas restablecidas."))
    elseif cmd == "atlas" then
        local A = WF.Atlas
        local N = WF.Nav
        local pInst, pwx, pwy = N and N.GetPlayerWorldPos()
        local gx, gy = (A and pwx and pwy) and A.WorldToCell(pwx, pwy)
        local cell = (A and pInst and gx and gy) and A.GetCell(pInst, gx, gy) or nil
        local pts = N and N.polyline and #N.polyline or 0
        WF.Print(string.format(
            "Atlas tiles: %d | inst=%s | cell=%s (%s,%s) | curve pts=%d",
            A and A.tileCount or 0, tostring(pInst), tostring(cell), tostring(gx), tostring(gy), pts
        ))
    elseif cmd == "debug" then
        WF.db.debug = not WF.db.debug
        WF.Print("Debug: " .. tostring(WF.db.debug))
    elseif cmd == "help" then
        WF.Print(WF.L(
            "Commands: /wf (Map Radar), /wf guide (toggle HUD), /wf reset (reset positions)",
            "Comandos: /wf (Radar de Mapas), /wf guide (mostrar/ocultar HUD), /wf reset (restablecer posiciones)"
        ))
    else
        if WF.RadarFrame then WF.RadarFrame.Toggle() end
    end
end
