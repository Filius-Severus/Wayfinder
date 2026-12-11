-- =============================================================================
-- Wayfinder // GuideFrame (Sleek Compact Tactical Mission Strip)
--   * Narrow, refined 292px HUD aligned cleanly under the minimap
--   * 3px glowing left semantic rail + borderless action/distance column + 1px hairline
--   * Crisp modern typography (11-13px) + 2px integrated zone progress bar
--   * Max 3 upcoming steps in collapsible drawer + "While you're here" / Manual pill
-- =============================================================================

local _, WF = ...

local GF = {}
WF.GuideFrame = GF

local frame = CreateFrame("Frame", "WayfinderGuideFrame", UIParent, "BackdropTemplate")
frame:SetSize(310, 72)
frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -36, -210)
frame:SetFrameStrata("MEDIUM")
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")

frame:SetScript("OnDragStart", function(self)
    if WF.db and WF.db.guideLocked then return end
    self:StartMoving()
end)
frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if WF.db then
        local pt, _, relPt, x, y = self:GetPoint()
        WF.db.guidePos = { pt = pt, relPt = relPt, x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
    end
end)

frame:SetScript("OnEnter", function(self)
    local p = WF.Theme.Get()
    local tgt = WF.Nav and WF.Nav.target
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if tgt and tgt.title then
        GameTooltip:AddLine(tgt.title, p.accent[1], p.accent[2], p.accent[3])
        if tgt.detail and tgt.detail ~= "" then
            GameTooltip:AddLine(tgt.detail, 0.92, 0.92, 0.95, true)
        elseif tgt.npcName then
            GameTooltip:AddLine("NPC: " .. tgt.npcName, 0.92, 0.92, 0.95)
        end
        GameTooltip:AddLine(" ")
    else
        GameTooltip:AddLine("Wayfinder HUD", p.accent[1], p.accent[2], p.accent[3])
    end
    if WF.db and WF.db.guideLocked then
        GameTooltip:AddLine(WF.L("HUD is locked. Click 'L' to unlock and move it.", "La caja está bloqueada. Pulsa 'L' para moverla."), 0.72, 0.75, 0.80)
    else
        GameTooltip:AddLine(WF.L("Drag to move  •  Click 'L' to lock  •  Click 'WF' for Radar", "Arrastra para mover  •  'L' bloquea  •  'WF' abre el Radar"), 0.72, 0.75, 0.80)
    end
    GameTooltip:Show()
end)
frame:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- Bespoke atmospheric theme artwork layer clipped inside rounded border
local bgArt = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
bgArt:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3)
bgArt:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
bgArt:SetTexCoord(0.0, 1.0, 0.25, 0.75)

-- Left 3px luminous semantic rail (inset cleanly inside the rounded corners)
local rail = frame:CreateTexture(nil, "OVERLAY")
rail:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -6)
rail:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 3, 6)
rail:SetWidth(3)
rail:SetColorTexture(0.88, 0.71, 0.31, 1.0)

-- Borderless sleek left Action + Live Distance column (no clunky box-in-box!)
local badge = CreateFrame("Frame", nil, frame)
badge:SetSize(44, 50)
badge:SetPoint("LEFT", frame, "LEFT", 7, 0)

local badgeGlyph = badge:CreateFontString(nil, "OVERLAY")
WF.Theme.SetFont(badgeGlyph, 17, "OUTLINE")
badgeGlyph:SetPoint("TOP", badge, "TOP", 0, -4)

local badgeDist = badge:CreateFontString(nil, "OVERLAY")
WF.Theme.SetFont(badgeDist, 11)
badgeDist:SetPoint("BOTTOM", badge, "BOTTOM", 0, 4)

-- Delicate 1px vertical hairline separating badge from mission info
local vDiv = frame:CreateTexture(nil, "ARTWORK")
vDiv:SetPoint("TOPLEFT", badge, "TOPRIGHT", 3, -4)
vDiv:SetPoint("BOTTOMLEFT", badge, "BOTTOMRIGHT", 3, 4)
vDiv:SetWidth(1)
vDiv:SetColorTexture(1, 1, 1, 0.12)

-- Right slim 2x2 HD vector icon controls ([Compass][Skip] / [Steps][Lock])
local ICON_COMPASS = "Interface\\AddOns\\Wayfinder\\Media\\icon_compass.png"
local ICON_SKIP    = "Interface\\AddOns\\Wayfinder\\Media\\icon_skip.png"
local ICON_LIST    = "Interface\\AddOns\\Wayfinder\\Media\\icon_list.png"
local ICON_LOCK    = "Interface\\AddOns\\Wayfinder\\Media\\icon_lock.png"
local ICON_UNLOCK  = "Interface\\AddOns\\Wayfinder\\Media\\icon_unlock.png"

local function CreateHudIconBtn(parent, texPath, isDanger)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(20, 20)
    b._active = false
    b._danger = isDanger and true or false

    local ic = b:CreateTexture(nil, "OVERLAY")
    ic:SetSize(13, 13)
    ic:SetPoint("CENTER", 0, 0)
    ic:SetTexture(texPath)
    b.icon = ic

    b.ApplyTheme = function(self)
        local p = WF.Theme.Get()
        local op = math.max(0.65, WF.Theme.GetOpacity())
        if self._danger then
            WF.Theme.StyleBox(self, { 0.22, 0.06, 0.07, 0.88 }, p.danger, op * 0.90)
            self.icon:SetVertexColor(1.0, 0.56, 0.54, 0.95)
        elseif self._active then
            WF.Theme.StyleBox(self, { p.accent[1] * 0.24, p.accent[2] * 0.24, p.accent[3] * 0.24, 0.95 }, p.accent, op)
            self.icon:SetVertexColor(p.accent[1], p.accent[2], p.accent[3], 1.0)
        else
            WF.Theme.StyleBox(self, p.card, p.border, op * 0.90)
            self.icon:SetVertexColor(p.textDim[1], p.textDim[2], p.textDim[3], 0.95)
        end
    end

    b.SetActive = function(self, active)
        self._active = active and true or false
        self:ApplyTheme()
    end

    b:SetScript("OnEnter", function(self)
        local p = WF.Theme.Get()
        if self._danger then
            WF.Theme.StyleBox(self, { 0.36, 0.08, 0.09, 0.96 }, p.danger, 0.98)
            self.icon:SetVertexColor(1.0, 0.78, 0.76, 1.0)
        else
            WF.Theme.StyleBox(self, p.cardHover, p.accent, 0.96)
            self.icon:SetVertexColor(p.accent[1], p.accent[2], p.accent[3], 1.0)
        end
    end)
    b:SetScript("OnLeave", function(self)
        self:ApplyTheme()
        GameTooltip:Hide()
    end)

    b:ApplyTheme()
    return b
