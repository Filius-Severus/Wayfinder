-- =============================================================================
-- Wayfinder // Automation, Tracker Guard, Abandon Zone & Mob Tooltips
--   * Auto-Accept / Auto-TurnIn for In-Site zone quests (hold Shift to pause,
--     never auto-picks multi-choice rewards)
--   * Safe Blizzard Objective Tracker hiding (combat-safe, conflict-aware)
--   * Confirmable "Abandon Zone" action
--   * Mouseover mob tooltip for active zone objectives & drops (by NPC ID)
-- =============================================================================

local _, WF = ...

local Auto = {}
WF.Auto = Auto

-- =============================================================================
-- 1. Quest Automation (hold Shift to pause)
-- =============================================================================
local function ShouldAutomate()
    if not (WF.db and WF.db.autoQuest) then return false end
    if IsShiftKeyDown and IsShiftKeyDown() then return false end
    return true
end

local function IsQuestInActiveRoute(questID)
    if not questID then return false end
    local R = WF.Router
    if R and R.steps then
        for _, s in ipairs(R.steps) do
            if s.questID == questID then return true end
        end
    end
    if R and R.activeMapID and WF.ZoneIndex.zones[R.activeMapID] then
        local z = WF.ZoneIndex.zones[R.activeMapID]
        if z.questById and z.questById[questID] then return true end
        -- Also allow newly unlocked chain/zone quests when physically standing in the active guide zone
        local curMap = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
        if curMap and curMap == R.activeMapID then
            local q = WF.Data.GetQuest(questID)
            if not q then return true end
            local isElite = WF.Engine.IsEliteOrGroupQuest and WF.Engine.IsEliteOrGroupQuest(q)
            if not isElite or (WF.db and WF.db.elites) then
                return true
            end
        end
    end
    return false
end

local function TryAcceptQuestSafe(expectedQuestID)
    if not ShouldAutomate() then return end
    if not (QuestFrame and QuestFrame:IsShown()) then return end
    local curId = GetQuestID and GetQuestID()
    if curId and not WF.IsSecret(curId) and expectedQuestID and curId ~= expectedQuestID then return end
    if AcceptQuest then
        pcall(AcceptQuest)
    end
end

local qFrame = CreateFrame("Frame")
qFrame:RegisterEvent("GOSSIP_SHOW")
qFrame:RegisterEvent("QUEST_GREETING")
qFrame:RegisterEvent("QUEST_DETAIL")
qFrame:RegisterEvent("QUEST_PROGRESS")
qFrame:RegisterEvent("QUEST_COMPLETE")

local function CheckSilentMissingAccept(offeredSet)
    local cur = WF.Nav and WF.Nav.target
    if not (cur and cur.kind == "accept" and cur.questID and cur.npcId) then return end
    local okG, guid = pcall(UnitGUID, "npc")
    if not okG or not guid or WF.IsSecret(guid) or type(guid) ~= "string" then return end
    local uType, _, _, _, _, npcId = strsplit("-", guid)
    if (uType == "Creature" or uType == "Vehicle") and tonumber(npcId) == cur.npcId then
        if not offeredSet[cur.questID] and not WF.Engine.IsOnQuest(cur.questID) and not WF.Engine.IsCompleted(cur.questID) then
            WF.Router.SkipQuest(cur.questID)
        end
    end
end

