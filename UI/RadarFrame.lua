-- =============================================================================
-- Wayfinder // RadarFrame (/wf)
-- Complete Control Deck (ALL Magic Magnat features + Wayfinder Hybrid Nav & Themes):
--   * Quest Filters: Green+Yellow / +Orange (+4) / All (+Grey) + Opt/Elites, My-Level Mobs, Auto-Open
--   * Navigation & HUD (6 LED Toggles): 3D Nav, Custom Arrow, Minimap Dots, Auto-Aim Here, Auto-Quest, Hide Blizz Tracker
--   * Live Sliders: "While you're here" Radius (60-500 yd w/ Recommended band) + Background Opacity (0-100%)
--   * 8 Visual Themes (including Ghost Transparent, Pure HUD, Frosted Glass)
--   * Primary & Destructive Actions: Open Current Zone + Abandon Zone (with popup)
--   * 2 Underline Tabs: Map Radar & Active Quests (click to aim directly)
-- =============================================================================

local _, WF = ...

local RF = {}
WF.RadarFrame = RF

local currentTab = "radar" -- "radar" | "active" | "services"

-- Friendly plain-language tooltip helper for every control
local function AttachTip(widget, titleEn, titleEs, descEn, descEs, anchor)
    widget:HookScript("OnEnter", function(self)
        local p = WF.Theme.Get()
        GameTooltip:SetOwner(self, anchor or "ANCHOR_TOP")
        GameTooltip:AddLine(WF.L(titleEn, titleEs), p.accent[1], p.accent[2], p.accent[3])
        if descEn then
            GameTooltip:AddLine(WF.L(descEn, descEs), 0.90, 0.91, 0.94, true)
        end
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- LED Toggle helper (crisp indicator dot + label)
local function CreateLedToggle(parent, w, h, label)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(w, h)
    btn._active = false

    local dotBg = btn:CreateTexture(nil, "ARTWORK")
    dotBg:SetSize(8, 8)
    dotBg:SetPoint("LEFT", btn, "LEFT", 8, 0)
    dotBg:SetColorTexture(0, 0, 0, 0.85)

    local dot = btn:CreateTexture(nil, "OVERLAY")
    dot:SetSize(6, 6)
    dot:SetPoint("CENTER", dotBg, "CENTER", 0, 0)
    btn.dot = dot

    local txt = btn:CreateFontString(nil, "OVERLAY")
    WF.Theme.SetFont(txt, 11)
    txt:SetPoint("LEFT", dotBg, "RIGHT", 6, 0)
    txt:SetPoint("RIGHT", btn, "RIGHT", -5, 0)
    txt:SetJustifyH("LEFT")
    txt:SetWordWrap(false)
    txt:SetText(label)
    btn.label = txt

    btn.ApplyTheme = function(self)
        local p = WF.Theme.Get()
        local acc = self._accent or p.accent
        local op = math.max(0.70, WF.Theme.GetOpacity())
        if self._active then
            WF.Theme.StyleBox(self, { acc[1] * 0.22, acc[2] * 0.22, acc[3] * 0.22, 0.95 }, acc, op)
            self.dot:SetColorTexture(acc[1], acc[2], acc[3], 1.0)
            self.label:SetTextColor(p.text[1], p.text[2], p.text[3])
        else
            WF.Theme.StyleBox(self, p.card, p.border, op)
            self.dot:SetColorTexture(p.border[1], p.border[2], p.border[3], 0.90)
            self.label:SetTextColor(p.textDim[1], p.textDim[2], p.textDim[3])
        end
    end

    btn.SetActive = function(self, active, accent)
        self._active = active and true or false
        self._accent = accent
        self:ApplyTheme()
    end

    btn:SetScript("OnEnter", function(self)
        local p = WF.Theme.Get()
        if not self._active then
            WF.Theme.StyleBox(self, p.cardHover, p.accentDim, 0.95)
            self.label:SetTextColor(p.text[1], p.text[2], p.text[3])
        end
    end)
    btn:SetScript("OnLeave", function(self)
        self:ApplyTheme()
    end)

    btn:ApplyTheme()
    return btn
end

-- Underline Tab helper
local function CreateTab(parent, w, h, text)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(w, h)
    local lbl = btn:CreateFontString(nil, "OVERLAY")
    WF.Theme.SetFont(lbl, 12)
    lbl:SetPoint("LEFT", btn, "LEFT", 4, 2)
    lbl:SetPoint("RIGHT", btn, "RIGHT", -4, 2)
    lbl:SetJustifyH("CENTER")
    lbl:SetWordWrap(false)
    lbl:SetText(text)
    btn.label = lbl

    local line = btn:CreateTexture(nil, "OVERLAY")
    line:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 4, 0)
    line:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -4, 0)
    line:SetHeight(2)
    btn.line = line
    btn._active = false

    btn.SetActive = function(self, active)
        self._active = active and true or false
        local p = WF.Theme.Get()
        if self._active then
            self.line:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 1.0)
            self.label:SetTextColor(p.text[1], p.text[2], p.text[3])
        else
            self.line:SetColorTexture(0, 0, 0, 0)
            self.label:SetTextColor(p.textDim[1], p.textDim[2], p.textDim[3])
        end
    end
    return btn
end

-- Main Window
local frame = CreateFrame("Frame", "WayfinderRadarFrame", UIParent, "BackdropTemplate")
frame:SetSize(530, 676)
frame:SetPoint("CENTER", UIParent, "CENTER", 0, 15)
frame:SetFrameStrata("DIALOG")
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:Hide()

if type(UISpecialFrames) == "table" then
    table.insert(UISpecialFrames, "WayfinderRadarFrame")
end

frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if WF.db then
        local pt, _, relPt, x, y = self:GetPoint()
        WF.db.radarPos = { pt = pt, relPt = relPt, x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
    end
end)

-- Bespoke atmospheric theme artwork layer clipped inside rounded border
local radarArt = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
radarArt:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3)
radarArt:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)

-- Header
local header = CreateFrame("Frame", nil, frame, "BackdropTemplate")
header:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
header:SetHeight(42)

local titleLbl = header:CreateFontString(nil, "OVERLAY")
WF.Theme.SetFont(titleLbl, 15)
titleLbl:SetPoint("TOPLEFT", header, "TOPLEFT", 14, -6)
titleLbl:SetText("WAYFINDER")

local subLbl = header:CreateFontString(nil, "OVERLAY")
WF.Theme.SetFont(subLbl, 10)
subLbl:SetPoint("TOPLEFT", titleLbl, "BOTTOMLEFT", 0, -2)
subLbl:SetText(WF.L("Standalone In-Site Guide  •  v" .. WF.Version, "Guía In-Site Independiente  •  v" .. WF.Version))

local playerBadge = header:CreateFontString(nil, "OVERLAY")
WF.Theme.SetFont(playerBadge, 11)
playerBadge:SetPoint("RIGHT", header, "RIGHT", -42, 0)

local btnClose = WF.Theme.CreateButton(header, 24, 22, "X")
btnClose:SetPoint("RIGHT", header, "RIGHT", -10, 0)
btnClose:SetScript("OnClick", function() frame:Hide() end)

-- Unified Control Deck
local deck = CreateFrame("Frame", nil, frame, "BackdropTemplate")
deck:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 10, -8)
deck:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", -10, -8)
deck:SetHeight(324)

-- SECTION 1: QUEST FILTERS
local secFilters = deck:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
secFilters:SetPoint("TOPLEFT", deck, "TOPLEFT", 10, -7)
secFilters:SetText(WF.L("QUEST FILTERS", "FILTRO DE MISIONES"))

local btnModeNormal = WF.Theme.CreateButton(deck, 160, 22, WF.L("Green + Yellow", "Verdes + Amarillas"))
btnModeNormal:SetPoint("TOPLEFT", secFilters, "BOTTOMLEFT", 0, -4)

local btnModeOrange = WF.Theme.CreateButton(deck, 160, 22, WF.L("+ Orange (+4)", "+ Naranjas (+4)"))
btnModeOrange:SetPoint("LEFT", btnModeNormal, "RIGHT", 5, 0)