end

local btnSkip = CreateHudIconBtn(frame, ICON_SKIP, true)
btnSkip:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -6)

local btnRadar = CreateHudIconBtn(frame, ICON_COMPASS, false)
btnRadar:SetPoint("RIGHT", btnSkip, "LEFT", -4, 0)

local btnLock = CreateHudIconBtn(frame, ICON_UNLOCK, false)
btnLock:SetPoint("TOP", btnSkip, "BOTTOM", 0, -4)

local btnExpand = CreateHudIconBtn(frame, ICON_LIST, false)
btnExpand:SetPoint("TOP", btnRadar, "BOTTOM", 0, -4)

btnSkip:SetScript("OnClick", function()
    if WF.Auto and WF.Auto.SkipOrAbandonCurrentStep then
        WF.Auto.SkipOrAbandonCurrentStep()
    end
end)
btnSkip:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(WF.L("Skip / Abandon Current Step", "Omitir / Abandonar paso actual"), 1.0, 0.55, 0.52)
    GameTooltip:AddLine(WF.L("Skips this quest in the guide. If it is already active in your log, asks confirmation before abandoning it.",
                             "Omite esta misión de la guía. Si ya la llevas activa, te pide confirmación antes de abandonarla."), 0.90, 0.91, 0.94, true)
    GameTooltip:Show()
end)

btnRadar:SetScript("OnClick", function()
    if WF.RadarFrame then WF.RadarFrame.Toggle() end
end)
btnRadar:HookScript("OnEnter", function(self)
    local p = WF.Theme.Get()
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(WF.L("Open Wayfinder Radar (/wf)", "Abrir Radar Wayfinder (/wf)"), p.accent[1], p.accent[2], p.accent[3])
    GameTooltip:AddLine(WF.L("Switch zones, visual themes, filters, or town services.", "Cambiar de mapa, tema visual, filtros o servicios."), 0.90, 0.91, 0.94, true)
    GameTooltip:Show()
end)

btnExpand:SetScript("OnClick", function()
    if not WF.db then return end
    WF.db.guideExpanded = not WF.db.guideExpanded
    GF.Refresh()
end)
btnExpand:HookScript("OnEnter", function(self)
    local p = WF.Theme.Get()
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(WF.L("Show / Hide next 3 steps", "Mostrar / Ocultar próximos 3 pasos"), p.accent[1], p.accent[2], p.accent[3])
    GameTooltip:AddLine(WF.L("Preview your upcoming steps in this zone.", "Despliega una vista previa de tus próximos pasos."), 0.90, 0.91, 0.94, true)
    GameTooltip:Show()
end)

local function SyncLockIcon()
    local locked = WF.db and WF.db.guideLocked == true
    btnLock.icon:SetTexture(locked and ICON_LOCK or ICON_UNLOCK)
    btnLock:SetActive(locked)
end

btnLock:SetScript("OnClick", function()
    if not WF.db then return end
    WF.db.guideLocked = not WF.db.guideLocked
    SyncLockIcon()
end)
btnLock:HookScript("OnEnter", function(self)
    local p = WF.Theme.Get()
    local locked = WF.db and WF.db.guideLocked == true
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(locked and WF.L("Unlock HUD Position", "Desbloquear posición del HUD") or WF.L("Lock HUD Position", "Bloquear posición del HUD"), p.accent[1], p.accent[2], p.accent[3])
    GameTooltip:AddLine(locked and WF.L("Currently locked. Click to unlock and drag.", "Bloqueado. Haz clic para poder arrastrarlo.")
                                or WF.L("Currently unlocked. Click to lock in place.", "Desbloqueado. Haz clic para fijarlo en su sitio."), 0.90, 0.91, 0.94, true)
    GameTooltip:Show()
end)

-- Center Mission Content
local zoneMeta = frame:CreateFontString(nil, "OVERLAY")
WF.Theme.SetFont(zoneMeta, 10)
zoneMeta:SetPoint("TOPLEFT", vDiv, "TOPRIGHT", 8, 1)
zoneMeta:SetPoint("RIGHT", btnRadar, "LEFT", -6, 0)
zoneMeta:SetJustifyH("LEFT")
zoneMeta:SetWordWrap(false)

-- 2px Zone Progress Micro-Bar
local progBg = frame:CreateTexture(nil, "ARTWORK")
progBg:SetPoint("TOPLEFT", zoneMeta, "BOTTOMLEFT", 0, -3)
progBg:SetPoint("RIGHT", btnRadar, "LEFT", -6, 0)
progBg:SetHeight(2)
progBg:SetColorTexture(0.20, 0.22, 0.28, 0.55)

local progFill = frame:CreateTexture(nil, "OVERLAY")
progFill:SetPoint("TOPLEFT", progBg, "TOPLEFT", 0, 0)
progFill:SetHeight(2)
progFill:SetWidth(2)

local missionTitle = frame:CreateFontString(nil, "OVERLAY")
WF.Theme.SetFont(missionTitle, 13)
missionTitle:SetPoint("TOPLEFT", progBg, "BOTTOMLEFT", 0, -5)
missionTitle:SetPoint("RIGHT", btnRadar, "LEFT", -6, 0)
missionTitle:SetJustifyH("LEFT")
missionTitle:SetWordWrap(true)