qFrame:SetScript("OnEvent", function(_, event)
    if event == "GOSSIP_SHOW" and C_GossipInfo then
        local avail = C_GossipInfo.GetAvailableQuests and C_GossipInfo.GetAvailableQuests() or {}
        local offered = {}
        for _, q in ipairs(avail) do
            if q.questID and not WF.IsSecret(q.questID) then offered[q.questID] = true end
        end
        CheckSilentMissingAccept(offered)
        if not ShouldAutomate() then return end

        local active = C_GossipInfo.GetActiveQuests and C_GossipInfo.GetActiveQuests() or {}
        for _, q in ipairs(active) do
            if q.isComplete and q.questID and not WF.IsSecret(q.questID) and WF.Engine.IsQuestReadyToTurnIn(q.questID) then
                C_GossipInfo.SelectActiveQuest(q.questID)
                return
            end
        end
        for _, q in ipairs(avail) do
            if q.questID and not WF.IsSecret(q.questID) and IsQuestInActiveRoute(q.questID) then
                C_GossipInfo.SelectAvailableQuest(q.questID)
                return
            end
        end

    elseif event == "QUEST_GREETING" then
        local nAvail = GetNumAvailableQuests and GetNumAvailableQuests() or 0
        local offered = {}
        for i = 1, nAvail do
            local qId = GetAvailableQuestInfo and select(5, GetAvailableQuestInfo(i))
            if qId and not WF.IsSecret(qId) then offered[qId] = true end
        end
        CheckSilentMissingAccept(offered)
        if not ShouldAutomate() then return end

        local nAct = GetNumActiveQuests and GetNumActiveQuests() or 0
        for i = 1, nAct do
            local _, isComplete = GetActiveTitle(i)
            local qId = GetActiveQuestID and GetActiveQuestID(i)
            if isComplete and ((not qId) or WF.IsSecret(qId) or WF.Engine.IsQuestReadyToTurnIn(qId)) then
                SelectActiveQuest(i)
                return
            end
        end
        for i = 1, nAvail do
            local qId = GetAvailableQuestInfo and select(5, GetAvailableQuestInfo(i))
            if (not qId) or (not WF.IsSecret(qId) and IsQuestInActiveRoute(qId)) then
                SelectAvailableQuest(i)
                return
            end
        end

    elseif event == "QUEST_DETAIL" then
        local qId = GetQuestID and GetQuestID()
        if qId and not WF.IsSecret(qId) then
            -- Difficulty guard for quests outside the player's selected Wayfinder mode (e.g. starter items / high-level quests)
            local q = WF.Data.GetQuest(qId)
            local qlvl = q and tonumber(q.level) or nil
            local pLvl = UnitLevel("player") or 1
            local mode = (WF.db and WF.db.mode) or "normal"
            if qlvl and not WF.Engine.IsQuestInMode(qlvl, pLvl, mode) and qlvl > (pLvl + 2) then
                local warnMsg = string.format(
                    WF.L("Warning: This quest is level %d (you are level %d) — outside your current filter!",
                         "¡Aviso! Esta misión es de nivel %d (eres nivel %d) y supera tu filtro actual."),
                    qlvl, pLvl
                )
                print("|cFFFF9922[Wayfinder]|r |cFFFFCC44" .. warnMsg .. "|r")
                if UIErrorsFrame and UIErrorsFrame.AddMessage then
                    UIErrorsFrame:AddMessage(warnMsg, 1.0, 0.72, 0.20)
                end
                return -- Never auto-accept an over-level quest; let the player decide!
            end
            if ShouldAutomate() and IsQuestInActiveRoute(qId) then
                -- Slight 0.08s delay + 0.24s safety retry prevents WoW 16001 from ignoring instant same-frame AcceptQuest()
                C_Timer.After(0.08, function() TryAcceptQuestSafe(qId) end)
                C_Timer.After(0.24, function() TryAcceptQuestSafe(qId) end)
            end
        end

    elseif event == "QUEST_PROGRESS" then
        if not ShouldAutomate() then return end
        C_Timer.After(0.08, function()
            if not ShouldAutomate() then return end
            if QuestFrame and QuestFrame:IsShown() and IsQuestCompletable and IsQuestCompletable() and CompleteQuest then
                pcall(CompleteQuest)
            end
        end)

    elseif event == "QUEST_COMPLETE" then
        local numChoices = GetNumQuestChoices and GetNumQuestChoices() or 0
        if numChoices > 1 then
            -- Highlight the highest vendor-value reward choice with a clean gold coin tag
            C_Timer.After(0.05, function()
                if Auto.HighlightBestRewardValue then Auto.HighlightBestRewardValue(numChoices) end
            end)
        elseif ShouldAutomate() and numChoices <= 1 and GetQuestReward then
            C_Timer.After(0.08, function()
                if not ShouldAutomate() then return end
                if QuestFrame and QuestFrame:IsShown() then
                    local nc = GetNumQuestChoices and GetNumQuestChoices() or 0
                    if nc <= 1 then pcall(GetQuestReward, nc == 1 and 1 or nil) end
                end
            end)
        end
    end
end)

-- =============================================================================
-- 2. Blizzard Objective Tracker Guard (combat-safe)
-- =============================================================================
local pendingTrackerShow = false

local function IsAddonLoadedSafe(name)
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        return C_AddOns.IsAddOnLoaded(name) == true
    elseif IsAddOnLoaded then
        return IsAddOnLoaded(name) == true
    end
    return false
end

function Auto.GetBlizzTrackerConflict()
    if IsAddonLoadedSafe("HideQuestTracker") then return "HideQuestTracker" end
    if IsAddonLoadedSafe("!KalielsTracker") or IsAddonLoadedSafe("KalielsTracker") then return "Kaliel's Tracker" end
    if IsAddonLoadedSafe("MonkeyQuest") then return "MonkeyQuest" end
    if IsAddonLoadedSafe("SorhaQuestLog") then return "Sorha Quest Log" end
    if IsAddonLoadedSafe("ButterQuestTracker") then return "Butter Quest Tracker" end
    if IsAddonLoadedSafe("Questie") and _G.Questie and _G.Questie.db and _G.Questie.db.profile and _G.Questie.db.profile.trackerEnabled then
        return "Questie"
    end
    if IsAddonLoadedSafe("Polestar") and _G.PolestarDB and (_G.PolestarDB.hideQuestTracker or _G.PolestarDB.hideBlizzTracker) then
        return "Polestar"
    end
    return nil
end