local btnModeAll = WF.Theme.CreateButton(deck, 160, 22, WF.L("All (+Grey)", "Completista (+Grises)"))
btnModeAll:SetPoint("LEFT", btnModeOrange, "RIGHT", 5, 0)

local btnElites = CreateLedToggle(deck, 160, 22, WF.L("Opt / Elites", "Opt / Élites"))
btnElites:SetPoint("TOPLEFT", btnModeNormal, "BOTTOMLEFT", 0, -5)

local btnSafeMobs = CreateLedToggle(deck, 160, 22, WF.L("My-level mobs", "Mobs de mi nivel"))
btnSafeMobs:SetPoint("LEFT", btnElites, "RIGHT", 5, 0)

local btnAutoOpen = CreateLedToggle(deck, 160, 22, WF.L("Auto-open zone", "Auto-abrir zona"))
btnAutoOpen:SetPoint("LEFT", btnSafeMobs, "RIGHT", 5, 0)

-- SECTION 2: NAVIGATION, AUTOMATION & HUD (2x3 LED Grid + Here Radius Slider)
local secNav = deck:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
secNav:SetPoint("TOPLEFT", btnElites, "BOTTOMLEFT", 0, -9)
secNav:SetText(WF.L("NAVIGATION, AUTOMATION & HUD", "NAVEGACIÓN, AUTOMATIZACIÓN E INTERFAZ"))

local btnNav3D = CreateLedToggle(deck, 160, 22, WF.L("3D Navigation", "Navegación 3D"))
btnNav3D:SetPoint("TOPLEFT", secNav, "BOTTOMLEFT", 0, -4)

local btnArrow = CreateLedToggle(deck, 160, 22, WF.L("Custom Arrow", "Flecha Custom"))
btnArrow:SetPoint("LEFT", btnNav3D, "RIGHT", 5, 0)

local btnDots = CreateLedToggle(deck, 160, 22, WF.L("Minimap Route", "Ruta Minimapa"))
btnDots:SetPoint("LEFT", btnArrow, "RIGHT", 5, 0)

local btnAutoHere = CreateLedToggle(deck, 160, 22, WF.L("Auto-aim 'Here'", "Auto-flecha 'Cerca'"))
btnAutoHere:SetPoint("TOPLEFT", btnNav3D, "BOTTOMLEFT", 0, -5)

local btnAutoQuest = CreateLedToggle(deck, 160, 22, WF.L("Auto Accept/TurnIn", "Auto-Aceptar/Entr."))
btnAutoQuest:SetPoint("LEFT", btnAutoHere, "RIGHT", 5, 0)

local btnHideBlizz = CreateLedToggle(deck, 160, 22, WF.L("Hide Blizz Tracker", "Ocultar Tracker Blizz"))
btnHideBlizz:SetPoint("LEFT", btnAutoQuest, "RIGHT", 5, 0)
btnHideBlizz:HookScript("OnEnter", function(self)
    local mgr = WF.Auto and WF.Auto.GetBlizzTrackerConflict and WF.Auto.GetBlizzTrackerConflict()
    local p = WF.Theme.Get()
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if mgr then
        GameTooltip:AddLine(WF.L("Tracker managed by: ", "Tracker controlado por: ") .. mgr, 1.0, 0.78, 0.25)
        GameTooltip:AddLine(WF.L("Wayfinder yields automatically so addons never fight over the quest tracker.",
                                 "Wayfinder cede el control automáticamente para evitar conflictos entre addons."), 0.85, 0.85, 0.88, true)
    else
        GameTooltip:AddLine(WF.L("Hide Blizzard Quest Tracker", "Ocultar lista de misiones de Blizzard"), p.accent[1], p.accent[2], p.accent[3])
        GameTooltip:AddLine(WF.L("Hides the default right-side quest list to keep your screen clean while using Wayfinder.",
                                 "Oculta la lista lateral de misiones del juego para dejar tu pantalla más limpia mientras usas Wayfinder."), 0.90, 0.91, 0.94, true)
    end
    GameTooltip:Show()
end)
btnHideBlizz:HookScript("OnLeave", function() GameTooltip:Hide() end)

-- Friendly tooltips for all Quest Filters & Nav/HUD controls
AttachTip(btnModeNormal,
    "Green + Yellow Quests", "Misiones Verdes + Amarillas",
    "Recommended for smooth, safe leveling. Shows quests around your current level.",
    "Recomendado para subir cómodo y sin morir. Muestra misiones ideales para tu nivel actual.")
AttachTip(btnModeOrange,
    "Include Orange Quests (+4)", "Incluir Misiones Naranjas (+4)",
    "Adds quests up to 4 levels above you. More XP, but enemies hit harder.",
    "Añade misiones hasta 4 niveles por encima de ti. Dan más experiencia, pero los enemigos pegan más fuerte.")
AttachTip(btnModeAll,
    "Completionist (All + Grey)", "Completista (Todas + Grises)",
    "Shows every quest in the zone, including easy low-level grey quests.",
    "Muestra todas las misiones del mapa, incluso las fáciles de nivel bajo (grises) si no quieres dejarte ninguna.")
AttachTip(btnElites,
    "Optional & Elite Quests", "Misiones Opcionales y de Élite",
    "Include group, dungeon, or tough elite quests. Turn off if you prefer playing solo.",
    "Incluye misiones de grupo o contra enemigos élite muy fuertes. Déjalo apagado si prefieres jugar solo.")
AttachTip(btnSafeMobs,
    "My-Level Mobs Only", "Solo enemigos de mi nivel",
    "When a quest has several monster areas, always guides you to the safer ones near your level.",
    "Cuando una misión tiene varias zonas de enemigos, te guía siempre a los más seguros de tu nivel.")
AttachTip(btnAutoOpen,
    "Auto-Open Zone Guide", "Abrir zona automáticamente",
    "Automatically switches the guide as soon as you walk into a new leveling zone.",
    "Cambia automáticamente a la guía del mapa nuevo en cuanto entras caminando en él.")
AttachTip(btnNav3D,
    "3D Floating Waypoint", "Diamante 3D en pantalla",
    "Turns on Blizzard's 3D floating diamond that shows your destination and elevation in the world.",
    "Activa el diamante 3D flotante oficial del juego para ver exactamente dónde está tu objetivo en el mundo.")
AttachTip(btnArrow,
    "Wayfinder 3D Arrow", "Flecha de Wayfinder",
    "Shows or hides Wayfinder's custom directional arrow and distance indicator on your screen.",
    "Muestra u oculta la flecha grande de Wayfinder con la distancia y dirección hacia tu siguiente paso.")
AttachTip(btnDots,
    "Minimap Route Trail", "Ruta dibujada en el minimapa",
    "Draws a curved path on your minimap following roads and avoiding cliffs and mountains.",
    "Dibuja el camino en tu minimapa siguiendo carreteras reales y rodeando montañas.")
AttachTip(btnAutoHere,
    "Auto-Aim 'Nearby' Objectives", "Apuntar a objetivos cercanos",
    "Automatically points you to quick turn-ins or quests right next to you so you don't walk back later.",
    "Apunta automáticamente a entregas o misiones que pasan muy cerca de ti para ahorrarte paseos.")
AttachTip(btnAutoQuest,
    "Auto Accept & Turn In", "Aceptar y entregar automático",
    "Automatically accepts and completes guide quests when talking to NPCs. Hold Shift to pause. Never picks rewards for you.",
    "Acepta y entrega misiones de la guía al hablar con NPCs. Mantén Shift pulsado para pausarlo. Nunca elige recompensas por ti.")

-- Live "While you're here" Radius Slider (60 - 500 yd)
local radLabel = deck:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
radLabel:SetPoint("TOPLEFT", btnAutoHere, "BOTTOMLEFT", 0, -9)
radLabel:SetText(WF.L("Here radius:", "Radio 'Cerca':"))