local missionDetail = frame:CreateFontString(nil, "OVERLAY")
WF.Theme.SetFont(missionDetail, 11)
missionDetail:SetPoint("TOPLEFT", missionTitle, "BOTTOMLEFT", 0, -3)
missionDetail:SetPoint("RIGHT", btnRadar, "LEFT", -6, 0)
missionDetail:SetJustifyH("LEFT")
missionDetail:SetWordWrap(true)

-- Sleek 1-click Quest Item Button anchored cleanly to bottom-left outside the HUD
local qItemBtn = CreateFrame("Button", "WayfinderQuestItemButton", UIParent, "SecureActionButtonTemplate,BackdropTemplate")
qItemBtn:SetSize(34, 34)
qItemBtn:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", -6, 0)
qItemBtn:SetFrameStrata("MEDIUM")
qItemBtn:RegisterForClicks("AnyUp", "AnyDown")
qItemBtn:Hide()

local qItemIcon = qItemBtn:CreateTexture(nil, "ARTWORK")
qItemIcon:SetPoint("TOPLEFT", qItemBtn, "TOPLEFT", 3, -3)
qItemIcon:SetPoint("BOTTOMRIGHT", qItemBtn, "BOTTOMRIGHT", -3, 3)
qItemIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

local qItemCd = CreateFrame("Cooldown", nil, qItemBtn, "CooldownFrameTemplate")
qItemCd:SetAllPoints(qItemIcon)

qItemBtn:SetScript("OnEnter", function(self)
    if self._link then
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetHyperlink(self._link)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(WF.L("Wayfinder: Click to use quest item", "Wayfinder: Clic para usar objeto de misión"), 0.45, 0.92, 0.60)
        GameTooltip:Show()
    end
end)
qItemBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

local pendingQItemQuest = nil
local function UpdateQuestItemButton(questID)
    if InCombatLockdown and InCombatLockdown() then
        pendingQItemQuest = questID or false
        return
    end
    pendingQItemQuest = nil

    if not (questID and WF.Engine.IsOnQuest(questID) and frame:IsShown()) then
        qItemBtn._link = nil
        qItemBtn:Hide()
        return
    end

    local logIdx = C_QuestLog and C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(questID)
    if not (logIdx and GetQuestLogSpecialItemInfo) then
        qItemBtn._link = nil
        qItemBtn:Hide()
        return
    end

    local link, icon = GetQuestLogSpecialItemInfo(logIdx)
    if not (link and icon) then
        qItemBtn._link = nil
        qItemBtn:Hide()
        return
    end

    local itemID = tonumber(link:match("item:(%d+)"))
    if not itemID then
        qItemBtn._link = nil
        qItemBtn:Hide()
        return
    end

    local p = WF.Theme.Get()
    WF.Theme.StyleBox(qItemBtn, p.header, p.accent, 0.95)
    qItemIcon:SetTexture(icon)
    qItemBtn._link = link
    qItemBtn:SetAttribute("type", "item")
    qItemBtn:SetAttribute("item", "item:" .. itemID)
    if GetQuestLogSpecialItemCooldown then
        local start, dur, enable = GetQuestLogSpecialItemCooldown(logIdx)
        if start and dur and dur > 0 and enable == 1 then
            qItemCd:SetCooldown(start, dur)
        end
    end
    qItemBtn:Show()
end

local qItemRegen = CreateFrame("Frame")
qItemRegen:RegisterEvent("PLAYER_REGEN_ENABLED")
qItemRegen:SetScript("OnEvent", function()
    if pendingQItemQuest ~= nil then
        UpdateQuestItemButton(pendingQItemQuest or nil)
    end
end)

-- Top floating pill: Manual Focus Return OR "While you're here"
local nearPill = CreateFrame("Button", nil, frame, "BackdropTemplate")
nearPill:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, 4)
nearPill:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, 4)
nearPill:SetHeight(21)
nearPill:Hide()

local nearText = nearPill:CreateFontString(nil, "OVERLAY")
WF.Theme.SetFont(nearText, 11)
nearText:SetPoint("LEFT", nearPill, "LEFT", 8, 0)
nearText:SetPoint("RIGHT", nearPill, "RIGHT", -8, 0)
nearText:SetJustifyH("LEFT")
nearText:SetWordWrap(false)

nearPill:SetScript("OnClick", function(self)
    if WF.Nav and WF.Nav.manualTarget then
        WF.Nav.ClearManualTarget()
        WF.Print(WF.L("Returned to automatic route.", "De vuelta a la ruta automática."))
        GF.Refresh()
    elseif self._alert and WF.Services then
        WF.Services.Go(self._alert.service, self._alert.label)
    elseif self._travelFlight and WF.Services then
        WF.Services.Go("flight", WF.L("Flight Master", "Maestro Vuelo"))
    elseif WF.Router and WF.Router.nearby and WF.Router.nearby[1] then
        WF.Nav.SetManualTarget(WF.Router.nearby[1])
        GF.Refresh()
    end
end)
nearPill:SetScript("OnEnter", function(self)
    local p = WF.Theme.Get()
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if WF.Nav and WF.Nav.manualTarget then
        GameTooltip:AddLine(WF.L("Return to Automatic Guide", "Volver a la guía automática"), p.ok[1], p.ok[2], p.ok[3])
        GameTooltip:AddLine(WF.L("Click to cancel your manual destination and resume your normal quest route.",
                                 "Haz clic para cancelar el destino manual y volver a tu ruta normal de misiones."), 0.90, 0.91, 0.94, true)
    elseif self._alert then
        GameTooltip:AddLine(WF.L("Helpful Reminder", "Aviso útil"), 1.0, 0.78, 0.25)
        GameTooltip:AddLine(WF.L("Click to get guided to the nearest NPC for this service. Wayfinder returns to your guide once you finish.",
                                 "Haz clic para que te guiemos al NPC más cercano. Al terminar, Wayfinder vuelve solo a tu guía."), 0.90, 0.91, 0.94, true)
    elseif self._travelFlight then
        GameTooltip:AddLine(WF.L("Take a Flight Path", "Tomar un vuelo"), 0.45, 0.85, 1.0)
        GameTooltip:AddLine(WF.L("Your selected zone is far away. Click to head to the closest Flight Master.",
                                 "La zona elegida está lejos. Haz clic para ir al Maestro de Vuelo más cercano."), 0.90, 0.91, 0.94, true)
    else
        GameTooltip:AddLine(WF.L("Quick Nearby Shortcut", "Atajo cercano"), p.accent[1], p.accent[2], p.accent[3])
        GameTooltip:AddLine(WF.L("This quest or turn-in is right next to you. Click to do it now while you're here!",
                                 "Esta misión o entrega está justo al lado. ¡Haz clic para hacerla de paso!"), 0.90, 0.91, 0.94, true)
    end
    GameTooltip:Show()
end)
nearPill:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- Collapsible Upcoming Steps Drawer (STRICTLY capped at MAX_QUEUE = 3 steps!)
local drawer = CreateFrame("Frame", nil, frame)
drawer:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -4)
drawer:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 0, -4)
drawer:SetHeight(1)
drawer:Hide()

