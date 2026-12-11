-- =============================================================================
-- Wayfinder // Services, Corpse Run & Smart Alerts
--   1. Corpse Run: auto-detects death/ghost (even on login!) and guides straight
--      back to your corpse using Wayfinder Atlas curves.
--   2. Smart Alerts: low equipment durability (<=25%) & full bags (<=2 free slots)
--      with 1-click routing to the nearest friendly repair/vendor NPC.
--   3. Nearby Services Finder: Repair, Vendor, Inn, Bank, Auction, Flight Master,
--      Class Trainer, and all Profession Trainers (powered by LibForeverData).
-- =============================================================================

local _, WF = ...

local Svc = {}
WF.Services = Svc

Svc.indexReady = false
Svc.byKind     = {} -- [kind] = { { id, name, mapID, x, y, instID, wx, wy }, ... }
Svc.trainReminderLevel = nil

-- Faction template classification (Classic / WoW Forever standard)
local ALLIANCE_FACTIONS = {
    [11]=true, [12]=true, [55]=true, [57]=true, [79]=true, [80]=true,
    [122]=true, [124]=true, [147]=true, [1575]=true, [1629]=true, [1715]=true,
}
local HORDE_FACTIONS = {
    [29]=true, [68]=true, [71]=true, [85]=true, [104]=true, [105]=true,
    [125]=true, [126]=true, [875]=true, [1576]=true, [1602]=true,
}

local function IsFriendlyNpc(npc, isHorde)
    local ft = npc.factionTemplate
    if not ft then return true end
    if isHorde then
        if ALLIANCE_FACTIONS[ft] then return false end
    else
        if HORDE_FACTIONS[ft] then return false end
    end
    return true
end

local CLASS_TRAINER_SUB = {
    WARRIOR = "warrior trainer",
    PALADIN = "paladin trainer",
    HUNTER  = "hunter trainer",
    ROGUE   = "rogue trainer",
    PRIEST  = "priest trainer",
    SHAMAN  = "shaman trainer",
    MAGE    = "mage trainer",
    WARLOCK = "warlock trainer",
    DRUID   = "druid trainer",
}

-- Classify an NPC's subName into service categories
local function ClassifyNpc(npc, isHorde, playerClassSub)
    local sub = npc.subName
    if type(sub) ~= "string" or sub == "" then return nil end
    local s = sub:lower()

    if s:find("auctioneer", 1, true) then return "auction" end
    if s:find("banker", 1, true) then return "bank" end
    if s:find("innkeeper", 1, true) then return "inn" end

    if s:find("flight master", 1, true)
       or (not isHorde and (s:find("gryphon master", 1, true) or s:find("hippogryph master", 1, true)))
       or (isHorde and (s:find("wind rider master", 1, true) or s:find("bat handler", 1, true))) then
        return "flight"
    end

    if playerClassSub and s:find(playerClassSub, 1, true) then return "class" end

    if s:find("blacksmithing trainer", 1, true) or s:find("blacksmithing", 1, true) and s:find("trainer", 1, true) then return "blacksmithing" end
    if s:find("tailoring", 1, true) and s:find("trainer", 1, true) then return "tailoring" end
    if s:find("alchemy", 1, true) and s:find("trainer", 1, true) then return "alchemy" end
    if s:find("enchanting", 1, true) and s:find("trainer", 1, true) then return "enchanting" end
    if s:find("engineering", 1, true) and s:find("trainer", 1, true) then return "engineering" end
    if s:find("leatherworking", 1, true) and s:find("trainer", 1, true) then return "leatherworking" end
    if s:find("mining", 1, true) and s:find("trainer", 1, true) then return "mining" end
    if s:find("herbalism", 1, true) and s:find("trainer", 1, true) then return "herbalism" end
    if s:find("skinning", 1, true) and s:find("trainer", 1, true) then return "skinning" end
    if s:find("first aid", 1, true) and s:find("trainer", 1, true) then return "firstaid" end
    if s:find("cooking", 1, true) and s:find("trainer", 1, true) then return "cooking" end
    if s:find("fishing", 1, true) and s:find("trainer", 1, true) then return "fishing" end

    if s:find("armorer", 1, true) or s:find("weaponsmith", 1, true) or s:find("blacksmith", 1, true)
       or s:find("armor", 1, true) and s:find("merchant", 1, true) then
        return "repair"
    end
    if s:find("general goods", 1, true) or s:find("trade supplies", 1, true)
       or s:find("merchant", 1, true) or s:find("food & drink", 1, true) then
        return "vendor"
    end
    return nil