local radSlider = CreateFrame("Slider", "WayfinderHereRadiusSlider", deck, "BackdropTemplate")
radSlider:SetPoint("LEFT", radLabel, "RIGHT", 10, 0)
radSlider:SetSize(220, 14)
radSlider:SetOrientation("HORIZONTAL")
radSlider:SetMinMaxValues(60, 500)
radSlider:SetValueStep(10)
radSlider:SetObeyStepOnDrag(true)
radSlider:EnableMouse(true)

local radTrack = radSlider:CreateTexture(nil, "BACKGROUND")
radTrack:SetPoint("LEFT", radSlider, "LEFT", 0, 0)
radTrack:SetPoint("RIGHT", radSlider, "RIGHT", 0, 0)
radTrack:SetHeight(4)
radTrack:SetColorTexture(0.18, 0.20, 0.26, 0.90)

-- Green recommended band (240 - 340 yd)
local radRec = radSlider:CreateTexture(nil, "ARTWORK")
radRec:SetPoint("LEFT", radSlider, "LEFT", math.floor(220 * ((240 - 60) / 440)), 0)
radRec:SetWidth(math.floor(220 * (100 / 440)))
radRec:SetHeight(4)
radRec:SetColorTexture(0.30, 0.88, 0.56, 0.70)

local radThumb = radSlider:CreateTexture(nil, "OVERLAY")
radThumb:SetSize(12, 12)
radThumb:SetColorTexture(0.90, 0.74, 0.34, 1.0)
radSlider:SetThumbTexture(radThumb)

local radValText = deck:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
radValText:SetPoint("LEFT", radSlider, "RIGHT", 10, 0)
radValText:SetPoint("RIGHT", deck, "RIGHT", -10, 0)
radValText:SetJustifyH("RIGHT")

AttachTip(radSlider,
    "Nearby Alert Distance", "Distancia de aviso 'Cerca'",
    "How close a quest or turn-in must be to pop up as a quick 'While you're here' shortcut. The green band (240-340 yd) is ideal for towns.",
    "A qué distancia te avisa de misiones o entregas cercanas para hacerlas de paso. La franja verde (240-340 yd) es la ideal para pueblos.")

-- 4 Minimap Route Styles Selector
local trailLabel = deck:CreateFontString(nil, "OVERLAY")
WF.Theme.SetFont(trailLabel, 10)
trailLabel:SetPoint("TOPLEFT", radLabel, "BOTTOMLEFT", 0, -9)
trailLabel:SetText(WF.L("MINIMAP ROUTE STYLE", "ESTILO DE RUTA EN MINIMAPA"))

local TRAIL_STYLES = {
    { id = "chevron", en = "Chevrons »",  es = "Chevrons »" },
    { id = "ribbon",  en = "Laser Line",  es = "Cinta Luz"  },
    { id = "diamond", en = "Crystals",    es = "Cristales"  },
    { id = "dash",    en = "Tactical —",  es = "Trazos —"   },
}
local trailBtns = {}
for idx, st in ipairs(TRAIL_STYLES) do
    local b = WF.Theme.CreateButton(deck, 118, 20, WF.L(st.en, st.es))
    b:SetPoint("TOPLEFT", trailLabel, "BOTTOMLEFT", (idx - 1) * 124, -4)
    b._trailId = st.id
    b:SetScript("OnClick", function()
        if WF.db then WF.db.trailStyle = st.id end
        if WF.MinimapTrail then WF.MinimapTrail.Refresh() end
        RF.Refresh()
    end)
    AttachTip(b,
        "Minimap Style: " .. st.en, "Estilo de minimapa: " .. st.es,
        "Changes how the curved route path looks on your minimap right away.",
        "Cambia al instante el diseño visual del camino que ves dibujado en tu minimapa.")
    trailBtns[idx] = b
end

-- SECTION 3: 8 VISUAL THEMES + LIVE OPACITY
local secTheme = deck:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
secTheme:SetPoint("TOPLEFT", trailLabel, "BOTTOMLEFT", 0, -30)
secTheme:SetText(WF.L("VISUAL THEME (8) & TRANSPARENCY", "TEMA VISUAL (8) Y TRANSPARENCIA"))

local themeBtns = {}
for idx, id in ipairs(WF.Theme.ORDER) do
    local col = (idx - 1) % 4
    local row = math.floor((idx - 1) / 4)
    local b = WF.Theme.CreateButton(deck, 118, 20, WF.Theme.GetName(id))
    b:SetPoint("TOPLEFT", secTheme, "BOTTOMLEFT", col * 124, -4 - (row * 23))
    b._themeId = id
    b:SetScript("OnClick", function() WF.Theme.Select(id) end)
    AttachTip(b,
        "Visual Theme: " .. WF.Theme.GetName(id), "Tema visual: " .. WF.Theme.GetName(id),
        "Applies this color palette, artwork, and map marker style to all Wayfinder windows.",
        "Aplica estos colores, fondo y estilo de iconos en el mapa a todas las ventanas de Wayfinder.")
    themeBtns[idx] = b
end

local opLabel = deck:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
opLabel:SetPoint("TOPLEFT", secTheme, "BOTTOMLEFT", 0, -54)
opLabel:SetText(WF.L("Opacity:", "Opacidad:"))

local opSlider = CreateFrame("Slider", "WayfinderOpacitySlider", deck, "BackdropTemplate")
opSlider:SetPoint("LEFT", opLabel, "RIGHT", 8, 0)
opSlider:SetSize(120, 14)
opSlider:SetOrientation("HORIZONTAL")
opSlider:SetMinMaxValues(0, 100)
opSlider:SetValueStep(5)
opSlider:SetObeyStepOnDrag(true)
opSlider:EnableMouse(true)

local opTrack = opSlider:CreateTexture(nil, "BACKGROUND")
opTrack:SetPoint("LEFT", opSlider, "LEFT", 0, 0)
opTrack:SetPoint("RIGHT", opSlider, "RIGHT", 0, 0)
opTrack:SetHeight(4)
opTrack:SetColorTexture(0.18, 0.20, 0.26, 0.90)

local opThumb = opSlider:CreateTexture(nil, "OVERLAY")
opThumb:SetSize(12, 12)
opThumb:SetColorTexture(0.90, 0.74, 0.34, 1.0)
opSlider:SetThumbTexture(opThumb)

local opValText = deck:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
opValText:SetPoint("LEFT", opSlider, "RIGHT", 6, 0)
opValText:SetWidth(34)

-- Live Arrow Size Slider (60% - 200%) right beside Opacity
local arrLabel = deck:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
arrLabel:SetPoint("LEFT", opValText, "RIGHT", 14, 0)
arrLabel:SetText(WF.L("Arrow:", "Flecha:"))

local arrSlider = CreateFrame("Slider", "WayfinderArrowSizeSlider", deck, "BackdropTemplate")
arrSlider:SetPoint("LEFT", arrLabel, "RIGHT", 8, 0)
arrSlider:SetSize(120, 14)
arrSlider:SetOrientation("HORIZONTAL")
arrSlider:SetMinMaxValues(60, 200)
arrSlider:SetValueStep(5)
arrSlider:SetObeyStepOnDrag(true)
arrSlider:EnableMouse(true)

local arrTrack = arrSlider:CreateTexture(nil, "BACKGROUND")
arrTrack:SetPoint("LEFT", arrSlider, "LEFT", 0, 0)
arrTrack:SetPoint("RIGHT", arrSlider, "RIGHT", 0, 0)
arrTrack:SetHeight(4)
arrTrack:SetColorTexture(0.18, 0.20, 0.26, 0.90)

local arrThumb = arrSlider:CreateTexture(nil, "OVERLAY")
arrThumb:SetSize(12, 12)
arrThumb:SetColorTexture(0.90, 0.74, 0.34, 1.0)
arrSlider:SetThumbTexture(arrThumb)

local arrValText = deck:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
arrValText:SetPoint("LEFT", arrSlider, "RIGHT", 6, 0)