local MAX_QUEUE = 3
local qRows = {}
for i = 1, MAX_QUEUE do
    local row = CreateFrame("Button", nil, drawer, "BackdropTemplate")
    row:SetHeight(23)
    row:SetPoint("LEFT", drawer, "LEFT", 0, 0)
    row:SetPoint("RIGHT", drawer, "RIGHT", 0, 0)

    local bar = row:CreateTexture(nil, "OVERLAY")
    bar:SetPoint("TOPLEFT", row, "TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 1, 1)
    bar:SetWidth(2)
    row.bar = bar

    local title = row:CreateFontString(nil, "OVERLAY")
    WF.Theme.SetFont(title, 11)
    title:SetPoint("LEFT", row, "LEFT", 9, 0)
    title:SetPoint("RIGHT", row, "RIGHT", -46, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    row.title = title

    local coord = row:CreateFontString(nil, "OVERLAY")
    WF.Theme.SetFont(coord, 10)
    coord:SetPoint("RIGHT", row, "RIGHT", -7, 0)
    coord:SetWidth(38)
    coord:SetJustifyH("RIGHT")
    row.coord = coord

    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, btn)
        if not self._step then return end
        if btn == "RightButton" and self._step.questID and self._step.kind == "accept" then
            WF.Router.SkipQuest(self._step.questID)
            WF.Print(WF.L("Skipped: ", "Omitida: ") .. tostring(self._step.title))
        else
            WF.Nav.SetManualTarget(self._step)
            GF.Refresh()
        end
    end)
    row:SetScript("OnEnter", function(self)
        local p = WF.Theme.Get()
        WF.Theme.StyleBox(self, p.cardHover, p.accent, math.max(0.55, WF.Theme.GetOpacity()))
        if self._step then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine(self._step.title or "", p.accent[1], p.accent[2], p.accent[3])
            if self._step.npcName then
                GameTooltip:AddLine("NPC: " .. self._step.npcName, 0.9, 0.9, 0.9)
            end
            GameTooltip:AddLine(WF.L("Left-click: Aim navigation here", "Clic izq: Apuntar navegación aquí"), 0.55, 0.90, 0.65)
            if self._step.kind == "accept" then
                GameTooltip:AddLine(WF.L("Right-click: Skip quest", "Clic der: Omitir misión"), 0.72, 0.72, 0.76)
            end
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function(self)
        local p = WF.Theme.Get()
        WF.Theme.StyleBox(self, p.bg, p.border, WF.Theme.GetOpacity())
        GameTooltip:Hide()
    end)

    row:Hide()
    qRows[i] = row
end

-- Discreet bottom pill: appears ONLY when player carries quests outside the active guide
local offGuideBtn = CreateFrame("Button", nil, frame, "BackdropTemplate")
offGuideBtn:SetHeight(19)
offGuideBtn:Hide()

local offGuideTxt = offGuideBtn:CreateFontString(nil, "OVERLAY")
WF.Theme.SetFont(offGuideTxt, 10)
offGuideTxt:SetPoint("LEFT", offGuideBtn, "LEFT", 8, 0)
offGuideTxt:SetPoint("RIGHT", offGuideBtn, "RIGHT", -8, 0)
offGuideTxt:SetJustifyH("CENTER")
offGuideTxt:SetWordWrap(false)