end

function Svc.EnsureIndex()
    if Svc.indexReady then return end
    if not WF.Data.IsAvailable() then return end

    local fac = (UnitFactionGroup and UnitFactionGroup("player")) or "Alliance"
    local isHorde = (fac == "Horde")
    local _, pClass = UnitClass("player")
    local classSub = pClass and CLASS_TRAINER_SUB[pClass] or nil

    local ids = _G.LibForeverData.Ids("npc") or {}
    for i = 1, #ids do
        local npc = WF.Data.GetNPC(ids[i])
        if npc and npc.subName and npc.subName ~= "" and IsFriendlyNpc(npc, isHorde) and type(npc.spawns) == "table" then
            local kind = ClassifyNpc(npc, isHorde, classSub)
            if kind then
                for mapID, coords in pairs(npc.spawns) do
                    if not WF.Data.EXCLUDED_MAPS[mapID] and type(coords) == "table" and #coords >= 2 then
                        local list = Svc.byKind[kind]
                        if not list then list = {}; Svc.byKind[kind] = list end
                        list[#list + 1] = {
                            id      = npc.id,
                            name    = npc.name,
                            subName = npc.subName,
                            mapID   = mapID,
                            x       = coords[1],
                            y       = coords[2],
                        }
                        break
                    end
                end
            end
        end
    end
    Svc.indexReady = true
end

-- Find nearest service NPC of `kind` on player's current continent
function Svc.FindNearest(kind)
    Svc.EnsureIndex()
    local list = Svc.byKind[kind]
    if not list or #list == 0 then return nil end

    local pInst, pwx, pwy, pMap = WF.Nav.GetPlayerWorldPos()
    local best, bestDist = nil, 1e12

    for _, entry in ipairs(list) do
        local inst, wx, wy = WF.Nav.MapToWorld(entry.mapID, entry.x, entry.y)
        if inst and wx and wy and (not pInst or inst == pInst) then
            local d = pwx and math.sqrt((wx - pwx) ^ 2 + (wy - pwy) ^ 2) or 99999
            if d < bestDist then
                bestDist = d
                best = entry
            end
        end
    end
    return best, bestDist
end

function Svc.Go(kind, label)
    local npc, dist = Svc.FindNearest(kind)
    if not npc then
        WF.Print(WF.L("No nearby service found on this continent.", "No se encontró ese servicio en este continente."))
        return false
    end

    local title = (label or kind) .. " — " .. (npc.name or "")
    local step = {
        kind      = "service",
        service   = kind,
        title     = title,
        npcName   = npc.name,
        npcId     = npc.id,
        mapID     = npc.mapID,
        x         = npc.x,
        y         = npc.y,
    }
    WF.Nav.SetManualTarget(step)
    if WF.GuideFrame then WF.GuideFrame.Refresh() end
    WF.Print(string.format(
        WF.L("Guiding to |cFFFFFFFF%s|r (%s, %d yd)", "Llevándote a |cFFFFFFFF%s|r (%s, %d yd)"),
        npc.name or "", WF.Data.GetMapName(npc.mapID), math.floor((dist or 0) + 0.5)
    ))
    return true
end