AttachTip(opSlider,
    "Background Opacity", "Transparencia del fondo",
    "Slide left for a see-through transparent HUD, or right for a solid background.",
    "Desliza a la izquierda para hacerlo más transparente, o a la derecha para un fondo más sólido.")
AttachTip(arrSlider,
    "Navigation Arrow Size", "Tamaño de la flecha",
    "Makes the floating directional arrow smaller or larger on your screen (60% - 200%).",
    "Hace más pequeña o más grande la flecha que te indica el camino en pantalla (60% - 200%).")

-- Primary & Destructive Action Row inside bottom of deck
local btnOpenCur = WF.Theme.CreateButton(deck, 180, 22, WF.L("Open current zone", "Abrir guía de esta zona"))
btnOpenCur:SetPoint("BOTTOMLEFT", deck, "BOTTOMLEFT", 10, 8)
AttachTip(btnOpenCur,
    "Open Current Zone Guide", "Abrir guía de esta zona",
    "Loads the leveling guide for the exact map where your character is standing right now.",
    "Abre la guía de leveo del mapa exacto en el que está tu personaje ahora mismo.")

local btnToggleHUD = WF.Theme.CreateButton(deck, 134, 22, WF.L("Show/Hide HUD", "Mostrar/Ocultar HUD"))
btnToggleHUD:SetPoint("LEFT", btnOpenCur, "RIGHT", 6, 0)
AttachTip(btnToggleHUD,
    "Show / Hide Guide HUD", "Mostrar / Ocultar caja de guía",
    "Quickly shows or hides the small mission box under your minimap.",
    "Muestra u oculta rápidamente la cajita compacta de la guía que llevas debajo del minimapa.")

local btnAbandon = WF.Theme.CreateButton(deck, 160, 22, WF.L("Abandon zone", "Abandonar zona"))
btnAbandon:SetPoint("BOTTOMRIGHT", deck, "BOTTOMRIGHT", -10, 8)
AttachTip(btnAbandon,
    "Abandon Active Zone Quests", "Abandonar misiones de esta zona",
    "Abandons all active quests you currently have in this zone. Always asks for confirmation first.",
    "Abandona todas las misiones activas que tengas en este mapa. Siempre te pedirá confirmación antes.")

-- TABS ROW (Radar de Mapas | Activas en Zona | Servicios + Sort Toggle)
local tabRadar = CreateTab(frame, 130, 24, WF.L("Map Radar", "Radar de Mapas"))
tabRadar:SetPoint("TOPLEFT", deck, "BOTTOMLEFT", 0, -6)
AttachTip(tabRadar,
    "Map Radar", "Radar de Mapas",
    "Lists all zones sorted from most available quests to fewest so you always know where to level next.",
    "Muestra todos los mapas ordenados de más a menos misiones disponibles para saber siempre dónde ir.")

local tabActive = CreateTab(frame, 128, 24, WF.L("Active Zone", "Activas"))
tabActive:SetPoint("LEFT", tabRadar, "RIGHT", 2, 0)
AttachTip(tabActive,
    "Active Quests in Zone", "Misiones activas en esta zona",
    "Shows the quests you already have in your log for this zone. Click any of them to aim straight there.",
    "Muestra las misiones que ya tienes aceptadas en este mapa. Haz clic en cualquiera para ir directo a ella.")

local tabServices = CreateTab(frame, 102, 24, WF.L("Services", "Servicios"))
tabServices:SetPoint("LEFT", tabActive, "RIGHT", 2, 0)
AttachTip(tabServices,
    "Nearby Town Services", "Servicios cercanos",
    "Need to repair, sell, train skills, or visit the Auction House? Pick a service and Wayfinder guides you there and back.",
    "¿Necesitas reparar, vender, subir profesión o ir a Subasta? Elige un servicio y Wayfinder te lleva y te devuelve a la guía.")

local btnSameCont = WF.Theme.CreateButton(frame, 144, 22, WF.L("My Continent First", "Mi Continente 1º"))
btnSameCont:SetPoint("TOPRIGHT", deck, "BOTTOMRIGHT", 0, -6)
AttachTip(btnSameCont,
    "Prioritize My Continent", "Mi Continente Primero",
    "Keeps zones on your current continent at the top of the list so you avoid unnecessary boat trips.",
    "Coloca primero los mapas de tu continente actual para evitarte viajes largos en barco o zepelín.")

local btnReturnGuide = WF.Theme.CreateButton(frame, 144, 22, WF.L("Return to Guide", "Volver a la Guía"))
btnReturnGuide:SetPoint("TOPRIGHT", deck, "BOTTOMRIGHT", 0, -6)
btnReturnGuide:Hide()
AttachTip(btnReturnGuide,
    "Return to Automatic Guide", "Volver a la guía automática",
    "Cancels your manual destination or service stop and resumes your normal leveling route.",
    "Cancela el destino manual o la parada en un servicio y vuelve al siguiente paso automático de tu guía.")

-- 1-click "Turn in ready (N)" green bar inside the Active tab when quests are ready
local btnTurnInReady = WF.Theme.CreateButton(scrollChild, 466, 26, WF.L("Turn in ready", "Entregar listas"))
btnTurnInReady:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 2, 0)
btnTurnInReady:Hide()
btnTurnInReady:SetScript("OnClick", function(self)
    if self._firstReady then
        WF.Nav.SetManualTarget(self._firstReady)
        if WF.GuideFrame then WF.GuideFrame.Refresh() end
        WF.Print(WF.L("Heading to turn in: ", "Yendo a entregar: ") .. tostring(self._firstReady.title))
        RF.Refresh()
    end
end)

-- Scroll Container
local scrollBg = CreateFrame("Frame", nil, frame, "BackdropTemplate")
scrollBg:SetPoint("TOPLEFT", tabRadar, "BOTTOMLEFT", 0, -4)
scrollBg:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, 32)

local scrollFrame = CreateFrame("ScrollFrame", "WayfinderRadarScroll", scrollBg, "UIPanelScrollFrameTemplate")
scrollFrame:SetPoint("TOPLEFT", scrollBg, "TOPLEFT", 6, -6)
scrollFrame:SetPoint("BOTTOMRIGHT", scrollBg, "BOTTOMRIGHT", -26, 6)

local scrollChild = CreateFrame("Frame", nil, scrollFrame)
scrollChild:SetSize(470, 1)
scrollFrame:SetScrollChild(scrollChild)

-- Footer
local footerLbl = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
footerLbl:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 10)

local btnRefresh = WF.Theme.CreateButton(frame, 86, 22, WF.L("Refresh", "Refrescar"))
btnRefresh:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 6)
AttachTip(btnRefresh,
    "Refresh Quests & Route", "Refrescar misiones y ruta",
    "Recalculates available quests and updates your navigation right away.",
    "Vuelve a comprobar tus misiones disponibles y actualiza la ruta al momento.")

-- Crisp native glowing color dot helper (renders razor-sharp in every WoW font/locale)
local function ColorDot(r, g, b)
    return string.format(
        "|TInterface\\CHARACTERFRAME\\TempPortraitAlphaMask:7:7:0:0:64:64:0:64:0:64:%d:%d:%d|t",
        r, g, b
    )
end
local DOT_ORANGE = ColorDot(255, 136, 40)
local DOT_YELLOW = ColorDot(255, 218, 68)
local DOT_GREEN  = ColorDot(72, 224, 112)
local DOT_GREY   = ColorDot(145, 150, 160)