offGuideBtn:SetScript("OnClick", function(self)
    if self._restoreMapID and WF.Router and WF.Router.ClearSkippedInMap then
        WF.Router.ClearSkippedInMap(self._restoreMapID)
        WF.Print(WF.L("Restored skipped quests in this zone.", "Misiones omitidas restauradas en esta zona."))
    elseif WF.Auto and WF.Auto.PromptAbandonOutsideGuide then
        WF.Auto.PromptAbandonOutsideGuide()
    end
end)
offGuideBtn:SetScript("OnEnter", function(self)
    local p = WF.Theme.Get()
    if self._restoreMapID then
        WF.Theme.StyleBox(self, p.cardHover, p.accent, 0.96)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(WF.L("Restore Skipped Quests", "Restaurar misiones omitidas"), p.accent[1], p.accent[2], p.accent[3])
        GameTooltip:AddLine(WF.L("Click to unskip all skipped quests in this zone and restart the guide.",
                                 "Haz clic para recuperar las misiones omitidas de esta zona y volver a empezar la guía."), 0.90, 0.91, 0.94, true)
        GameTooltip:Show()
        return
    end
    WF.Theme.StyleBox(self, { 0.28, 0.08, 0.09, 0.96 }, p.danger, 0.96)
    local list = WF.Auto and WF.Auto.GetOutsideGuideQuests and WF.Auto.GetOutsideGuideQuests() or {}
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(WF.L("Off-Guide Quests in Your Log", "Misiones fuera de esta guía"), 1.0, 0.55, 0.52)
    GameTooltip:AddLine(WF.L("Click to abandon ONLY these quests and keep your log clean for this zone:",
                             "Haz clic para abandonar SOLO estas misiones y dejar tu registro limpio:"), 0.90, 0.91, 0.94, true)
    GameTooltip:AddLine(" ")
    for i = 1, math.min(#list, 8) do
        local q = list[i]
        if q.ready then
            GameTooltip:AddLine("• " .. tostring(q.title) .. " |cFF44FF66(" .. WF.L("Completed!", "¡Completada!") .. ")|r", 0.95, 0.95, 0.95)
        else
            GameTooltip:AddLine("• " .. tostring(q.title), 0.85, 0.85, 0.88)
        end
    end
    if #list > 8 then
        GameTooltip:AddLine(string.format(WF.L("... and %d more", "... y %d más"), #list - 8), 0.65, 0.68, 0.74)
    end
    GameTooltip:Show()
end)
offGuideBtn:SetScript("OnLeave", function(self)
    local p = WF.Theme.Get()
    local op = math.max(0.55, WF.Theme.GetOpacity())
    if self._restoreMapID then
        WF.Theme.StyleBox(self, { p.bg[1] * 0.65 + p.accent[1] * 0.16, p.bg[2] * 0.65 + p.accent[2] * 0.16, p.bg[3] * 0.65 + p.accent[3] * 0.16, 0.94 }, p.accent, op)
    else
        WF.Theme.StyleBox(self, { p.bg[1] * 0.65 + 0.16, p.bg[2] * 0.65 + 0.03, p.bg[3] * 0.65 + 0.04, 0.92 }, p.danger, op)
    end
    GameTooltip:Hide()
end)

local function GetKindVisual(kind, p)
    if kind == "corpse" then
        return p.danger, "+"
    elseif kind == "service" then
        return { 0.35, 0.88, 0.96, 1.0 }, "@"
    elseif kind == "turnin" then
        return p.ok, "?"
    elseif kind == "accept" then
        return p.accent, "!"
    elseif kind == "objective" then
        return p.warn, "*"
    else
        return p.ok, "OK"
    end
end

-- Live yard distance ticker (10 Hz)
local distAcc = 0
frame:SetScript("OnUpdate", function(_, dt)
    distAcc = distAcc + dt
    if distAcc < 0.12 then return end
    distAcc = 0
    local N = WF.Nav
    if N and N.distance then
        if N.arrived then
            badgeDist:SetText(WF.L("HERE", "AQUÍ"))
        else
            badgeDist:SetText(string.format("%dy", math.floor(N.distance + 0.5)))
        end
    else
        local t = N and N.target
        if t and t.x and t.y then
            badgeDist:SetText(string.format("%.0f,%.0f", t.x, t.y))
        else
            badgeDist:SetText("--")
        end
    end
end)

function GF.ApplyTheme()
    local p = WF.Theme.Get()
    local op = WF.Theme.GetOpacity()
    WF.Theme.StyleBox(frame, p.bg, p.border, op)
    WF.Theme.ApplyArt(bgArt, op)

    vDiv:SetColorTexture(p.border[1], p.border[2], p.border[3], math.max(0.25, op * 0.55))
    zoneMeta:SetTextColor(p.textDim[1], p.textDim[2], p.textDim[3])
    missionTitle:SetTextColor(p.text[1], p.text[2], p.text[3])
    missionDetail:SetTextColor(p.textDim[1], p.textDim[2], p.textDim[3])
    progFill:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 0.95)

    btnRadar:ApplyTheme()
    btnExpand:SetActive(WF.db and WF.db.guideExpanded)
    SyncLockIcon()
    btnSkip:ApplyTheme()

    for i = 1, MAX_QUEUE do
        WF.Theme.StyleBox(qRows[i], p.bg, p.border, op)
        qRows[i].title:SetTextColor(p.text[1], p.text[2], p.text[3])
        qRows[i].coord:SetTextColor(p.textDim[1], p.textDim[2], p.textDim[3])
    end
end

function GF.Refresh()
    local p = WF.Theme.Get()
    local R = WF.Router
    local N = WF.Nav

    if not WF.ZoneIndex.ready then
        rail:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 1.0)
        badgeGlyph:SetText("»")
        badgeGlyph:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
        badgeDist:SetText("...")
        badgeDist:SetTextColor(p.textDim[1], p.textDim[2], p.textDim[3])
        zoneMeta:SetText("WAYFINDER  •  " .. WF.L("STARTING", "INICIANDO"))
        missionTitle:SetText(WF.L("Loading guide...", "Cargando guía..."))
        missionDetail:SetText(WF.L("Preparing routes", "Preparando rutas"))
        local barW = progBg:GetWidth() or 180
        progFill:SetWidth(math.max(12, math.floor(barW * 0.35)))
        nearPill:Hide()
        drawer:Hide()
        offGuideBtn:Hide()
        local titleH = math.max(15, missionTitle:GetStringHeight() or 15)
        local detH = math.max(13, missionDetail:GetStringHeight() or 13)
        frame:SetHeight(math.max(72, math.ceil(46 + titleH + detH)))
        return
    end

    local mapID = R.activeMapID
    local zName = mapID and WF.Data.GetMapName(mapID) or WF.L("NO ZONE SELECTED", "SIN ZONA ACTIVA")
    local ev = R.zoneEval
    local pct = 0
    if ev and ev.total > 0 then
        pct = math.floor((ev.done / ev.total) * 100 + 0.5)
        zoneMeta:SetText(string.format("%s  •  %d/%d (%d%%)  •  %d %s",
            zName:upper(), ev.done, ev.total, pct, ev.avail, WF.L("left", "disp.")))
    else
        zoneMeta:SetText(zName:upper())
    end

    local barMaxW = math.max(10, (progBg:GetWidth() or 180))
    progFill:SetWidth(math.max(2, math.floor(barMaxW * (pct / 100))))

    local cur = (N and N.target) or R.steps[1]
    if cur then
        local col, glyph = GetKindVisual(cur.kind, p)
        rail:SetColorTexture(col[1], col[2], col[3], 1.0)
        badgeGlyph:SetText(glyph)
        badgeGlyph:SetTextColor(col[1], col[2], col[3])
        badgeDist:SetTextColor(p.text[1], p.text[2], p.text[3])

        local lvlTag = cur.level and (" |cFF8E96A4[" .. cur.level .. "]|r") or ""
        local liveTag = cur.isLive and (" |cFF46DCC8" .. WF.L("LIVE", "VIVO") .. "|r") or ""
        missionTitle:SetText((cur.title or "") .. lvlTag .. liveTag)

        local lines = {}
        if cur.kind == "done" then
            lines[1] = cur.note or ""
        elseif cur.kind == "objective" and type(cur.objs) == "table" and #cur.objs > 0 then
            for _, o in ipairs(cur.objs) do
                if o.text and o.text ~= "" then
                    local cHex = o.finished and "55D882" or "D8DCE6"
                    lines[#lines + 1] = "|cFF" .. cHex .. "• " .. o.text .. "|r"
                end
            end
        elseif cur.kind == "corpse" then
            lines[1] = WF.L("Follow the trail back to your body", "Sigue el rastro de vuelta a tu cuerpo")
        elseif cur.kind == "service" then
            lines[1] = WF.L("Click 'MANUAL FOCUS' above to return to guide", "Pulsa 'FOCO MANUAL' arriba para volver a la guía")
        elseif cur.npcName then
            local verb = (cur.kind == "turnin") and WF.L("Return to ", "Entregar a ") or WF.L("Talk to ", "Hablar con ")
            lines[1] = verb .. "|cFFFFFFFF" .. cur.npcName .. "|r"
        end
        if #lines == 0 then
            lines[1] = WF.L("Follow active waypoint", "Sigue el marcador activo")
        end
        missionDetail:SetText(table.concat(lines, "\n"))
    else
        rail:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 0.8)
        badgeGlyph:SetText("WF")
        badgeGlyph:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
        missionTitle:SetText(WF.L("Pick a zone in Radar (/wf)", "Elige una zona en el Radar (/wf)"))
        missionDetail:SetText(WF.L("Click 'WF' on the right to start.", "Pulsa 'WF' a la derecha para empezar."))
    end

    UpdateQuestItemButton(cur and cur.questID or nil)

    local tH = math.max(15, missionTitle:GetStringHeight() or 15)
    local dH = math.max(13, missionDetail:GetStringHeight() or 13)
    frame:SetHeight(math.max(74, math.ceil(50 + tH + dH)))

    -- Top floating pill: Manual Focus > Cross-Continent/Long Travel > Repair/Bags Alert > "While you're here"
    nearPill._alert = nil
    nearPill._travelFlight = nil
    local pMap = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local pCont = WF.Data.GetContinentKey(pMap)
    local tCont = WF.Data.GetContinentKey(mapID)
    local diffCont = (pCont and tCont and pCont ~= tCont)
    local farSameCont = (not diffCont) and N and N.distance and N.distance > 1300 and (pMap ~= mapID)
    local alert = WF.Services and WF.Services.GetAlert and WF.Services.GetAlert() or nil
    local isDead = UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")

    local pillOp = math.max(0.45, WF.Theme.GetOpacity())
    local pillBg = {
        p.bg[1] * 0.65 + p.accent[1] * 0.16,
        p.bg[2] * 0.65 + p.accent[2] * 0.16,
        p.bg[3] * 0.65 + p.accent[3] * 0.16,
        0.94,
    }
    local accHex = WF.Theme.RgbToHex(p.accent)

    if N and N.manualTarget then
        WF.Theme.StyleBox(nearPill, pillBg, p.accent, pillOp)
        nearText:SetTextColor(p.text[1], p.text[2], p.text[3])
        nearText:SetText("|cFF" .. accHex .. WF.L("MANUAL FOCUS", "FOCO MANUAL") .. "|r  •  " .. WF.L("Click to return", "Clic para volver"))
        nearPill:Show()
    elseif diffCont and not isDead then
        local fac = (UnitFactionGroup and UnitFactionGroup("player")) or "Alliance"
        local portHint
        if fac == "Horde" then
            portHint = (tCont == "KAL")
                and WF.L("Zeppelin: Undercity/Grom'gol -> Orgrimmar", "Zepelín: Entrañas/Grom'gol -> Orgrimmar")
                or  WF.L("Zeppelin: Orgrimmar -> Undercity/Grom'gol", "Zepelín: Orgrimmar -> Entrañas/Grom'gol")
        else
            portHint = (tCont == "KAL")
                and WF.L("Boat: Menethil / Booty Bay -> Kalimdor", "Barco: Menethil / Bahía Botín -> Kalimdor")
                or  WF.L("Boat: Theramore / Auberdine / Ratchet -> EK", "Barco: Theramore / Auberdine / Trinquete -> RE")
        end
        WF.Theme.StyleBox(nearPill, pillBg, p.accent, pillOp)
        nearText:SetTextColor(p.text[1], p.text[2], p.text[3])
        nearText:SetText("|cFF" .. accHex .. "»|r " .. portHint)
        nearPill._travelFlight = true
        nearPill:Show()
    elseif farSameCont and not isDead then
        WF.Theme.StyleBox(nearPill, pillBg, p.accent, pillOp)
        nearText:SetTextColor(p.text[1], p.text[2], p.text[3])
        nearText:SetText(string.format(
            "|cFF%s%s (%d yd)|r  •  %s",
            accHex, WF.L("FAR ZONE", "ZONA LEJANA"), math.floor(N.distance + 0.5), WF.L("Click Flight", "Clic Vuelo")
        ))
        nearPill._travelFlight = true
        nearPill:Show()
    elseif alert and not isDead then
        local warnBg = {
            p.bg[1] * 0.70 + p.warn[1] * 0.16,
            p.bg[2] * 0.70 + p.warn[2] * 0.16,
            p.bg[3] * 0.70 + p.warn[3] * 0.16,
            0.94,
        }
        WF.Theme.StyleBox(nearPill, warnBg, p.warn, pillOp)
        nearText:SetTextColor(p.warn[1], p.warn[2], p.warn[3])
        nearText:SetText(alert.text)
        nearPill._alert = alert
        nearPill:Show()
    elseif #R.nearby > 0 then
        WF.Theme.StyleBox(nearPill, pillBg, p.accent, pillOp)
        nearText:SetTextColor(p.text[1], p.text[2], p.text[3])
        local nb = R.nearby[1]
        nearText:SetText(string.format(
            "|cFF%s%s (%dy):|r %s — %s",
            accHex, WF.L("NEARBY", "CERCA"),
            nb.distYards or 0,
            nb.kind == "turnin" and WF.L("Turn in", "Entregar") or WF.L("Accept", "Aceptar"),
            nb.title or ""
        ))
        nearPill:Show()
    else
        nearPill:Hide()
    end

    -- Upcoming queue (capped at MAX_QUEUE = 3 steps!)
    local moreCount = math.max(0, #R.steps - 1)
    local expanded = WF.db and WF.db.guideExpanded == true
    btnExpand:SetActive(expanded)

    if expanded and moreCount > 0 then
        local yOff = 0
        for i = 1, MAX_QUEUE do
            local st = R.steps[i + 1]
            local row = qRows[i]
            if st and st.kind ~= "done" then
                row._step = st
                local col = GetKindVisual(st.kind, p)
                row.bar:SetColorTexture(col[1], col[2], col[3], 0.95)
                row.title:SetText(st.title or "")
                row.coord:SetText((st.x and st.y) and string.format("%.0f,%.0f", st.x, st.y) or "")
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", drawer, "TOPLEFT", 0, -yOff)
                row:SetPoint("TOPRIGHT", drawer, "TOPRIGHT", 0, -yOff)
                row:Show()
                yOff = yOff + 25
            else
                row._step = nil
                row:Hide()
            end
        end
        drawer:SetHeight(math.max(1, yOff))
        drawer:Show()
    else
        drawer:Hide()
    end

    -- Discreet bottom pill: Restore Skipped Quests (when guide ended due to skips) OR Drop Off-Guide Quests
    local skippedHere = (mapID and R.CountSkippedInMap) and R.CountSkippedInMap(mapID) or 0
    local outside = WF.Auto and WF.Auto.GetOutsideGuideQuests and WF.Auto.GetOutsideGuideQuests() or nil
    offGuideBtn._restoreMapID = nil

    if cur and cur.kind == "done" and skippedHere > 0 then
        local op = math.max(0.55, WF.Theme.GetOpacity())
        offGuideBtn._restoreMapID = mapID
        WF.Theme.StyleBox(offGuideBtn, { p.bg[1] * 0.65 + p.accent[1] * 0.16, p.bg[2] * 0.65 + p.accent[2] * 0.16, p.bg[3] * 0.65 + p.accent[3] * 0.16, 0.94 }, p.accent, op)
        offGuideTxt:SetTextColor(p.text[1], p.text[2], p.text[3])
        offGuideTxt:SetText(string.format(
            WF.L("Restore %d skipped %s", "Restaurar %d %s omitidas"),
            skippedHere,
            skippedHere == 1 and WF.L("quest", "misión") or WF.L("quests", "misiones")
        ))
        offGuideBtn:ClearAllPoints()
        offGuideBtn:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -4)
        offGuideBtn:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 0, -4)
        offGuideBtn:Show()
    elseif outside and #outside > 0 then
        local op = math.max(0.55, WF.Theme.GetOpacity())
        WF.Theme.StyleBox(offGuideBtn, { p.bg[1] * 0.65 + 0.16, p.bg[2] * 0.65 + 0.03, p.bg[3] * 0.65 + 0.04, 0.92 }, p.danger, op)
        offGuideTxt:SetTextColor(1.0, 0.70, 0.68)
        offGuideTxt:SetText(string.format(
            WF.L("Drop %d off-guide %s", "Limpiar %d %s fuera de guía"),
            #outside,
            #outside == 1 and WF.L("quest", "misión") or WF.L("quests", "misiones")
        ))
        offGuideBtn:ClearAllPoints()
        if drawer:IsShown() then
            offGuideBtn:SetPoint("TOPLEFT", drawer, "BOTTOMLEFT", 0, -4)
            offGuideBtn:SetPoint("TOPRIGHT", drawer, "BOTTOMRIGHT", 0, -4)
        else
            offGuideBtn:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -4)
            offGuideBtn:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 0, -4)
        end
        offGuideBtn:Show()
    else
        offGuideBtn:Hide()
    end