local function GetTrackerFrames()
    local list = {}
    if _G.ObjectiveTrackerFrame then list[#list + 1] = _G.ObjectiveTrackerFrame end
    if _G.QuestWatchFrame then list[#list + 1] = _G.QuestWatchFrame end
    return list
end

function Auto.ApplyHideBlizzTracker(showRequested)
    if Auto.GetBlizzTrackerConflict() then return end
    local hide = WF.db and WF.db.hideBlizzTracker == true
    local inCombat = InCombatLockdown and InCombatLockdown()

    for _, f in ipairs(GetTrackerFrames()) do
        if hide then
            if not f._wfHooked then
                f._wfHooked = true
                hooksecurefunc(f, "Show", function(self)
                    if WF.db and WF.db.hideBlizzTracker then
                        if InCombatLockdown and InCombatLockdown() then
                            self:SetAlpha(0)
                        else
                            pcall(self.Hide, self)
                        end
                    end
                end)
            end
            if inCombat and f.IsProtected and f:IsProtected() then
                f:SetAlpha(0)
            else
                pcall(f.Hide, f)
                f:SetAlpha(1)
            end
        else
            f:SetAlpha(1)
            if showRequested then
                if inCombat and f.IsProtected and f:IsProtected() then
                    pendingTrackerShow = true
                else
                    pcall(f.Show, f)
                end
            end
        end
    end
    if hide or not inCombat then
        pendingTrackerShow = false
    end
end

local trkEv = CreateFrame("Frame")
trkEv:RegisterEvent("PLAYER_REGEN_ENABLED")
trkEv:RegisterEvent("PLAYER_ENTERING_WORLD")
trkEv:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if (WF.db and WF.db.hideBlizzTracker) or pendingTrackerShow then
            Auto.ApplyHideBlizzTracker(pendingTrackerShow)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        C_Timer.After(1.2, function() Auto.ApplyHideBlizzTracker(false) end)
    end
end)

-- =============================================================================
-- 3. Abandon All Active Quests in Current Zone (with confirmation popup)
-- =============================================================================
StaticPopupDialogs["WAYFINDER_ABANDON_ZONE"] = {
    text = "%s",
    button1 = ACCEPT or "Yes",
    button2 = CANCEL or "Cancel",
    OnAccept = function(self, data)
        if not (data and data.questIDs) then return end
        local count = 0
        for _, qId in ipairs(data.questIDs) do
            if C_QuestLog and C_QuestLog.SetSelectedQuest and C_QuestLog.SetAbandonQuest and C_QuestLog.AbandonQuest then
                pcall(C_QuestLog.SetSelectedQuest, qId)
                pcall(C_QuestLog.SetAbandonQuest)
                pcall(C_QuestLog.AbandonQuest)
                count = count + 1
            end
        end
        WF.Print(string.format(
            WF.L("Abandoned %d quests in %s.", "Abandonadas %d misiones en %s."),
            count, tostring(data.zoneName or "")
        ))
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

function Auto.PromptAbandonActiveZone()
    local mapID = WF.Router and WF.Router.activeMapID
    if not mapID then return end
    local active = WF.Engine.GetActiveQuestsForMap(mapID)
    if #active == 0 then
        WF.Print(WF.L("No active quests to abandon in this zone.", "No hay misiones activas que abandonar en esta zona."))
        return
    end
    local ids = {}
    for _, aq in ipairs(active) do ids[#ids + 1] = aq.id end
    local zName = WF.Data.GetMapName(mapID)
    local msg = string.format(
        WF.L("Abandon all %d active quests in |cFFE0B450%s|r?", "¿Abandonar las %d misiones activas de |cFFE0B450%s|r?"),
        #ids, zName
    )
    local dlg = StaticPopup_Show("WAYFINDER_ABANDON_ZONE", msg)
    if dlg then
        dlg.data = { questIDs = ids, zoneName = zName }
    end
end

-- =============================================================================
-- 3B. Detect & Abandon ONLY Quests Outside the Current Active Guide
-- =============================================================================
function Auto.GetOutsideGuideQuests()
    local out = {}
    local R = WF.Router
    local mapID = R and R.activeMapID
    if not mapID then return out end
    local z = WF.ZoneIndex and WF.ZoneIndex.zones and WF.ZoneIndex.zones[mapID]
    local inGuide = {}
    if z and z.questById then
        for qId in pairs(z.questById) do inGuide[qId] = true end
    end
    if R.steps then
        for _, s in ipairs(R.steps) do
            if s.questID then inGuide[s.questID] = true end
        end
    end

    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
        local n = C_QuestLog.GetNumQuestLogEntries() or 0
        for i = 1, n do
            local info = C_QuestLog.GetInfo(i)
            if info and not info.isHeader and not info.isHidden and info.questID and not WF.IsSecret(info.questID) then
                local qId = info.questID
                if not inGuide[qId] then
                    out[#out + 1] = {
                        id    = qId,
                        title = (info.title and not WF.IsSecret(info.title)) and info.title or WF.Data.GetQuestTitle(qId),
                        ready = WF.Engine.IsQuestReadyToTurnIn(qId),
                    }
                end
            end
        end
    end
    return out
end

function Auto.PromptAbandonOutsideGuide()
    local outside = Auto.GetOutsideGuideQuests()
    if #outside == 0 then
        WF.Print(WF.L("All your active quests belong to the current guide.", "Todas tus misiones activas pertenecen a la guía actual."))
        return
    end
    local ids = {}
    local names = {}
    for i, q in ipairs(outside) do
        ids[#ids + 1] = q.id
        if i <= 4 then
            local tag = q.ready and (" |cFF44FF66(" .. WF.L("Done", "Lista") .. ")|r") or ""
            names[#names + 1] = "• " .. tostring(q.title) .. tag
        end
    end
    if #outside > 4 then
        names[#names + 1] = string.format(WF.L("... and %d more", "... y %d más"), #outside - 4)
    end
    local msg = string.format(
        WF.L("Abandon %d quests NOT in your current guide?\n\n%s\n\n|cFF90E0A8(Your current zone quests will NOT be touched)|r",
             "¿Abandonar %d misiones que NO son de tu guía actual?\n\n%s\n\n|cFF90E0A8(Las misiones de tu zona actual NO se tocarán)|r"),
        #ids, table.concat(names, "\n")
    )
    local dlg = StaticPopup_Show("WAYFINDER_ABANDON_ZONE", msg)
    if dlg then
        dlg.data = {
            questIDs = ids,
            zoneName = WF.L("off-guide quests", "misiones fuera de guía"),
        }
    end
end

-- =============================================================================
-- 3C. Skip or Abandon the Current Single Step / Quest from the HUD
-- =============================================================================
StaticPopupDialogs["WAYFINDER_ABANDON_SINGLE"] = {
    text = "%s",
    button1 = ACCEPT or "Yes",
    button2 = CANCEL or "Cancel",
    OnAccept = function(self, data)
        if not (data and data.questID) then return end
        local qId = data.questID
        if C_QuestLog and C_QuestLog.SetSelectedQuest and C_QuestLog.SetAbandonQuest and C_QuestLog.AbandonQuest then
            pcall(C_QuestLog.SetSelectedQuest, qId)
            pcall(C_QuestLog.SetAbandonQuest)
            pcall(C_QuestLog.AbandonQuest)
        end
        if WF.Router and WF.Router.SkipQuest then
            WF.Router.SkipQuest(qId)
        end
        WF.Print(string.format(
            WF.L("Abandoned and skipped: |cFFFFFFFF%s|r", "Abandonada y omitida: |cFFFFFFFF%s|r"),
            tostring(data.title or ("Quest #" .. qId))
        ))
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

function Auto.SkipOrAbandonCurrentStep()
    if WF.Nav and WF.Nav.manualTarget then
        WF.Nav.ClearManualTarget()
        if WF.GuideFrame then WF.GuideFrame.Refresh() end
        WF.Print(WF.L("Cancelled manual focus; returned to automatic route.", "Foco manual cancelado; de vuelta a la ruta automática."))
        return
    end
    local cur = (WF.Nav and WF.Nav.target) or (WF.Router and WF.Router.steps and WF.Router.steps[1])
    if not (cur and cur.questID) then
        WF.Print(WF.L("No active step to skip right now.", "No hay ningún paso activo que omitir ahora."))
        return
    end
    local qId = cur.questID
    local title = cur.title or WF.Data.GetQuestTitle(qId)
    if WF.Engine.IsOnQuest(qId) then
        local msg = string.format(
            WF.L("Abandon and skip |cFFE0B450%s|r?\n\nThis will abandon the quest from your log and hide it from this guide.",
                 "¿Abandonar y omitir |cFFE0B450%s|r?\n\nLa abandonará de tu registro de misiones y la ocultará de esta guía."),
            tostring(title)
        )
        local dlg = StaticPopup_Show("WAYFINDER_ABANDON_SINGLE", msg)
        if dlg then
            dlg.data = { questID = qId, title = title }
        end
    else
        WF.Router.SkipQuest(qId)
        WF.Print(string.format(
            WF.L("Skipped step: |cFFFFFFFF%s|r", "Paso omitido: |cFFFFFFFF%s|r"),
            tostring(title)
        ))
    end
end

-- =============================================================================
-- 4. Active Objective Mob Tooltip (by numeric NPC ID — works in any language!)
-- =============================================================================
local targetNpcs = {} -- [npcID] = { quest, line, isPreFarm, have, need, chance }

local function IsTradeablePreFarmItem(itemID)
    if not itemID or itemID <= 0 then return false end
    local classID = (C_Item and C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(itemID)))
        or (GetItemInfoInstant and select(6, GetItemInfoInstant(itemID)))
    local bindType = (C_Item and C_Item.GetItemInfo and select(14, C_Item.GetItemInfo(itemID)))
        or (GetItemInfo and select(14, GetItemInfo(itemID)))
    if not classID or classID == 12 or bindType == 1 or bindType == 4 then return false end
    local itRec = WF.Data.GetItem(itemID)
    if itRec and itRec.questItem then return false end
    return true, itRec
end

local function RebuildMobCache()
    wipe(targetNpcs)
    local R = WF.Router
    if not (R and R.activeMapID) then return end

    -- 1. Active quests in this zone (BOTH kill & loot objectives count!)
    local active = WF.Engine.GetActiveQuestsForMap(R.activeMapID)
    for _, aq in ipairs(active) do
        if not aq.ready then
            local q = WF.Data.GetQuest(aq.id)
            local qTitle = WF.Data.GetQuestTitle(aq.id)
            local liveObjs = WF.Data.GetLiveObjectives(aq.id)
            if q and type(q.objectives) == "table" then
                for idx, obj in ipairs(q.objectives) do
                    local done = liveObjs and liveObjs[idx] and liveObjs[idx].finished
                    if not done then
                        local line = (liveObjs and liveObjs[idx] and liveObjs[idx].text) or qTitle
                        if obj.kind == "kill" and obj.target then
                            targetNpcs[obj.target] = { quest = qTitle, line = line, isPreFarm = false }
                        elseif obj.kind == "item" and obj.target then
                            local it = WF.Data.GetItem(obj.target)
                            if it and type(it.sources) == "table" then
                                for _, src in ipairs(it.sources) do
                                    if src.kind == "npc" and src.id then
                                        targetNpcs[src.id] = { quest = qTitle, line = line, isPreFarm = false }
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- 2. Unaccepted reachable quests in this zone -> TRUE PRE-FARM ONLY (tradeable loot drops, NEVER kills!)
    if R.zoneEval and R.zoneEval.reachable then
        for qId in pairs(R.zoneEval.reachable) do
            local q = WF.Data.GetQuest(qId)
            if q and type(q.objectives) == "table" then
                local qTitle = WF.Data.GetQuestTitle(qId)
                for _, obj in ipairs(q.objectives) do
                    if obj.kind == "item" and obj.target then
                        local okPF, itRec = IsTradeablePreFarmItem(obj.target)
                        if okPF and itRec and type(itRec.sources) == "table" then
                            local need = tonumber(obj.count) or 1
                            local have = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(obj.target, true))
                                or (GetItemCount and GetItemCount(obj.target, true)) or 0
                            if have < need then
                                local itemName = (C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(obj.target))
                                    or (GetItemInfo and GetItemInfo(obj.target))
                                    or itRec.name or ("Item #" .. obj.target)
                                for _, src in ipairs(itRec.sources) do
                                    if src.kind == "npc" and src.id and not targetNpcs[src.id] then
                                        targetNpcs[src.id] = {
                                            quest     = qTitle,
                                            line      = itemName,
                                            isPreFarm = true,
                                            have      = have,
                                            need      = need,
                                            chance    = tonumber(src.chance),
                                        }
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

local function AppendMobTooltip(tooltip)
    if not tooltip or tooltip ~= GameTooltip then return end
    if not next(targetNpcs) then return end
    if IsInInstance and select(1, IsInInstance()) then return end -- 100% safe inside dungeons/raids!
    local okU, _, unit = pcall(tooltip.GetUnit, tooltip)
    if not okU or WF.IsSecret(unit) or type(unit) ~= "string" then unit = "mouseover" end
    local okE, exists = pcall(UnitExists, unit)
    if not okE or not exists or WF.IsSecret(exists) then return end
    local okP, isPl = pcall(UnitIsPlayer, unit)
    if not okP or WF.IsSecret(isPl) or isPl then return end
    local okG, guid = pcall(UnitGUID, unit)
    if not okG or not guid or WF.IsSecret(guid) or type(guid) ~= "string" then return end
    local uType, _, _, _, _, npcId = strsplit("-", guid)
    if uType ~= "Creature" and uType ~= "Vehicle" then return end
    local info = targetNpcs[tonumber(npcId)]
    if not info then return end

    local p = WF.Theme.Get()
    tooltip:AddLine(" ")
    if info.isPreFarm then
        tooltip:AddLine(WF.L("|cFFFFD040[Wayfinder — Pre-farm]|r ", "|cFFFFD040[Wayfinder — Pre-farmeo]|r ") .. tostring(info.quest))
        local ch = (info.chance and info.chance > 0 and info.chance < 100) and string.format(" (%.0f%%)", info.chance) or ""
        tooltip:AddLine(string.format(
            WF.L("  Drops: %s (%d/%d)%s", "  Dropea: %s (%d/%d)%s"),
            tostring(info.line), info.have or 0, info.need or 1, ch
        ), 0.95, 0.91, 0.82)
    else
        tooltip:AddLine("|cFF" .. WF.Theme.RgbToHex(p.accent) .. "[Wayfinder]|r " .. tostring(info.quest))
        if info.line and info.line ~= info.quest then
            tooltip:AddLine("  • " .. tostring(info.line), 0.92, 0.92, 0.94)
        end
    end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, AppendMobTooltip)
elseif GameTooltip and GameTooltip.HookScript then
    GameTooltip:HookScript("OnTooltipSetUnit", AppendMobTooltip)
end

-- =============================================================================
-- 5. Optional Plater Nameplate Highlight for Active Objective / Dropper Mobs
-- =============================================================================
local function TintPlaterPlate(unit)
    if not (_G.Plater and Plater.SetNameplateColor) then return end
    if not next(targetNpcs) then return end
    if IsInInstance and select(1, IsInInstance()) then return end
    if not unit or WF.IsSecret(unit) then return end
    local okG, guid = pcall(UnitGUID, unit)
    if not okG or not guid or WF.IsSecret(guid) or type(guid) ~= "string" then return end
    local uType, _, _, _, _, npcId = strsplit("-", guid)
    if (uType ~= "Creature" and uType ~= "Vehicle") or not targetNpcs[tonumber(npcId)] then return end
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit(unit)
    if plate and plate.unitFrame then
        local p = WF.Theme.Get()
        pcall(Plater.SetNameplateColor, plate.unitFrame, { p.accent[1], p.accent[2], p.accent[3], 1 })
    end
end

local plateEv = CreateFrame("Frame")
plateEv:RegisterEvent("NAME_PLATE_UNIT_ADDED")
plateEv:SetScript("OnEvent", function(_, _, unit)
    C_Timer.After(0.05, function() TintPlaterPlate(unit) end)
end)

-- =============================================================================
-- 6. Suggested Auction House Buys for a Zone (tradeable quest items only)
-- =============================================================================
local function IsPlayerSelfFound()
    if C_GameRules and C_GameRules.IsSelfFound and C_GameRules.IsSelfFound() then
        return true
    end
    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, 431567) -- Self-Found Adventurer
        if ok and aura then return true end
    end
    return false
end

local function IsItemSoldByVendor(itRec)
    if not itRec then return false end
    if itRec.vendor == true then return true end
    if type(itRec.vendors) == "table" and next(itRec.vendors) ~= nil then return true end
    if type(itRec.sources) == "table" then
        for _, src in ipairs(itRec.sources) do
            if src.kind == "vendor" then return true end
        end
    end
    return false
end

function Auto.GetZoneAuctionBuys(ev)
    if not (ev and ev.zone) then return nil end
    if IsPlayerSelfFound() then return nil end
    local needed = {} -- [itemID] = { id, name, need, have }

    local function ScanQuest(qId)
        local q = WF.Data.GetQuest(qId)
        if not (q and type(q.objectives) == "table") then return end
        for _, obj in ipairs(q.objectives) do
            if obj.kind == "item" and obj.target and obj.target > 0 then
                local itemID = obj.target
                local classID = (C_Item and C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(itemID)))
                    or (GetItemInfoInstant and select(6, GetItemInfoInstant(itemID)))
                local bindType = (C_Item and C_Item.GetItemInfo and select(14, C_Item.GetItemInfo(itemID)))
                    or (GetItemInfo and select(14, GetItemInfo(itemID)))
                -- Exclude Quest items (classID 12), BoP (1), Quest-bound (4), and NPC vendor items
                if classID and classID ~= 12 and bindType ~= 1 and bindType ~= 4 then
                    local itRec = WF.Data.GetItem(itemID)
                    if not (itRec and itRec.questItem) and not IsItemSoldByVendor(itRec) then
                        local qty = tonumber(obj.count) or 1
                        local e = needed[itemID]
                        if not e then
                            local have = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(itemID, true))
                                or (GetItemCount and GetItemCount(itemID, true)) or 0
                            local name = (C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(itemID))
                                or (GetItemInfo and GetItemInfo(itemID))
                                or (itRec and itRec.name) or ("Item #" .. itemID)
                            e = { id = itemID, name = name, need = 0, have = have }
                            needed[itemID] = e
                        end
                        e.need = e.need + qty
                    end
                end
            end
        end
    end

    if ev.reachable then
        for qId in pairs(ev.reachable) do ScanQuest(qId) end
    end
    for _, entry in ipairs(ev.zone.quests) do
        if WF.Engine.IsOnQuest(entry.id) and not WF.Engine.IsQuestReadyToTurnIn(entry.id) then
            ScanQuest(entry.id)
        end
    end

    local out = {}
    for _, e in pairs(needed) do
        if e.have < e.need then
            e.short = e.need - e.have
            out[#out + 1] = e
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

WF.On("ROUTE_UPDATED", RebuildMobCache)

-- Smart End-of-Zone Summary helper (ready turn-ins + pre-farmed items in bags)
function Auto.GetZoneCompletionSummary(mapID)
    local readyQuests = {}
    local preFarmItems = {}
    if not mapID then return readyQuests, preFarmItems end

    local active = WF.Engine.GetActiveQuestsForMap(mapID)
    for _, aq in ipairs(active) do
        if aq.ready then
            readyQuests[#readyQuests + 1] = WF.Data.GetQuestTitle(aq.id)
        end
    end

    local z = WF.ZoneIndex and WF.ZoneIndex.zones and WF.ZoneIndex.zones[mapID]
    if z and type(z.quests) == "table" then
        local seenItems = {}
        for _, entry in ipairs(z.quests) do
            if not WF.Engine.IsCompleted(entry.id) and not WF.Engine.IsOnQuest(entry.id) then
                local q = WF.Data.GetQuest(entry.id)
                if q and type(q.objectives) == "table" then
                    for _, obj in ipairs(q.objectives) do
                        if obj.kind == "item" and obj.target and not seenItems[obj.target] then
                            local okPF, itRec = IsTradeablePreFarmItem(obj.target)
                            if okPF then
                                local have = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(obj.target, false))
                                    or (GetItemCount and GetItemCount(obj.target, false)) or 0
                                if have > 0 then
                                    seenItems[obj.target] = true
                                    local name = (C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(obj.target))
                                        or (GetItemInfo and GetItemInfo(obj.target))
                                        or (itRec and itRec.name) or ("Item #" .. obj.target)
                                    preFarmItems[#preFarmItems + 1] = { name = name, have = have }
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    return readyQuests, preFarmItems
end

-- =============================================================================
-- 7. Bag Item Tooltip Protection ("Needed for: <Quest> — Do not sell!")
-- =============================================================================
local neededItemsCache = {} -- [itemID] = { quest, need, have, isPreFarm }

local function RebuildNeededItemsCache()
    wipe(neededItemsCache)
    local R = WF.Router
    if not (R and R.activeMapID) then return end

    local function AddQuestItems(qId, isPreFarm)
        local q = WF.Data.GetQuest(qId)
        if not (q and type(q.objectives) == "table") then return end
        local qTitle = WF.Data.GetQuestTitle(qId)
        for _, obj in ipairs(q.objectives) do
            if obj.kind == "item" and obj.target and obj.target > 0 then
                local itemID = obj.target
                local need = tonumber(obj.count) or 1
                local have = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(itemID, true))
                    or (GetItemCount and GetItemCount(itemID, true)) or 0
                if not neededItemsCache[itemID] then
                    neededItemsCache[itemID] = { quest = qTitle, need = need, have = have, isPreFarm = isPreFarm }
                end
            end
        end
    end

    local active = WF.Engine.GetActiveQuestsForMap(R.activeMapID)
    for _, aq in ipairs(active) do
        if not aq.ready then AddQuestItems(aq.id, false) end
    end
    if R.zoneEval and R.zoneEval.reachable then
        for qId in pairs(R.zoneEval.reachable) do
            AddQuestItems(qId, true)
        end
    end
end

local function FindBagStarterQuestForItem(itemID)
    if not (itemID and C_Container and C_Container.GetContainerItemID and C_Container.GetContainerItemQuestInfo) then
        return nil
    end
    for bag = 0, 4 do
        local n = C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, n do
            if C_Container.GetContainerItemID(bag, slot) == itemID then
                local qInfo = C_Container.GetContainerItemQuestInfo(bag, slot)
                if qInfo and qInfo.questID and not qInfo.isActive then
                    return qInfo.questID
                end
            end
        end
    end
    return nil
end

local function AppendItemTooltip(tooltip, data)
    if not tooltip or tooltip ~= GameTooltip then return end
    local itemID = data and data.id
    if not itemID and tooltip.GetItem then
        local ok, _, link = pcall(tooltip.GetItem, tooltip)
        if ok and type(link) == "string" and not WF.IsSecret(link) then
            itemID = tonumber(link:match("item:(%d+)"))
        end
    end
    if not itemID or WF.IsSecret(itemID) then return end

    local info = neededItemsCache[itemID]
    local starterQId = FindBagStarterQuestForItem(itemID)
    if not info and not starterQId then return end

    tooltip:AddLine(" ")
    if starterQId and not WF.Engine.IsCompleted(starterQId) and not WF.Engine.IsOnQuest(starterQId) then
        local q = WF.Data.GetQuest(starterQId)
        local qlvl = q and tonumber(q.level) or nil
        local qTitle = WF.Data.GetQuestTitle(starterQId)
        local pLvl = UnitLevel("player") or 1
        local mode = (WF.db and WF.db.mode) or "normal"
        tooltip:AddLine(string.format(
            WF.L("|cFFFFD840[Wayfinder]|r Starts quest: |cFFFFFFFF%s|r%s",
                 "|cFFFFD840[Wayfinder]|r Inicia misión: |cFFFFFFFF%s|r%s"),
            qTitle, qlvl and (" (Lv " .. qlvl .. ")") or ""
        ))
        if qlvl and not WF.Engine.IsQuestInMode(qlvl, pLvl, mode) and qlvl > (pLvl + 2) then
            tooltip:AddLine(WF.L("  Tip: This quest is above your current filter — you can save it for later.",
                                 "  Consejo: Esta misión supera tu nivel actual; puedes guardarla para más adelante."), 1.0, 0.68, 0.28, true)
        else
            tooltip:AddLine(WF.L("  Tip: Right-click this item in your bag to accept the quest!",
                                 "  Consejo: ¡Haz clic derecho en este objeto en tu mochila para aceptar la misión!"), 0.45, 0.94, 0.62, true)
        end
    end

    if info then
        if info.isPreFarm then
            tooltip:AddLine(string.format(
                WF.L("|cFFFFD040[Wayfinder]|r Needed soon for: |cFFFFFFFF%s|r (%d/%d)",
                     "|cFFFFD040[Wayfinder]|r Lo necesitarás pronto para: |cFFFFFFFF%s|r (%d/%d)"),
                info.quest, info.have, info.need
            ))
            tooltip:AddLine(WF.L("  Keep it in your bags — do not sell or delete it!",
                                 "  ¡Guárdalo en tu mochila — no lo vendas ni lo tires!"), 1.0, 0.72, 0.30, true)
        else
            tooltip:AddLine(string.format(
                WF.L("|cFF46DCC8[Wayfinder]|r Active quest: |cFFFFFFFF%s|r (%d/%d)",
                     "|cFF46DCC8[Wayfinder]|r Misión activa: |cFFFFFFFF%s|r (%d/%d)"),
                info.quest, info.have, info.need
            ))
            if (info.have or 0) >= (info.need or 1) then
                tooltip:AddLine(WF.L("  You already have enough — ready to turn in!",
                                     "  ¡Ya tienes suficientes para entregar la misión!"), 0.40, 0.95, 0.56, true)
            else
                local left = (info.need or 1) - (info.have or 0)
                tooltip:AddLine(string.format(
                    WF.L("  Keep it in your bags — you still need %d more.",
                         "  Guárdalo en tu mochila — aún te faltan %d más."),
                    left
                ), 0.85, 0.90, 0.95, true)
            end
        end
    end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, AppendItemTooltip)
elseif GameTooltip and GameTooltip.HookScript then
    GameTooltip:HookScript("OnTooltipSetItem", AppendItemTooltip)
end

WF.On("ROUTE_UPDATED", RebuildNeededItemsCache)

-- =============================================================================
-- 8. Quest-Starter Bag Item Detector (respects active Wayfinder difficulty mode!)
-- =============================================================================
local announcedStarters = {}

local function ScanStarterItems()
    if not (C_Container and C_Container.GetContainerItemQuestInfo) then return end
    local pLvl = UnitLevel("player") or 1
    local mode = (WF.db and WF.db.mode) or "normal"

    for bag = 0, 4 do
        local n = C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, n do
            local qInfo = C_Container.GetContainerItemQuestInfo(bag, slot)
            if qInfo and qInfo.questID and not qInfo.isActive and not announcedStarters[qInfo.questID] then
                local qId = qInfo.questID
                if not WF.Engine.IsCompleted(qId) and not WF.Engine.IsOnQuest(qId) then
                    announcedStarters[qId] = true
                    local q = WF.Data.GetQuest(qId)
                    local qlvl = q and tonumber(q.level) or nil
                    local qTitle = WF.Data.GetQuestTitle(qId)
                    if not qlvl or WF.Engine.IsQuestInMode(qlvl, pLvl, mode) then
                        WF.Print(string.format(
                            WF.L("Quest-starter item in bags: |cFFFFD840%s|r (click it in your bags to accept!)",
                                 "Objeto que inicia misión en tus bolsas: |cFFFFD840%s|r (¡haz clic en él para aceptarla!)"),
                            qTitle
                        ))
                    else
                        WF.Print(string.format(
                            WF.L("Starter item |cFFFF9922%s|r (Lv %d) is outside your current filter (your Lv %d).",
                                 "Objeto inicial |cFFFF9922%s|r (Nv %d) supera tu filtro actual (eres Nv %d)."),
                            qTitle, qlvl, pLvl
                        ))
                    end
                end
            end
        end
    end
end

local starterEv = CreateFrame("Frame")
starterEv:RegisterEvent("BAG_UPDATE_DELAYED")
starterEv:SetScript("OnEvent", function()
    C_Timer.After(0.4, ScanStarterItems)
end)

-- =============================================================================
-- 9. Highlight Highest Vendor-Value Quest Reward Choice (+Gold Coin Tag)
-- =============================================================================
local bestGoldBadge = nil

function Auto.HighlightBestRewardValue(numChoices)
    if bestGoldBadge then bestGoldBadge:Hide() end
    if not numChoices or numChoices <= 1 then return end

    local bestIdx, bestPrice = nil, 0
    for i = 1, numChoices do
        local link = GetQuestItemLink and GetQuestItemLink("choice", i)
        if link then
            local price = (C_Item and C_Item.GetItemInfo and select(11, C_Item.GetItemInfo(link)))
                or (GetItemInfo and select(11, GetItemInfo(link))) or 0
            local _, _, count = GetQuestItemInfo("choice", i)
            local total = (price or 0) * (count or 1)
            if total > bestPrice then
                bestPrice = total
                bestIdx = i
            end
        end
    end

    if not bestIdx or bestPrice <= 0 then return end
    local btn = _G["QuestInfoRewardsFrameQuestInfoItem" .. bestIdx] or _G["QuestInfoItem" .. bestIdx]
    if not btn then return end

    if not bestGoldBadge then
        bestGoldBadge = CreateFrame("Frame", nil, btn, "BackdropTemplate")
        bestGoldBadge:SetSize(44, 15)
        bestGoldBadge:SetFrameLevel(btn:GetFrameLevel() + 10)
        WF.Theme.StyleBox(bestGoldBadge, { 0.12, 0.09, 0.02, 0.94 }, { 1.0, 0.82, 0.24, 0.95 }, 0.96)
        local lbl = bestGoldBadge:CreateFontString(nil, "OVERLAY")
        WF.Theme.SetFont(lbl, 9, "OUTLINE")
        lbl:SetPoint("CENTER", 0, 0)
        lbl:SetTextColor(1.0, 0.86, 0.30)
        lbl:SetText(WF.L("+Gold", "+Oro"))
        bestGoldBadge.lbl = lbl
    end

    bestGoldBadge:SetParent(btn)
    bestGoldBadge:ClearAllPoints()
    bestGoldBadge:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -2, -2)
    bestGoldBadge:Show()
end