-- Reusable Row Pool (shared cleanly between Map Radar & Active Quests tabs)
local rowPool = {}
local function GetRow(idx)
    if rowPool[idx] then return rowPool[idx] end
    local row = CreateFrame("Button", nil, scrollChild, "BackdropTemplate")
    row:SetSize(466, 30)

    local tag = row:CreateFontString(nil, "OVERLAY")
    WF.Theme.SetFont(tag, 11)
    tag:SetPoint("LEFT", row, "LEFT", 8, 0)
    tag:SetWidth(34)
    tag:SetJustifyH("CENTER")
    row.tag = tag

    local name = row:CreateFontString(nil, "OVERLAY")
    WF.Theme.SetFont(name, 12)
    name:SetPoint("LEFT", tag, "RIGHT", 4, 0)
    name:SetWidth(158)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    row.name = name

    local mid = row:CreateFontString(nil, "OVERLAY")
    WF.Theme.SetFont(mid, 11)
    mid:SetPoint("LEFT", name, "RIGHT", 4, 0)
    mid:SetWidth(42)
    mid:SetJustifyH("CENTER")
    row.mid = mid

    local actBtn = WF.Theme.CreateButton(row, 54, 20, WF.L("Open", "Abrir"))
    actBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.actBtn = actBtn

    local rightLbl = row:CreateFontString(nil, "OVERLAY")
    WF.Theme.SetFont(rightLbl, 11)
    rightLbl:SetPoint("RIGHT", actBtn, "LEFT", -8, 0)
    rightLbl:SetWidth(94)
    rightLbl:SetJustifyH("RIGHT")
    row.rightLbl = rightLbl

    -- Sleek translucent cyan mini-pill for active quests in this zone
    local activePill = CreateFrame("Frame", nil, row, "BackdropTemplate")
    activePill:SetSize(46, 17)
    activePill:SetPoint("RIGHT", rightLbl, "LEFT", -4, 0)
    WF.Theme.StyleBox(activePill, { 0.06, 0.22, 0.24, 0.85 }, { 0.27, 0.86, 0.78, 0.75 }, 0.95)
    local activeTxt = activePill:CreateFontString(nil, "OVERLAY")
    WF.Theme.SetFont(activeTxt, 10)
    activeTxt:SetPoint("CENTER", 0, 0)
    activeTxt:SetTextColor(0.45, 0.95, 0.88)
    activePill.txt = activeTxt
    activePill:Hide()
    row.activePill = activePill

    row:SetScript("OnClick", function(self)
        -- In Map Radar tab, only the explicit "Open / Abrir" button opens a zone guide.
        if self._activeStep then
            WF.Nav.SetManualTarget(self._activeStep)
            if WF.GuideFrame then WF.GuideFrame.Refresh() end
            WF.Print(WF.L("Aiming at: ", "Apuntando a: ") .. tostring(self._activeStep.title))
        end
    end)
    actBtn:SetScript("OnClick", function()
        if row._ev then
            local targetMap = row._ev.zone.mapID
            local isAlreadyOpen = (WF.Router.activeMapID == targetMap) and _G.WayfinderGuideFrame and _G.WayfinderGuideFrame:IsShown()
            if isAlreadyOpen and WF.Router.CountSkippedInMap and WF.Router.CountSkippedInMap(targetMap) > 0 then
                WF.Router.ClearSkippedInMap(targetMap)
                WF.Print(WF.L("Guide restarted: skipped quests restored.", "Guía reiniciada: misiones omitidas restauradas."))
                RF.Refresh()
                return
            end
            if isAlreadyOpen then
                local msg = string.format(
                    WF.L("The guide for %s is already open.", "La guía de %s ya está abierta."),
                    row._ev.zone.name
                )
                print("|cFFFF4444[Wayfinder]|r |cFFFF5555" .. msg .. "|r")
                if UIErrorsFrame and UIErrorsFrame.AddMessage then
                    UIErrorsFrame:AddMessage(msg, 1.0, 0.28, 0.28)
                end
                return
            end
            WF.Router.SetActiveMap(targetMap)
            if WF.db then WF.db.guideShown = true end
            if _G.WayfinderGuideFrame then _G.WayfinderGuideFrame:Show() end
            RF.Refresh()
        elseif row._activeStep then
            WF.Nav.SetManualTarget(row._activeStep)
            if WF.GuideFrame then WF.GuideFrame.Refresh() end
            WF.Print(WF.L("Aiming at: ", "Apuntando a: ") .. tostring(row._activeStep.title))
        end
    end)

    row:SetScript("OnEnter", function(self)
        local p = WF.Theme.Get()
        WF.Theme.StyleBox(self, p.cardHover, p.accent, 0.96)
        local ev = self._ev
        if ev then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(string.format("%s  [%d-%d]", ev.zone.name, ev.zone.minLevel, ev.zone.maxLevel), p.accent[1], p.accent[2], p.accent[3])
            GameTooltip:AddLine(string.format(
                WF.L("Available: |cFF44FF44%d|r  |  Active: |cFF46DCC8%d|r  |  Done: %d/%d",
                     "Disponibles: |cFF44FF44%d|r  |  Activas: |cFF46DCC8%d|r  |  Hechas: %d/%d"),
                ev.avail, ev.active, ev.done, ev.total
            ), 0.9, 0.9, 0.9)
            if (ev.hiddenOpt + ev.hiddenHigh + ev.hiddenGrey + ev.hiddenPre) > 0 then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(WF.L("Hidden by your filters:", "Ocultas por tus filtros:"), p.accent[1], p.accent[2], p.accent[3])
                GameTooltip:AddLine(string.format("  Opt / Elites: %d", ev.hiddenOpt), 0.8, 0.8, 0.8)
                GameTooltip:AddLine(string.format(WF.L("  High level: %d", "  Nivel alto: %d"), ev.hiddenHigh), 0.8, 0.8, 0.8)
                GameTooltip:AddLine(string.format(WF.L("  Grey: %d", "  Grises: %d"), ev.hiddenGrey), 0.8, 0.8, 0.8)
                GameTooltip:AddLine(string.format(WF.L("  Missing prereq: %d", "  Cadena previa: %d"), ev.hiddenPre), 0.8, 0.8, 0.8)
            end
            if WF.Auto and WF.Auto.GetZoneAuctionBuys then
                local ah = WF.Auto.GetZoneAuctionBuys(ev)
                if ah and #ah > 0 then
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine(WF.L("Suggested AH buys (your quests):", "Subasta recomendada (tus misiones):"), 1.0, 0.82, 0.25)
                    for k = 1, math.min(#ah, 6) do
                        local it = ah[k]
                        local prog = (it.have > 0) and string.format(" |cFF46DCC8(%d/%d)|r", it.have, it.need) or ""
                        GameTooltip:AddLine(string.format("  |cFFFFFFFF%dx %s|r%s", it.short, it.name, prog), 0.92, 0.92, 0.92)
                    end
                    if #ah > 6 then
                        GameTooltip:AddLine(string.format(WF.L("  ... and %d more", "  ... y %d más"), #ah - 6), 0.65, 0.68, 0.74)
                    end
                end
            end
            GameTooltip:Show()
        elseif self._activeStep then
            local st = self._activeStep
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(st.title or "", p.accent[1], p.accent[2], p.accent[3])
            if st.kind == "turnin" then
                GameTooltip:AddLine(WF.L("Status: Ready to turn in!", "Estado: ¡Lista para entregar!"), 0.30, 0.96, 0.52)
            else
                GameTooltip:AddLine(WF.L("Status: In progress", "Estado: En curso"), 1.0, 0.82, 0.30)
            end
            if st.npcName then
                GameTooltip:AddLine("NPC: " .. st.npcName, 0.9, 0.9, 0.9)
            end
            GameTooltip:AddLine(WF.L("Click to point your arrow straight to this quest.", "Haz clic para apuntar la flecha directo a esta misión."), 0.72, 0.82, 0.95, true)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function(self)
        local p = WF.Theme.Get()
        local sel = (self._ev and self._ev.isSelected)
        WF.Theme.StyleBox(self, p.card, sel and p.accent or p.border, 0.88)
        GameTooltip:Hide()
    end)

    rowPool[idx] = row
    return row
end

-- Wire All Controls
local syncingSliders = false
local function UpdateRadiusLabel(v)
    local tag
    if v <= 140 then tag = WF.L("Short", "Corto")
    elseif v <= 230 then tag = WF.L("Std", "Est.")
    elseif v <= 340 then tag = "|cFF44DD88" .. WF.L("Rec", "Rec.") .. "|r"
    else tag = "|cFFFFA844" .. WF.L("Wide", "Ampl.") .. "|r" end
    radValText:SetText(string.format("%d yd (%s)", v, tag))
end

radSlider:SetScript("OnValueChanged", function(_, val)
    local v = math.floor((val + 5) / 10) * 10
    UpdateRadiusLabel(v)
    if not syncingSliders and WF.db then
        WF.db.hereRadius = v
        WF.Router.Rebuild()
    end
end)

opSlider:SetScript("OnValueChanged", function(_, val)
    local pct = math.floor(val + 0.5)
    opValText:SetText(pct .. "%")
    if not syncingSliders then
        WF.Theme.SetOpacity(pct / 100)
    end
end)

arrSlider:SetScript("OnValueChanged", function(_, val)
    local pct = math.floor((val + 2.5) / 5) * 5
    arrValText:SetText(pct .. "%")
    if not syncingSliders and WF.db then
        WF.db.arrowScale = pct / 100
        if WF.Arrow and WF.Arrow.ApplyScale then
            WF.Arrow.ApplyScale()
        end
    end
end)

btnModeNormal:SetScript("OnClick", function() WF.db.mode = "normal"; WF.Router.Rebuild(); RF.Refresh() end)
btnModeOrange:SetScript("OnClick", function() WF.db.mode = "orange"; WF.Router.Rebuild(); RF.Refresh() end)
btnModeAll:SetScript("OnClick", function() WF.db.mode = "all"; WF.Router.Rebuild(); RF.Refresh() end)

btnElites:SetScript("OnClick", function() WF.db.elites = not WF.db.elites; WF.Router.Rebuild(); RF.Refresh() end)
btnSafeMobs:SetScript("OnClick", function() WF.db.safeMobs = not WF.db.safeMobs; WF.Router.Rebuild(); RF.Refresh() end)
btnAutoOpen:SetScript("OnClick", function() WF.db.autoOpenZone = not WF.db.autoOpenZone; RF.Refresh() end)

btnNav3D:SetScript("OnClick", function()
    WF.db.nav3D = not WF.db.nav3D
    if WF.Waypoint3D then WF.Waypoint3D.Apply() end
    RF.Refresh()
end)
btnArrow:SetScript("OnClick", function()
    WF.db.customArrow = not WF.db.customArrow
    if WF.Arrow then WF.Arrow.RefreshVisibility() end
    RF.Refresh()
end)
btnDots:SetScript("OnClick", function()
    WF.db.minimapDots = not WF.db.minimapDots
    if WF.MinimapTrail then WF.MinimapTrail.Refresh() end
    RF.Refresh()
end)
btnAutoHere:SetScript("OnClick", function()
    WF.db.autoAimHere = not WF.db.autoAimHere
    if WF.Nav then WF.Nav.ResolveTarget() end
    RF.Refresh()
end)
btnAutoQuest:SetScript("OnClick", function()
    WF.db.autoQuest = not WF.db.autoQuest
    RF.Refresh()
end)
btnHideBlizz:SetScript("OnClick", function()
    local mgr = WF.Auto and WF.Auto.GetBlizzTrackerConflict and WF.Auto.GetBlizzTrackerConflict()
    if mgr then
        WF.Print(string.format(
            WF.L("%s is already managing Blizzard's quest tracker; Wayfinder yields to avoid conflicts.",
                 "%s ya está controlando el tracker de Blizzard; Wayfinder cede el control para evitar conflictos."),
            mgr
        ))
        return
    end
    WF.db.hideBlizzTracker = not WF.db.hideBlizzTracker
    if WF.Auto then WF.Auto.ApplyHideBlizzTracker(not WF.db.hideBlizzTracker) end
    RF.Refresh()
end)

btnSameCont:SetScript("OnClick", function() WF.db.sameContFirst = not WF.db.sameContFirst; RF.Refresh() end)
btnOpenCur:SetScript("OnClick", function()
    local curMap = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if curMap and WF.ZoneIndex.zones[curMap] then
        local isAlreadyOpen = (WF.Router.activeMapID == curMap) and _G.WayfinderGuideFrame and _G.WayfinderGuideFrame:IsShown()
        if isAlreadyOpen and WF.Router.CountSkippedInMap and WF.Router.CountSkippedInMap(curMap) > 0 then
            WF.Router.ClearSkippedInMap(curMap)
            WF.Print(WF.L("Guide restarted: skipped quests restored.", "Guía reiniciada: misiones omitidas restauradas."))
            RF.Refresh()
            return
        end
        if isAlreadyOpen then
            local msg = string.format(
                WF.L("The guide for %s is already open.", "La guía de %s ya está abierta."),
                WF.Data.GetMapName(curMap)
            )
            print("|cFFFF4444[Wayfinder]|r |cFFFF5555" .. msg .. "|r")
            if UIErrorsFrame and UIErrorsFrame.AddMessage then
                UIErrorsFrame:AddMessage(msg, 1.0, 0.28, 0.28)
            end
            return
        end
        WF.Router.SetActiveMap(curMap)
        if WF.db then WF.db.guideShown = true end
        if _G.WayfinderGuideFrame then _G.WayfinderGuideFrame:Show() end
        RF.Refresh()
    else
        WF.Print(WF.L("Current map has no standalone leveling zone.", "El mapa actual no es una zona de leveo."))
    end
end)
btnToggleHUD:SetScript("OnClick", function() if WF.GuideFrame then WF.GuideFrame.Toggle() end end)
btnAbandon:SetScript("OnClick", function() if WF.Auto then WF.Auto.PromptAbandonActiveZone() end end)
btnRefresh:SetScript("OnClick", function() WF.Router.Rebuild(); RF.Refresh() end)

tabRadar:SetScript("OnClick", function() currentTab = "radar"; RF.Refresh() end)
tabActive:SetScript("OnClick", function() currentTab = "active"; RF.Refresh() end)
tabServices:SetScript("OnClick", function() currentTab = "services"; RF.Refresh() end)
btnReturnGuide:SetScript("OnClick", function()
    if WF.Nav then WF.Nav.ClearManualTarget() end
    if WF.GuideFrame then WF.GuideFrame.Refresh() end
    WF.Print(WF.L("Returned to automatic route.", "De vuelta a la ruta automática."))
    RF.Refresh()
end)

-- Service definitions for the Services tab (2-column clean rounded grid)
local SERVICE_ITEMS = {
    { id = "repair",        en = "Repair",         es = "Reparar" },
    { id = "vendor",        en = "Vendor",         es = "Vendedor" },
    { id = "inn",           en = "Innkeeper",      es = "Posadero" },
    { id = "bank",          en = "Bank",           es = "Banco" },
    { id = "auction",       en = "Auction House",  es = "Subasta" },
    { id = "flight",        en = "Flight Master",  es = "Maestro Vuelo" },
    { id = "class",         en = "Class Trainer",  es = "Maestro Clase" },
    { id = "blacksmithing", en = "Blacksmithing",  es = "Herrería" },
    { id = "tailoring",     en = "Tailoring",      es = "Sastrería" },
    { id = "alchemy",       en = "Alchemy",        es = "Alquimia" },
    { id = "enchanting",    en = "Enchanting",     es = "Encantamiento" },
    { id = "engineering",   en = "Engineering",    es = "Ingeniería" },
    { id = "leatherworking",en = "Leatherworking", es = "Peletería" },
    { id = "mining",        en = "Mining",         es = "Minería" },
    { id = "herbalism",     en = "Herbalism",      es = "Herboristería" },
    { id = "skinning",      en = "Skinning",       es = "Desuello" },
    { id = "firstaid",      en = "First Aid",      es = "Primeros Aux." },
    { id = "cooking",       en = "Cooking",        es = "Cocina" },
    { id = "fishing",       en = "Fishing",        es = "Pesca" },
}

local serviceBtns = {}
for idx, item in ipairs(SERVICE_ITEMS) do
    local col = (idx - 1) % 2
    local rowIdx = math.floor((idx - 1) / 2)
    local b = WF.Theme.CreateButton(scrollChild, 226, 26, WF.L(item.en, item.es))
    b:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 4 + col * 234, -4 - rowIdx * 30)
    b._svc = item
    b:SetScript("OnClick", function()
        if WF.Services then
            WF.Services.Go(item.id, WF.L(item.en, item.es))
            RF.Refresh()
        end
    end)
    AttachTip(b,
        "Find Nearest: " .. item.en, "Buscar más cercano: " .. item.es,
        "Guides you to the closest friendly NPC for this service, and returns to your leveling guide automatically when you're done.",
        "Te guía hasta el NPC amigo más cercano de este servicio y vuelve solo a tu guía cuando termines.",
        "ANCHOR_RIGHT")
    b:Hide()
    serviceBtns[idx] = b
end

function RF.ApplyTheme()
    local p = WF.Theme.Get()
    local op = math.max(0.78, WF.Theme.GetOpacity())
    WF.Theme.StyleBox(frame, p.bg, p.accent, op)
    WF.Theme.ApplyArt(radarArt, op)
    WF.Theme.StyleBox(header, p.header, p.border, op * 0.82)
    WF.Theme.StyleBox(deck, p.header, p.border, op * 0.72)
    WF.Theme.StyleBox(scrollBg, p.header, p.border, op * 0.72)

    titleLbl:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
    subLbl:SetTextColor(p.textDim[1], p.textDim[2], p.textDim[3])
    playerBadge:SetTextColor(p.text[1], p.text[2], p.text[3])
    secFilters:SetTextColor(p.textDim[1], p.textDim[2], p.textDim[3])
    secNav:SetTextColor(p.textDim[1], p.textDim[2], p.textDim[3])
    trailLabel:SetTextColor(p.textDim[1], p.textDim[2], p.textDim[3])
    secTheme:SetTextColor(p.textDim[1], p.textDim[2], p.textDim[3])
    radLabel:SetTextColor(p.textDim[1], p.textDim[2], p.textDim[3])
    radValText:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
    radThumb:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 1.0)
    opLabel:SetTextColor(p.textDim[1], p.textDim[2], p.textDim[3])
    opValText:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
    opThumb:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 1.0)
    arrLabel:SetTextColor(p.textDim[1], p.textDim[2], p.textDim[3])
    arrValText:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
    arrThumb:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 1.0)
    footerLbl:SetTextColor(p.textDim[1], p.textDim[2], p.textDim[3])

    btnClose:ApplyTheme()
    btnOpenCur:SetActive(true, p.accent)
    btnToggleHUD:ApplyTheme()
    btnAbandon:SetActive(false, p.danger)
    WF.Theme.StyleBox(btnAbandon, { 0.22, 0.06, 0.07, 0.94 }, p.danger, 0.94)
    btnAbandon.label:SetTextColor(1.0, 0.68, 0.66)
    btnRefresh:ApplyTheme()