end

function GF.Toggle()
    if frame:IsShown() then
        frame:Hide()
        if WF.db then WF.db.guideShown = false end
    else
        frame:Show()
        if WF.db then WF.db.guideShown = true end
        GF.Refresh()
    end
end

function GF.ResetPosition()
    frame:ClearAllPoints()
    frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -36, -210)
    if WF.db then WF.db.guidePos = nil end
end

WF.On("DB_READY", function()
    if WF.db and WF.db.guidePos then
        local gp = WF.db.guidePos
        frame:ClearAllPoints()
        frame:SetPoint(gp.pt or "TOPRIGHT", UIParent, gp.relPt or "TOPRIGHT", gp.x or -36, gp.y or -210)
    end
    if WF.db and WF.db.guideShown == false then
        frame:Hide()
    else
        frame:Show()
    end
    GF.ApplyTheme()
    GF.Refresh()
end)

WF.On("THEME_CHANGED", function()
    GF.ApplyTheme()
    GF.Refresh()
end)

-- =============================================================================
-- Epic Zone Completion Celebration Banner
-- =============================================================================
local celebFrame = CreateFrame("Frame", "WayfinderCelebrationBanner", UIParent, "BackdropTemplate")
celebFrame:SetSize(370, 118)
celebFrame:SetPoint("TOP", UIParent, "TOP", 0, -140)
celebFrame:SetFrameStrata("DIALOG")
celebFrame:Hide()