-- =============================================================================
-- 1. Corpse Run Detection (works even if you log in already dead/ghost!)
-- =============================================================================
function Svc.GetCorpseTarget()
    if not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then
        return nil
    end
    if not (C_DeathInfo and C_DeathInfo.GetCorpseMapPosition) then
        return nil
    end

    -- Check player's current map first, then active guide map, then parent continent
    local pMap = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local tryMaps = {}
    if pMap then tryMaps[#tryMaps + 1] = pMap end
    if WF.Router and WF.Router.activeMapID and WF.Router.activeMapID ~= pMap then
        tryMaps[#tryMaps + 1] = WF.Router.activeMapID
    end

    for _, mId in ipairs(tryMaps) do
        local ok, pos = pcall(C_DeathInfo.GetCorpseMapPosition, mId)
        if ok and pos then
            local x, y = pos:GetXY()
            if x and y and not WF.IsSecret(x) and not WF.IsSecret(y) and (x > 0 or y > 0) then
                return {
                    kind    = "corpse",
                    title   = WF.L("Recover Your Corpse", "Recupera tu Cadáver"),
                    npcName = WF.Data.GetMapName(mId),
                    mapID   = mId,
                    x       = x * 100,
                    y       = y * 100,
                }
            end
        end
    end
    return nil
end

-- =============================================================================
-- 2. Smart Alerts: Equipment Durability (<=25%) & Full Bags (<=2 free slots)
-- =============================================================================
function Svc.GetLowestDurability()
    if not GetInventoryItemDurability then return 100 end
    local lowest = 100
    for slot = 1, 18 do
        local cur, max = GetInventoryItemDurability(slot)
        if cur and max and max > 0 then
            local pct = math.floor((cur / max) * 100 + 0.5)
            if pct < lowest then lowest = pct end
        end
    end
    return lowest
end

function Svc.GetFreeBagSlots()
    local free = 0
    for bag = 0, 4 do
        local n = nil
        if C_Container and C_Container.GetContainerNumFreeSlots then
            n = C_Container.GetContainerNumFreeSlots(bag)
        elseif GetContainerNumFreeSlots then
            n = GetContainerNumFreeSlots(bag)
        end
        if type(n) == "number" then free = free + n end
    end
    return free
end

function Svc.GetAlert()
    local dur = Svc.GetLowestDurability()
    if dur <= 25 then
        return {
            kind    = "repair",
            text    = string.format(WF.L("REPAIR NEEDED (%d%%) • Click to go", "REPARAR EQUIPO (%d%%) • Clic para ir"), dur),
            service = "repair",
            label   = WF.L("Repair", "Reparar"),
        }
    end
    local free = Svc.GetFreeBagSlots()
    if free <= 2 then
        return {
            kind    = "bags",
            text    = string.format(WF.L("BAGS FULL (%d free) • Click to sell", "BOLSAS LLENAS (%d libres) • Clic vender"), free),
            service = "vendor",
            label   = WF.L("Vendor", "Vendedor"),
        }
    end
    if Svc.trainReminderLevel then
        return {
            kind    = "train",
            text    = string.format(WF.L("NEW SPELLS (Lv %d) • Click for Trainer", "NUEVAS HABILIDADES (Nv %d) • Maestro"), Svc.trainReminderLevel),
            service = "class",
            label   = WF.L("Class Trainer", "Maestro Clase"),
        }
    end
    return nil
end

-- =============================================================================
-- 3. Auto-Repair, Auto-Sell Grey Junk & Auto-Return to Guide on Service Done
-- =============================================================================
local function FormatCopper(copper)
    copper = tonumber(copper) or 0
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    if g > 0 then
        return string.format("|cFFFFD700%dg|r |cFFC7C7CF%ds|r |cFFEDA55F%dc|r", g, s, c)
    elseif s > 0 then
        return string.format("|cFFC7C7CF%ds|r |cFFEDA55F%dc|r", s, c)
    else
        return string.format("|cFFEDA55F%dc|r", c)
    end
end

local function AutoRepairAndSell()
    if IsShiftKeyDown and IsShiftKeyDown() then return end

    -- 1. Auto-repair if merchant can repair and we have enough money
    if CanMerchantRepair and CanMerchantRepair() and GetRepairAllCost then
        local cost, canRepair = GetRepairAllCost()
        if canRepair and cost and cost > 0 then
            local money = GetMoney and GetMoney() or 0
            if money >= cost and RepairAllItems then
                RepairAllItems()
                WF.Print(WF.L("Gear repaired for ", "Equipo reparado por ") .. FormatCopper(cost))
            end
        end
    end

    -- 2. Auto-sell grey junk items (quality == 0)
    local soldCopper = 0
    local soldCount = 0
    for bag = 0, 4 do
        local numSlots = (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(bag))
            or (GetContainerNumSlots and GetContainerNumSlots(bag)) or 0
        for slot = 1, numSlots do
            local info = C_Container and C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and info.quality == 0 and not info.isLocked then
                local sellPrice = (C_Item and C_Item.GetItemInfo and select(11, C_Item.GetItemInfo(info.itemID)))
                    or (GetItemInfo and select(11, GetItemInfo(info.itemID))) or 0
                if sellPrice and sellPrice > 0 then
                    if C_Container.UseContainerItem then
                        pcall(C_Container.UseContainerItem, bag, slot)
                    elseif UseContainerItem then
                        pcall(UseContainerItem, bag, slot)
                    end
                    soldCopper = soldCopper + sellPrice * (info.stackCount or 1)
                    soldCount = soldCount + 1
                end
            end
        end
    end
    if soldCount > 0 then
        WF.Print(string.format(
            WF.L("Sold %d grey items for %s", "Vendidos %d objetos grises por %s"),
            soldCount, FormatCopper(soldCopper)
        ))
    end
end

local function ReturnToGuideIfService(matchFn)
    local mt = WF.Nav and WF.Nav.manualTarget
    if not (mt and mt.kind == "service" and mt.service) then return end
    if matchFn(mt.service) then
        WF.Nav.ClearManualTarget()
        if WF.GuideFrame then WF.GuideFrame.Refresh() end
        if WF.RadarFrame and _G.WayfinderRadarFrame and _G.WayfinderRadarFrame:IsShown() then
            WF.RadarFrame.Refresh()
        end
        WF.Print(WF.L("Service complete — returning to your guide.", "Servicio completado — volviendo a tu guía."))
    end
end

-- React to death, resurrection, durability, bags & service completion immediately
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_DEAD")
ev:RegisterEvent("PLAYER_ALIVE")
ev:RegisterEvent("PLAYER_UNGHOST")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("UPDATE_INVENTORY_DURABILITY")
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:RegisterEvent("MERCHANT_SHOW")
ev:RegisterEvent("MERCHANT_CLOSED")
ev:RegisterEvent("BANKFRAME_CLOSED")
ev:RegisterEvent("AUCTION_HOUSE_CLOSED")
ev:RegisterEvent("TRAINER_CLOSED")
ev:RegisterEvent("TAXIMAP_CLOSED")
ev:RegisterEvent("GOSSIP_CLOSED")
ev:RegisterEvent("PLAYER_LEVEL_UP")

ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_LEVEL_UP" then
        local newLvl = tonumber(arg1) or UnitLevel("player") or 0
        if newLvl > 0 and (newLvl % 2 == 0) then
            Svc.trainReminderLevel = newLvl
            if WF.GuideFrame then WF.GuideFrame.Refresh() end
        end
    elseif event == "MERCHANT_SHOW" then
        AutoRepairAndSell()
    elseif event == "MERCHANT_CLOSED" then
        ReturnToGuideIfService(function(s) return s == "repair" or s == "vendor" end)
    elseif event == "BANKFRAME_CLOSED" then
        ReturnToGuideIfService(function(s) return s == "bank" end)
    elseif event == "AUCTION_HOUSE_CLOSED" then
        ReturnToGuideIfService(function(s) return s == "auction" end)
    elseif event == "TRAINER_CLOSED" then
        Svc.trainReminderLevel = nil
        ReturnToGuideIfService(function(s)
            return s == "class" or s == "blacksmithing" or s == "tailoring" or s == "alchemy"
                or s == "enchanting" or s == "engineering" or s == "leatherworking"
                or s == "mining" or s == "herbalism" or s == "skinning"
                or s == "firstaid" or s == "cooking" or s == "fishing"
        end)
    elseif event == "TAXIMAP_CLOSED" then
        ReturnToGuideIfService(function(s) return s == "flight" end)
    elseif event == "GOSSIP_CLOSED" then
        ReturnToGuideIfService(function(s) return s == "inn" end)
    elseif event == "PLAYER_DEAD" or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" or event == "PLAYER_ENTERING_WORLD" then
        C_Timer.After(0.4, function()
            if WF.Nav then WF.Nav.ResolveTarget() end
            if WF.GuideFrame then WF.GuideFrame.Refresh() end
        end)
    else
        if WF.GuideFrame then WF.GuideFrame.Refresh() end
    end
end)