end

function RF.Refresh()
    if not WF.db then return end
    local p = WF.Theme.Get()
    local cfg = WF.db

    local lvl = UnitLevel("player") or 1
    local fac = (UnitFactionGroup and UnitFactionGroup("player")) or ""
    playerBadge:SetText(string.format("%s  •  Lv %d", fac, lvl))

    btnModeNormal:SetActive(cfg.mode == "normal")
    btnModeOrange:SetActive(cfg.mode == "orange")
    btnModeAll:SetActive(cfg.mode == "all")
    btnElites:SetActive(cfg.elites == true)
    btnSafeMobs:SetActive(cfg.safeMobs ~= false)
    btnAutoOpen:SetActive(cfg.autoOpenZone == true)

    btnNav3D:SetActive(cfg.nav3D == true)
    btnArrow:SetActive(cfg.customArrow == true)
    btnDots:SetActive(cfg.minimapDots == true)
    btnAutoHere:SetActive(cfg.autoAimHere ~= false)
    btnAutoQuest:SetActive(cfg.autoQuest ~= false)
    local trkConflict = WF.Auto and WF.Auto.GetBlizzTrackerConflict and WF.Auto.GetBlizzTrackerConflict()
    if trkConflict then
        btnHideBlizz:SetActive(false)
        btnHideBlizz.dot:SetColorTexture(1.0, 0.76, 0.22, 1.0)
    else
        btnHideBlizz:SetActive(cfg.hideBlizzTracker == true)
    end

    btnSameCont:SetActive(cfg.sameContFirst ~= false)
    btnSameCont:SetShown(currentTab == "radar")
    local hasManual = WF.Nav and WF.Nav.manualTarget ~= nil
    btnReturnGuide:SetShown(currentTab ~= "radar" and hasManual)
    if hasManual then btnReturnGuide:SetActive(true, p.ok) end

    local curTrail = cfg.trailStyle or "chevron"
    for _, b in ipairs(trailBtns) do
        b:SetActive(curTrail == b._trailId)
    end

    for _, b in ipairs(themeBtns) do
        b:SetActive(cfg.theme == b._themeId)
    end

    syncingSliders = true
    local rad = tonumber(cfg.hereRadius) or 260
    radSlider:SetValue(rad)
    UpdateRadiusLabel(rad)
    local opPct = math.floor(WF.Theme.GetOpacity() * 100 + 0.5)
    opSlider:SetValue(opPct)
    opValText:SetText(opPct .. "%")
    local arrPct = math.floor((((tonumber(cfg.arrowScale) or 1.25) * 100) + 2.5) / 5) * 5
    arrSlider:SetValue(arrPct)
    arrValText:SetText(arrPct .. "%")
    syncingSliders = false

    local ranked = WF.Router.BuildRankedZones()
    local activeSteps = {}
    local firstReady = nil
    local readyCount = 0
    if WF.Router.steps then
        for _, s in ipairs(WF.Router.steps) do
            if s.kind == "turnin" or s.kind == "objective" then
                activeSteps[#activeSteps + 1] = s
                if s.kind == "turnin" then
                    readyCount = readyCount + 1
                    if not firstReady then firstReady = s end
                end
            end
        end
    end

    tabRadar.label:SetText(string.format("%s (%d)", WF.L("Map Radar", "Radar"), #ranked))
    if readyCount > 0 then
        tabActive.label:SetText(string.format("%s (%d | |cFF44FF66%d!|r)", WF.L("Active", "Activas"), #activeSteps, readyCount))
    else
        tabActive.label:SetText(string.format("%s (%d)", WF.L("Active Zone", "Activas"), #activeSteps))
    end
    tabServices.label:SetText(WF.L("Services", "Servicios"))
    tabRadar:SetActive(currentTab == "radar")
    tabActive:SetActive(currentTab == "active")
    tabServices:SetActive(currentTab == "services")

    btnTurnInReady._firstReady = firstReady
    btnTurnInReady:Hide()

    for _, sb in ipairs(serviceBtns) do
        sb:SetShown(currentTab == "services")
        if currentTab == "services" then
            local isCur = WF.Nav and WF.Nav.manualTarget and WF.Nav.manualTarget.service == sb._svc.id
            sb:SetActive(isCur, p.accent)
        end
    end

    local yOff = 0
    local countShown = 0

    if currentTab == "services" then
        yOff = math.ceil(#SERVICE_ITEMS / 2) * 30 + 8
    elseif currentTab == "radar" then
        for i, ev in ipairs(ranked) do
            countShown = i
            local row = GetRow(i)
            row._ev = ev
            row._activeStep = nil
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 2, -yOff)
            WF.Theme.StyleBox(row, p.card, ev.isSelected and p.accent or p.border, 0.88)

            local cTag = WF.Data.FormatContinentTag(ev.zone.continent)
            row.tag:SetText(ev.sameContinent and ("|cFF" .. WF.Theme.RgbToHex(p.accent) .. cTag .. "|r") or ("|cFF7A8290" .. cTag .. "|r"))

            local pre = ev.isCurrentMap and ("|cFF" .. WF.Theme.RgbToHex(p.ok) .. "• |r") or ""
            row.name:SetText(pre .. ev.zone.name)
            row.name:SetTextColor(p.text[1], p.text[2], p.text[3])

            row.mid:SetText(string.format("%d-%d", ev.zone.minLevel, ev.zone.maxLevel))
            row.mid:SetTextColor(p.textDim[1], p.textDim[2], p.textDim[3])

            if ev.active > 0 then
                row.activePill.txt:SetText(string.format("%d %s", ev.active, WF.L("act", "act")))
                row.activePill:Show()
            else
                row.activePill:Hide()
            end

            local parts = {}
            if ev.orange > 0 then parts[#parts + 1] = DOT_ORANGE .. " |cFFFF9238" .. ev.orange .. "|r" end
            if ev.yellow > 0 then parts[#parts + 1] = DOT_YELLOW .. " |cFFFFDE58" .. ev.yellow .. "|r" end
            if ev.green > 0  then parts[#parts + 1] = DOT_GREEN  .. " |cFF52E57A" .. ev.green  .. "|r" end
            if ev.grey > 0   then parts[#parts + 1] = DOT_GREY   .. " |cFF969CA6" .. ev.grey   .. "|r" end
            row.rightLbl:SetText(#parts > 0 and table.concat(parts, "  ") or "|cFF5A606A—|r")

            row.actBtn.label:SetText(WF.L("Open", "Abrir"))
            row.actBtn:SetActive(ev.isSelected, p.accent)
            row:Show()
            yOff = yOff + 34
        end
    else
        if readyCount > 0 and firstReady then
            btnTurnInReady.label:SetText(string.format(
                WF.L("Turn in ready (%d)  —  %s", "Entregar listas (%d)  —  %s"),
                readyCount, tostring(firstReady.title or "")
            ))
            btnTurnInReady:SetActive(true, p.ok)
            btnTurnInReady:Show()
            yOff = 32
        end
        for i, st in ipairs(activeSteps) do
            countShown = i
            local row = GetRow(i)
            row._ev = nil
            row._activeStep = st
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 2, -yOff)
            local isReady = (st.kind == "turnin")
            WF.Theme.StyleBox(row, p.card, isReady and p.ok or p.border, 0.88)
            row.activePill:Hide()

            row.tag:SetText(isReady and ("|cFF" .. WF.Theme.RgbToHex(p.ok) .. "OK|r") or ("|cFF" .. WF.Theme.RgbToHex(p.warn) .. "OBJ|r"))
            row.name:SetText(st.title or "")
            row.name:SetTextColor(p.text[1], p.text[2], p.text[3])
            row.mid:SetText(st.level and ("Lv " .. st.level) or "")
            row.mid:SetTextColor(p.textDim[1], p.textDim[2], p.textDim[3])
            row.rightLbl:SetText((st.x and st.y) and string.format("%.1f, %.1f", st.x, st.y) or "")
            row.actBtn.label:SetText(WF.L("Aim", "Guiar"))
            row.actBtn:SetActive(isReady, isReady and p.ok or p.accent)
            row:Show()
            yOff = yOff + 34
        end
    end

    for i = countShown + 1, #rowPool do
        rowPool[i]:Hide()
    end
    scrollChild:SetHeight(math.max(1, yOff))

    footerLbl:SetText(string.format(
        WF.L("Zones: %d  •  Data: %s", "Zonas: %d  •  Datos: %s"),
        #ranked, WF.Data.GetProviderName()
    ))
end

function RF.Toggle()
    if frame:IsShown() then
        frame:Hide()
    else
        RF.ApplyTheme()
        RF.Refresh()
        frame:Show()
    end
end

function RF.ResetPosition()
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 15)
    if WF.db then WF.db.radarPos = nil end
end

-- Draggable Minimap Button (Left-click: Radar, Right-click: HUD)
local mmBtn = CreateFrame("Button", "WayfinderMinimapButton", Minimap, "BackdropTemplate")
mmBtn:SetSize(26, 26)
mmBtn:SetFrameStrata("MEDIUM")
mmBtn:SetFrameLevel(8)
mmBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
mmBtn:RegisterForDrag("LeftButton")

local mmLbl = mmBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
mmLbl:SetPoint("CENTER", 0, 0)
mmLbl:SetText("WF")

local function UpdateMinimapPos()
    local angle = math.rad((WF.db and WF.db.minimapAngle) or 215)
    local halfW = (Minimap:GetWidth() or 140) * 0.5 + 6
    local halfH = (Minimap:GetHeight() or 140) * 0.5 + 6
    local cosA, sinA = math.cos(angle), math.sin(angle)
    local x, y
    if _G.GetMinimapShape and _G.GetMinimapShape() == "SQUARE" then
        -- Clamp smoothly along the exact perimeter of a square minimap!
        local scaleX = (math.abs(cosA) > 0.001) and (halfW / math.abs(cosA)) or 9999
        local scaleY = (math.abs(sinA) > 0.001) and (halfH / math.abs(sinA)) or 9999
        local d = math.min(scaleX, scaleY)
        x, y = cosA * d, sinA * d
    else
        x, y = cosA * halfW, sinA * halfH
    end
    mmBtn:ClearAllPoints()
    mmBtn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

mmBtn:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
        local mx, my = Minimap:GetCenter()
        local cx, cy = GetCursorPosition()
        local s = Minimap:GetEffectiveScale()
        cx, cy = cx / s, cy / s
        if WF.db then WF.db.minimapAngle = math.deg(math.atan2(cy - my, cx - mx)) end
        UpdateMinimapPos()
    end)
end)
mmBtn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
mmBtn:SetScript("OnClick", function(_, btn)
    if btn == "RightButton" then
        if WF.GuideFrame then WF.GuideFrame.Toggle() end
    else
        RF.Toggle()
    end
end)
mmBtn:SetScript("OnEnter", function(self)
    local p = WF.Theme.Get()
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("Wayfinder v" .. WF.Version, p.accent[1], p.accent[2], p.accent[3])
    if WF.Router and WF.Router.activeMapID then
        local zName = WF.Data.GetMapName(WF.Router.activeMapID)
        local readyN = 0
        if WF.Router.steps then
            for _, s in ipairs(WF.Router.steps) do
                if s.kind == "turnin" then readyN = readyN + 1 end
            end
        end
        GameTooltip:AddLine(WF.L("Zone: ", "Zona: ") .. zName, 0.82, 0.86, 0.92)
        if readyN > 0 then
            GameTooltip:AddLine(string.format(
                WF.L("Ready to turn in: %d", "Listas para entregar: %d"),
                readyN
            ), 0.30, 0.96, 0.52)
        end
        GameTooltip:AddLine(" ")
    end
    GameTooltip:AddLine(WF.L("Left-click: Radar & Controls (/wf)", "Clic izq: Radar y Controles (/wf)"), 0.9, 0.9, 0.9)
    GameTooltip:AddLine(WF.L("Right-click: Show/Hide Tactical HUD", "Clic der: Mostrar/Ocultar HUD Táctico"), 0.9, 0.9, 0.9)
    GameTooltip:Show()
end)
mmBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

local function StyleMinimapBtn()
    local p = WF.Theme.Get()
    WF.Theme.StyleBox(mmBtn, p.header, p.accent, 0.95)
    mmLbl:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
end

WF.On("DB_READY", function()
    if WF.db and WF.db.radarPos then
        local rp = WF.db.radarPos
        frame:ClearAllPoints()
        frame:SetPoint(rp.pt or "CENTER", UIParent, rp.relPt or "CENTER", rp.x or 0, rp.y or 15)
    end
    UpdateMinimapPos()
    StyleMinimapBtn()
    if WF.db and WF.db.hideMinimap then mmBtn:Hide() else mmBtn:Show() end
    RF.ApplyTheme()
end)

WF.On("THEME_CHANGED", function()
    StyleMinimapBtn()
    RF.ApplyTheme()
    if frame:IsShown() then RF.Refresh() end
end)

WF.On("ROUTE_UPDATED", function()
    if frame:IsShown() then RF.Refresh() end
end)

WF.On("INDEX_READY", function()
    if frame:IsShown() then RF.Refresh() end
end)