local celebArt = celebFrame:CreateTexture(nil, "BACKGROUND", nil, 1)
celebArt:SetPoint("TOPLEFT", celebFrame, "TOPLEFT", 3, -3)
celebArt:SetPoint("BOTTOMRIGHT", celebFrame, "BOTTOMRIGHT", -3, 3)
celebArt:SetTexCoord(0, 1, 0.2, 0.8)

local celebTop = celebFrame:CreateFontString(nil, "OVERLAY")
WF.Theme.SetFont(celebTop, 11)
celebTop:SetPoint("TOP", celebFrame, "TOP", 0, -12)
celebTop:SetText(WF.L("ZONE MASTERED", "¡MAPA COMPLETADO!"))

local celebTitle = celebFrame:CreateFontString(nil, "OVERLAY")
WF.Theme.SetFont(celebTitle, 17, "OUTLINE")
celebTitle:SetPoint("TOP", celebTop, "BOTTOM", 0, -4)

local celebSub = celebFrame:CreateFontString(nil, "OVERLAY")
WF.Theme.SetFont(celebSub, 11)
celebSub:SetPoint("TOP", celebTitle, "BOTTOM", 0, -5)
celebSub:SetWidth(340)
celebSub:SetJustifyH("CENTER")

local celebNotes = celebFrame:CreateFontString(nil, "OVERLAY")
WF.Theme.SetFont(celebNotes, 10)
celebNotes:SetPoint("TOP", celebSub, "BOTTOM", 0, -6)
celebNotes:SetWidth(344)
celebNotes:SetJustifyH("CENTER")
celebNotes:SetWordWrap(true)

