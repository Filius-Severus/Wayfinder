-- =============================================================================
-- Wayfinder // DataBridge
-- Decoupled data abstraction layer:
--   Layer 1: Pluggable Forever quest database (currently LibForeverData;
--            swappable later for a standalone commercial DB with zero engine changes)
--   Layer 2: Live WoW Forever 16001 client API fallback (auto-discovers newly
--            patched Blizzard quests in the player's log even if absent from DB)
-- =============================================================================

local _, WF = ...

local DB = {}
WF.Data = DB

-- Static continent mapping + dynamic C_Map parent chain (supports custom Forever zones!)
local STATIC_CONTINENT = {
    -- Eastern Kingdoms (1415)
    [1415] = "EK",
    [1416] = "EK", [1417] = "EK", [1418] = "EK", [1419] = "EK", [1420] = "EK",
    [1421] = "EK", [1422] = "EK", [1423] = "EK", [1424] = "EK", [1425] = "EK",
    [1426] = "EK", [1427] = "EK", [1428] = "EK", [1429] = "EK", [1430] = "EK",
    [1431] = "EK", [1432] = "EK", [1433] = "EK", [1434] = "EK", [1435] = "EK",
    [1436] = "EK", [1437] = "EK", [1453] = "EK", [1455] = "EK", [1458] = "EK",
    [2548] = "EK",
    -- Kalimdor (1414)
    [1414] = "KAL",
    [1411] = "KAL", [1412] = "KAL", [1413] = "KAL", [1438] = "KAL", [1439] = "KAL",
    [1440] = "KAL", [1441] = "KAL", [1442] = "KAL", [1443] = "KAL", [1444] = "KAL",
    [1445] = "KAL", [1446] = "KAL", [1447] = "KAL", [1448] = "KAL", [1449] = "KAL",
    [1450] = "KAL", [1451] = "KAL", [1452] = "KAL", [1454] = "KAL", [1456] = "KAL",
    [1457] = "KAL", [2482] = "KAL", [2652] = "KAL",
}

-- Capital cities excluded as standalone leveling zones (breadcrumbs)
DB.CITY_MAPS = {
    [1453] = true, -- Stormwind City
    [1454] = true, -- Orgrimmar
    [1455] = true, -- Ironforge
    [1456] = true, -- Thunder Bluff
    [1457] = true, -- Darnassus
    [1458] = true, -- Undercity
}

-- Continent-level or battleground maps excluded from leveling zones
DB.EXCLUDED_MAPS = {
    [1414] = true, [1415] = true, [1463] = true, [1464] = true,
    [1459] = true, [1460] = true, [1461] = true,
}

-- Quest types to exclude from solo open-world leveling by default
-- 0=Normal, 1=Group, 21=Life, 41=PvP, 62=Raid, 81=Dungeon, 82=WorldEvent, 83=Legendary
DB.EXCLUDED_QUEST_TYPES = {
    [41] = true, -- PvP
    [62] = true, -- Raid
    [81] = true, -- Dungeon
    [82] = true, -- World Event
}

local continentCache = {}
local mapNameCache = {}

function DB.IsAvailable()
    return type(_G.LibForeverData) == "table" and type(_G.LibForeverData.Ids) == "function"
end

function DB.GetProviderName()
    if DB.IsAvailable() then
        return "LibForeverData " .. tostring(_G.LibForeverData.version or "")
    end
    return "WoW Live API"
end

function DB.GetMapName(mapID)
    if not mapID then return WF.L("Unknown Zone", "Zona desconocida") end
    if mapNameCache[mapID] then return mapNameCache[mapID] end
    if C_Map and C_Map.GetMapInfo then
        local ok, info = pcall(C_Map.GetMapInfo, mapID)
        if ok and info and type(info.name) == "string" and info.name ~= "" then
            mapNameCache[mapID] = info.name
            return info.name
        end
    end
    return "Zone #" .. tostring(mapID)
end

function DB.GetContinentKey(mapID)
    if not mapID then return nil end
    local cached = continentCache[mapID]
    if cached ~= nil then return cached or nil end
    if STATIC_CONTINENT[mapID] then
        continentCache[mapID] = STATIC_CONTINENT[mapID]
        return STATIC_CONTINENT[mapID]
    end
    if C_Map and C_Map.GetMapInfo then
        local cur = mapID
        for _ = 1, 6 do
            local ok, info = pcall(C_Map.GetMapInfo, cur)
            if not ok or not info then break end
            if STATIC_CONTINENT[cur] then
                continentCache[mapID] = STATIC_CONTINENT[cur]
                return STATIC_CONTINENT[cur]
            end
            if info.mapType == 2 then
                local tag = (cur == 1415 and "EK") or (cur == 1414 and "KAL") or ("C" .. tostring(cur))
                continentCache[mapID] = tag
                return tag
            end
            if not info.parentMapID or info.parentMapID == cur or info.parentMapID == 0 then break end
            cur = info.parentMapID
        end
    end
    continentCache[mapID] = false
    return nil
end

function DB.FormatContinentTag(cKey)
    if cKey == "EK" then
        return WF.IsSpanish and "RE" or "EK"
    elseif cKey == "KAL" then
        return "KAL"
    elseif cKey then
        return cKey
    end
    return "--"
end

-- =============================================================================
-- Layer 1: Database Accessors (with lightweight memoization)
-- =============================================================================
local questCache  = {}
local npcCache    = {}
local objectCache = {}
local itemCache   = {}

function DB.GetAllQuestIDs()
    if not DB.IsAvailable() then return {} end
    return _G.LibForeverData.Ids("quest") or {}
end

function DB.GetQuest(questID)
    if not questID then return nil end
    local c = questCache[questID]
    if c ~= nil then return c or nil end
    if DB.IsAvailable() then
        local q = _G.LibForeverData.Quest(questID)
        if q then
            questCache[questID] = q
            return q
        end
    end
    questCache[questID] = false
    return nil
end

function DB.GetQuestTitle(questID)
    if not questID then return "" end
    -- Prefer localized title directly from the WoW client!
    if C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local ok, title = pcall(C_QuestLog.GetTitleForQuestID, questID)
        if ok and type(title) == "string" and title ~= "" and not WF.IsSecret(title) then
            return title
        end
    end
    local q = DB.GetQuest(questID)
    if q and q.name and q.name ~= "" then
        return q.name
    end
    return "Quest #" .. tostring(questID)
end

function DB.GetNPC(npcID)
    if not npcID then return nil end
    local c = npcCache[npcID]
    if c ~= nil then return c or nil end
    if DB.IsAvailable() then
        local r = _G.LibForeverData.Get("npc", npcID)
        if r then
            npcCache[npcID] = r
            return r
        end
    end
    npcCache[npcID] = false
    return nil
end

function DB.GetObject(objID)
    if not objID then return nil end
    local c = objectCache[objID]
    if c ~= nil then return c or nil end
    if DB.IsAvailable() then
        local r = _G.LibForeverData.Get("object", objID)
        if r then
            objectCache[objID] = r
            return r
        end
    end
    objectCache[objID] = false
    return nil
end

function DB.GetItem(itemID)
    if not itemID then return nil end
    local c = itemCache[itemID]
    if c ~= nil then return c or nil end
    if DB.IsAvailable() then
        local r = _G.LibForeverData.Get("item", itemID)
        if r then
            itemCache[itemID] = r
            return r
        end
    end
    itemCache[itemID] = false
    return nil
end

function DB.GetNotes(questID)
    if not questID or not DB.IsAvailable() or not _G.LibForeverData.Notes then return nil end
    return _G.LibForeverData.Notes(questID)
end

-- Extract the first valid { mapID, x, y } (x,y in 0..100) for a list of quest entities ({ kind, id })
-- If preferredMapID is passed, prioritizes a spawn on that map!
function DB.ResolveEntityPoint(entities, preferredMapID)
    if type(entities) ~= "table" or #entities == 0 then return nil end
    local fallback = nil
    for _, ent in ipairs(entities) do
        local rec = nil
        if ent.kind == "npc" then
            rec = DB.GetNPC(ent.id)
        elseif ent.kind == "object" then
            rec = DB.GetObject(ent.id)
        end
        if rec and type(rec.spawns) == "table" then
            if preferredMapID and rec.spawns[preferredMapID] and #rec.spawns[preferredMapID] >= 2 then
                local coords = rec.spawns[preferredMapID]
                return {
                    mapID  = preferredMapID,
                    x      = coords[1],
                    y      = coords[2],
                    name   = rec.name,
                    kind   = ent.kind,
                    id     = ent.id,
                    minLvl = rec.minLevel,
                    maxLvl = rec.maxLevel,
                    rank   = rec.rank,
                }
            end
            if not fallback then
                for mapID, coords in pairs(rec.spawns) do
                    if not DB.EXCLUDED_MAPS[mapID] and type(coords) == "table" and #coords >= 2 then
                        fallback = {
                            mapID  = mapID,
                            x      = coords[1],
                            y      = coords[2],
                            name   = rec.name,
                            kind   = ent.kind,
                            id     = ent.id,
                            minLvl = rec.minLevel,
                            maxLvl = rec.maxLevel,
                            rank   = rec.rank,
                        }
                        if not DB.CITY_MAPS[mapID] then
                            break
                        end
                    end
                end
            end
        end
    end
    return fallback
end

-- =============================================================================
-- Layer 2: Live WoW Client API (Auto-discovers newly patched / unknown quests!)
-- =============================================================================
function DB.GetLiveWaypoint(questID)
    if not (questID and C_QuestLog and C_QuestLog.GetNextWaypoint) then return nil end
    local ok, mapID, x, y = pcall(C_QuestLog.GetNextWaypoint, questID)
    if not ok or WF.IsSecret(mapID) or WF.IsSecret(x) or WF.IsSecret(y) then return nil end
    if type(mapID) == "number" and mapID > 0 and type(x) == "number" and type(y) == "number" then
        return {
            mapID = mapID,
            x     = x * 100,
            y     = y * 100,
            live  = true,
        }
    end
    return nil
end

function DB.GetLiveObjectives(questID)
    if not (questID and C_QuestLog and C_QuestLog.GetQuestObjectives) then return nil end
    local ok, objs = pcall(C_QuestLog.GetQuestObjectives, questID)
    if not ok or type(objs) ~= "table" then return nil end
    return objs
end
