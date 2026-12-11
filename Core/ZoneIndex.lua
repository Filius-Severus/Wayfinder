-- =============================================================================
-- Wayfinder // ZoneIndex
-- Asynchronous, zero-stutter background indexer that groups all eligible
-- WoW Forever quests by uiMapID for instant (<1ms) Map Radar & In-Site Routing.
-- =============================================================================

local _, WF = ...

local Index = {}
WF.ZoneIndex = Index

Index.zones     = {} -- [mapID] = { mapID, name, continent, minLevel, maxLevel, quests = { entry, ... } }
Index.zoneList  = {} -- array of zone tables
Index.questMap  = {} -- [questID] = homeMapID
Index.ready     = false
Index.building  = false
Index.progress  = 0

local function GetPlayerFilterInfo()
    local fac = (UnitFactionGroup and UnitFactionGroup("player")) or "Alliance"
    local sideNum = (fac == "Horde") and 2 or 1
    local _, _, raceID  = UnitRace("player")
    local _, _, classID = UnitClass("player")
    return sideNum, raceID, classID
end

-- Start non-blocking chunked indexing (processes ~180 quests per frame, zero login hitch)
function Index.BuildAsync()
    if Index.building or Index.ready then return end
    if not WF.Data.IsAvailable() then
        Index.ready = true
        WF.Emit("INDEX_READY")
        return
    end

    local allIds = WF.Data.GetAllQuestIDs()
    local total = #allIds
    if total == 0 then
        Index.ready = true
        WF.Emit("INDEX_READY")
        return
    end

    Index.building = true
    Index.progress = 0
    wipe(Index.zones)
    wipe(Index.zoneList)
    wipe(Index.questMap)

    local sideNum, raceID, classID = GetPlayerFilterInfo()
    local DB = WF.Data

    local function GetOrCreateZone(mapID)
        local z = Index.zones[mapID]
        if not z then
            z = {
                mapID     = mapID,
                name      = DB.GetMapName(mapID),
                continent = DB.GetContinentKey(mapID),
                minLevel  = 99,
                maxLevel  = 0,
                quests    = {},
                questById = {},
            }
            Index.zones[mapID] = z
            Index.zoneList[#Index.zoneList + 1] = z
        end
        return z
    end

    local cursor = 1
    local BATCH_SIZE = 160

    local driver = CreateFrame("Frame")
    driver:SetScript("OnUpdate", function(self)
        local stopAt = math.min(total, cursor + BATCH_SIZE - 1)
        for i = cursor, stopAt do
            local qId = allIds[i]
            local q = DB.GetQuest(qId)
            if q and not q.repeatable then
                local qType = q.type or 0
                local sideOk  = (q.side == nil or q.side == 0 or q.side == sideNum)
                local raceOk  = WF.HasBit(q.races, raceID)
                local classOk = WF.HasBit(q.classes, classID)
                if sideOk and raceOk and classOk and not DB.EXCLUDED_QUEST_TYPES[qType] then
                    -- Detect item-only starter quests (e.g. Collector's Edition "Welcome!" or random bag drops):
                    -- they cannot be accepted by talking to an NPC!
                    local isItemOnlyStart = false
                    if type(q.start) == "table" and #q.start > 0 then
                        isItemOnlyStart = true
                        for _, ent in ipairs(q.start) do
                            if ent.kind ~= "item" then
                                isItemOnlyStart = false
                                break
                            end
                        end
                    end

                    local startPt = (not isItemOnlyStart) and DB.ResolveEntityPoint(q.start) or nil
                    local homeMap = startPt and startPt.mapID or nil
                    -- If quest starts from an item or city breadcrumb, resolve homeMap from finish ONLY for zone tracking,
                    -- NEVER turn the turn-in NPC into a fake "Talk to NPC to accept" startPt for item-only quests!
                    if (not homeMap or DB.CITY_MAPS[homeMap]) and q.finish then
                        local finPt = DB.ResolveEntityPoint(q.finish)
                        if finPt and finPt.mapID and not DB.CITY_MAPS[finPt.mapID] and not DB.EXCLUDED_MAPS[finPt.mapID] then
                            homeMap = finPt.mapID
                            if (not startPt) and (not isItemOnlyStart) then
                                startPt = finPt
                            end
                        end
                    end

                    if homeMap and not DB.CITY_MAPS[homeMap] and not DB.EXCLUDED_MAPS[homeMap] then
                        local finPt = DB.ResolveEntityPoint(q.finish, homeMap)
                        -- Keep In-Site cohesion: if quest turns in on another continent, still allow work here
                        local qlvl = tonumber(q.level) or tonumber(q.minLevel) or 1
                        local minReq = tonumber(q.minLevel) or math.max(1, qlvl - 5)
                        local isGroup = (qType == 1)

                        local entry = {
                            id         = qId,
                            level      = qlvl,
                            minLevel   = minReq,
                            isGroup    = isGroup,
                            prereqs    = q.prereqs,
                            startPt    = startPt,
                            finishPt   = finPt,
                            homeMap    = homeMap,
                        }

                        local z = GetOrCreateZone(homeMap)
                        z.quests[#z.quests + 1] = entry
                        z.questById[qId] = entry
                        Index.questMap[qId] = homeMap

                        if qlvl > 0 and qlvl < z.minLevel then z.minLevel = qlvl end
                        if qlvl > z.maxLevel then z.maxLevel = qlvl end
                    end
                end
            end
        end

        cursor = stopAt + 1
        Index.progress = math.min(1, (cursor - 1) / total)

        if cursor > total then
            self:SetScript("OnUpdate", nil)
            -- Normalize min/max levels and remove tiny 1-quest noise buckets
            local cleanList = {}
            for _, z in ipairs(Index.zoneList) do
                if #z.quests >= 2 then
                    if z.minLevel == 99 then z.minLevel = 1 end
                    if z.maxLevel == 0 then z.maxLevel = 60 end
                    cleanList[#cleanList + 1] = z
                else
                    Index.zones[z.mapID] = nil
                end
            end
            Index.zoneList = cleanList
            Index.building = false
            Index.ready    = true
            WF.Emit("INDEX_READY")
        end
    end)
end

WF.On("PLAYER_READY", function()
    C_Timer.After(0.4, function()
        Index.BuildAsync()
    end)
end)