local btnNextZone = WF.Theme.CreateButton(celebFrame, 190, 24, WF.L("Pick Next Zone (/wf)", "Elegir Siguiente Mapa (/wf)"))
btnNextZone:SetPoint("BOTTOM", celebFrame, "BOTTOM", -32, 12)
btnNextZone:SetScript("OnClick", function()
    celebFrame:Hide()
    if WF.RadarFrame then WF.RadarFrame.Toggle() end
end)

local btnDismissCeleb = WF.Theme.CreateButton(celebFrame, 64, 24, WF.L("Close", "Cerrar"))
btnDismissCeleb:SetPoint("LEFT", btnNextZone, "RIGHT", 8, 0)
btnDismissCeleb:SetScript("OnClick", function() celebFrame:Hide() end)

local hadWorkOnMap = {}
local celebratedMap = {}

local function CheckZoneCelebration()
    local R = WF.Router
    local mapID = R and R.activeMapID
    local ev = R and R.zoneEval
    if not (mapID and ev) then return end

    local remaining = (ev.avail or 0) + (ev.active or 0)
    local skippedHere = (R.CountSkippedInMap and R.CountSkippedInMap(mapID)) or 0
    if remaining > 0 then
        hadWorkOnMap[mapID] = true
        celebratedMap[mapID] = nil
    elseif hadWorkOnMap[mapID] and not celebratedMap[mapID] and (ev.done or 0) > 0 and skippedHere == 0 then
        celebratedMap[mapID] = true
        local p = WF.Theme.Get()
        WF.Theme.StyleBox(celebFrame, p.bg, p.accent, 0.96)
        WF.Theme.ApplyArt(celebArt, 0.92)
        celebTop:SetTextColor(p.ok[1], p.ok[2], p.ok[3])
        celebTitle:SetText(WF.Data.GetMapName(mapID))
        celebTitle:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
        celebSub:SetText(string.format(
            WF.L("All available quests completed (%d/%d). Ready for your next adventure!",
                 "¡Todas las misiones completadas (%d/%d)! Listo para tu siguiente zona."),
            ev.done or 0, ev.total or 0
        ))
        celebSub:SetTextColor(p.text[1], p.text[2], p.text[3])

        -- Smart End-of-Zone Summary: ready turn-ins & pre-farmed items to keep
        local notes = {}
        if WF.Auto and WF.Auto.GetZoneCompletionSummary then
            local readyQ, pfItems = WF.Auto.GetZoneCompletionSummary(mapID)
            if #readyQ > 0 then
                local qList = table.concat(readyQ, ", ", 1, math.min(#readyQ, 2))
                if #readyQ > 2 then qList = qList .. " (+" .. (#readyQ - 2) .. ")" end
                notes[#notes + 1] = "|cFF44FF66" .. WF.L("Ready to turn in: ", "Listas para entregar: ") .. qList .. "|r"
            end
            if #pfItems > 0 then
                local parts = {}
                for k = 1, math.min(#pfItems, 3) do
                    parts[#parts + 1] = string.format("%dx %s", pfItems[k].have, pfItems[k].name)
                end
                if #pfItems > 3 then parts[#parts + 1] = "(+" .. (#pfItems - 3) .. ")" end
                notes[#notes + 1] = "|cFFFFD040" .. WF.L("Keep pre-farmed items: ", "Guarda ítems pre-farmeados: ") .. table.concat(parts, ", ") .. "|r"
            end
        end
        if #notes > 0 then
            celebNotes:SetText(table.concat(notes, "\n"))
            celebNotes:Show()
            celebFrame:SetHeight(124 + (#notes * 20))
        else
            celebNotes:SetText("")
            celebNotes:Hide()
            celebFrame:SetHeight(118)
        end

        btnNextZone:SetActive(true, p.accent)
        btnDismissCeleb:ApplyTheme()
        celebFrame:Show()
        if PlaySound and SOUNDKIT and SOUNDKIT.UI_EPICLOOT_TOAST then
            pcall(PlaySound, SOUNDKIT.UI_EPICLOOT_TOAST)
        elseif PlaySound and SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE then
            pcall(PlaySound, SOUNDKIT.IG_QUEST_LIST_COMPLETE)
        end
    end
end

WF.On("ROUTE_UPDATED", function()
    GF.Refresh()
    CheckZoneCelebration()
end)

WF.On("NAV_TARGET_CHANGED", function()
    GF.Refresh()
end)
