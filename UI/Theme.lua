-- =============================================================================
-- Wayfinder // Theme Engine (8 Spectacular Themes + Custom Artwork + Opacity)
--   1. Nebula Void   (Space / Cosmic nebula & stars)
--   2. Toxic Fel     (Radioactive fel-green mist & veins)
--   3. Inferno Core  (Volcanic lava cracks & embers)
--   4. Frostbite     (Glacier ice crystals & frost glow)
--   5. Celestial Sky (Sapphire twilight & golden sunrays)
--   6. Eternal Night (Silver moonlight mist & stars)
--   7. Ghost Clear   (Translucent whisper-glass)
--   8. Pure HUD      (Frameless floating HUD)
-- =============================================================================

local _, WF = ...

local Theme = {}
WF.Theme = Theme

local ART_DIR = "Interface\\AddOns\\Wayfinder\\Media\\Themes\\"

Theme.ORDER = {
    "nebula",
    "toxic",
    "inferno",
    "frost",
    "celestial",
    "moonlight",
    "ghost",
    "hud",
}

Theme.PALETTES = {
    nebula = {
        name       = "Nebula Void",
        nameES     = "Nebulosa",
        art        = ART_DIR .. "nebula.png",
        artAlpha   = 0.62,
        bg         = { 0.045, 0.038, 0.095, 0.94 },
        header     = { 0.032, 0.026, 0.072, 0.88 },
        card       = { 0.085, 0.070, 0.160, 0.78 },
        cardHover  = { 0.135, 0.112, 0.240, 0.90 },
        border     = { 0.440, 0.340, 0.720, 0.85 },
        accent     = { 0.760, 0.560, 1.000, 1.00 }, -- cosmic violet-star
        accentDim  = { 0.500, 0.360, 0.740, 0.85 },
        text       = { 0.960, 0.955, 1.000, 1.00 },
        textDim    = { 0.700, 0.680, 0.840, 1.00 },
        ok         = { 0.360, 0.920, 0.660, 1.00 },
        warn       = { 1.000, 0.720, 0.320, 1.00 },
        danger     = { 0.980, 0.360, 0.460, 1.00 },
        hudMode    = false,
        defaultOp  = 0.94,
    },
    toxic = {
        name       = "Toxic Fel",
        nameES     = "Tóxico Vil",
        art        = ART_DIR .. "toxic.png",
        artAlpha   = 0.58,
        bg         = { 0.032, 0.058, 0.038, 0.94 },
        header     = { 0.022, 0.042, 0.026, 0.88 },
        card       = { 0.055, 0.105, 0.065, 0.78 },
        cardHover  = { 0.090, 0.165, 0.105, 0.90 },
        border     = { 0.240, 0.680, 0.280, 0.85 },
        accent     = { 0.420, 1.000, 0.340, 1.00 }, -- fel radioactive lime
        accentDim  = { 0.240, 0.640, 0.220, 0.85 },
        text       = { 0.940, 1.000, 0.940, 1.00 },
        textDim    = { 0.620, 0.800, 0.640, 1.00 },
        ok         = { 0.480, 1.000, 0.420, 1.00 },
        warn       = { 0.980, 0.780, 0.240, 1.00 },
        danger     = { 0.980, 0.340, 0.340, 1.00 },
        hudMode    = false,
        defaultOp  = 0.94,
    },
    inferno = {
        name       = "Inferno Core",
        nameES     = "Infierno",
        art        = ART_DIR .. "inferno.png",
        artAlpha   = 0.60,
        bg         = { 0.080, 0.032, 0.028, 0.94 },
        header     = { 0.058, 0.022, 0.020, 0.88 },
        card       = { 0.135, 0.055, 0.042, 0.78 },
        cardHover  = { 0.205, 0.085, 0.060, 0.90 },
        border     = { 0.780, 0.320, 0.160, 0.88 },
        accent     = { 1.000, 0.560, 0.180, 1.00 }, -- molten ember orange
        accentDim  = { 0.700, 0.340, 0.120, 0.85 },
        text       = { 1.000, 0.955, 0.920, 1.00 },
        textDim    = { 0.840, 0.660, 0.580, 1.00 },
        ok         = { 0.420, 0.900, 0.480, 1.00 },
        warn       = { 1.000, 0.760, 0.220, 1.00 },
        danger     = { 1.000, 0.320, 0.280, 1.00 },
        hudMode    = false,
        defaultOp  = 0.94,
    },
    frost = {
        name       = "Frostbite",
        nameES     = "Glaciar",
        art        = ART_DIR .. "frost.png",
        artAlpha   = 0.58,
        bg         = { 0.040, 0.075, 0.115, 0.94 },
        header     = { 0.028, 0.055, 0.088, 0.88 },
        card       = { 0.070, 0.128, 0.185, 0.78 },
        cardHover  = { 0.110, 0.195, 0.275, 0.90 },
        border     = { 0.420, 0.760, 0.960, 0.85 },
        accent     = { 0.520, 0.900, 1.000, 1.00 }, -- glacier cyan-ice
        accentDim  = { 0.320, 0.620, 0.780, 0.85 },
        text       = { 0.950, 0.985, 1.000, 1.00 },
        textDim    = { 0.680, 0.840, 0.940, 1.00 },
        ok         = { 0.360, 0.940, 0.680, 1.00 },
        warn       = { 1.000, 0.740, 0.300, 1.00 },
        danger     = { 0.980, 0.380, 0.440, 1.00 },
        hudMode    = false,
        defaultOp  = 0.94,
    },
    celestial = {
        name       = "Celestial Sky",
        nameES     = "Cielo Celeste",
        art        = ART_DIR .. "celestial.png",
        artAlpha   = 0.60,
        bg         = { 0.055, 0.082, 0.145, 0.94 },
        header     = { 0.040, 0.062, 0.112, 0.88 },
        card       = { 0.095, 0.135, 0.220, 0.78 },
        cardHover  = { 0.145, 0.200, 0.310, 0.90 },
        border     = { 0.880, 0.740, 0.360, 0.88 },
        accent     = { 1.000, 0.840, 0.400, 1.00 }, -- radiant sun-gold
        accentDim  = { 0.680, 0.560, 0.260, 0.85 },
        text       = { 0.980, 0.980, 1.000, 1.00 },
        textDim    = { 0.740, 0.820, 0.940, 1.00 },
        ok         = { 0.380, 0.920, 0.620, 1.00 },
        warn       = { 1.000, 0.700, 0.260, 1.00 },
        danger     = { 0.980, 0.380, 0.400, 1.00 },
        hudMode    = false,
        defaultOp  = 0.94,
    },
    moonlight = {
        name       = "Eternal Night",
        nameES     = "Luz de Luna",
        art        = ART_DIR .. "moonlight.png",
        artAlpha   = 0.64,
        bg         = { 0.038, 0.046, 0.078, 0.95 },
        header     = { 0.026, 0.034, 0.058, 0.88 },
        card       = { 0.072, 0.086, 0.138, 0.78 },
        cardHover  = { 0.115, 0.138, 0.210, 0.90 },
        border     = { 0.580, 0.660, 0.860, 0.82 },
        accent     = { 0.820, 0.880, 1.000, 1.00 }, -- silver moonlight
        accentDim  = { 0.520, 0.580, 0.740, 0.85 },
        text       = { 0.955, 0.970, 1.000, 1.00 },
        textDim    = { 0.680, 0.730, 0.860, 1.00 },
        ok         = { 0.380, 0.920, 0.680, 1.00 },
        warn       = { 0.980, 0.720, 0.340, 1.00 },
        danger     = { 0.960, 0.400, 0.460, 1.00 },
        hudMode    = false,
        defaultOp  = 0.95,
    },
    ghost = {
        name       = "Ghost Clear",
        nameES     = "Fantasma",
        art        = nil,
        artAlpha   = 0,
        bg         = { 0.030, 0.035, 0.050, 0.28 },
        header     = { 0.030, 0.035, 0.050, 0.40 },
        card       = { 0.060, 0.070, 0.095, 0.34 },
        cardHover  = { 0.120, 0.140, 0.190, 0.56 },
        border     = { 0.720, 0.780, 0.900, 0.36 },
        accent     = { 0.940, 0.800, 0.420, 1.00 },
        accentDim  = { 0.650, 0.540, 0.280, 0.75 },
        text       = { 0.985, 0.990, 1.000, 1.00 },
        textDim    = { 0.800, 0.840, 0.900, 1.00 },
        ok         = { 0.340, 0.940, 0.580, 1.00 },
        warn       = { 0.980, 0.680, 0.260, 1.00 },
        danger     = { 0.960, 0.380, 0.380, 1.00 },
        hudMode    = false,
        defaultOp  = 0.28,
    },
    hud = {
        name       = "Pure HUD",
        nameES     = "HUD Puro",
        art        = nil,
        artAlpha   = 0,
        bg         = { 0.020, 0.024, 0.032, 0.00 },
        header     = { 0.020, 0.024, 0.032, 0.18 },
        card       = { 0.030, 0.036, 0.050, 0.16 },
        cardHover  = { 0.100, 0.120, 0.160, 0.45 },
        border     = { 0.850, 0.720, 0.350, 0.18 },
        accent     = { 0.960, 0.820, 0.400, 1.00 },
        accentDim  = { 0.700, 0.580, 0.260, 0.70 },
        text       = { 1.000, 1.000, 1.000, 1.00 },
        textDim    = { 0.840, 0.870, 0.920, 1.00 },
        ok         = { 0.360, 0.950, 0.580, 1.00 },
        warn       = { 1.000, 0.700, 0.250, 1.00 },
        danger     = { 0.980, 0.380, 0.380, 1.00 },
        hudMode    = true,
        defaultOp  = 0.05,
    },
}

Theme.BACKDROP_ROUND = {
    bgFile   = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\AddOns\\Wayfinder\\Media\\round_border.png",
    edgeSize = 10,
    insets   = { left = 3, right = 3, top = 3, bottom = 3 },
}

Theme.BACKDROP_ROUND_SM = {
    bgFile   = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\AddOns\\Wayfinder\\Media\\round_border_sm.png",
    edgeSize = 6,
    insets   = { left = 2, right = 2, top = 2, bottom = 2 },
}

Theme.BACKDROP = Theme.BACKDROP_ROUND

function Theme.SetFont(fs, size, flags)
    if not (fs and fs.SetFont) then return end
    local face = _G.STANDARD_TEXT_FONT or "Fonts\\ARIALN.TTF"
    local ok = pcall(fs.SetFont, fs, face, size or 12, flags or "")
    if not ok then
        pcall(fs.SetFont, fs, "Fonts\\ARIALN.TTF", size or 12, flags or "")
    end
    fs:SetShadowColor(0, 0, 0, 0.92)
    fs:SetShadowOffset(1, -1)
end

function Theme.Get()
    local id = (WF.db and WF.db.theme) or "nebula"
    return Theme.PALETTES[id] or Theme.PALETTES.nebula
end

function Theme.GetName(id)
    local p = Theme.PALETTES[id]
    if not p then return tostring(id) end
    return WF.L(p.name, p.nameES)
end

function Theme.GetOpacity()
    local v = WF.db and tonumber(WF.db.bgOpacity)
    if v == nil then return 0.94 end
    return math.max(0, math.min(1, v))
end

function Theme.RgbToHex(c)
    local r = math.floor(math.max(0, math.min(1, (c and c[1]) or 1)) * 255 + 0.5)
    local g = math.floor(math.max(0, math.min(1, (c and c[2]) or 1)) * 255 + 0.5)
    local b = math.floor(math.max(0, math.min(1, (c and c[3]) or 1)) * 255 + 0.5)
    return string.format("%02X%02X%02X", r, g, b)
end

-- Apply bespoke background artwork texture cleanly inside a rounded window
function Theme.ApplyArt(tex, alphaScale)
    if not tex then return end
    local p = Theme.Get()
    local op = alphaScale ~= nil and alphaScale or Theme.GetOpacity()
    if p.art and op > 0.05 then
        tex:SetTexture(p.art)
        tex:SetAlpha((p.artAlpha or 0.55) * op)
        tex:Show()
    else
        tex:Hide()
    end
end

function Theme.StyleBox(frame, bgCol, borderCol, alphaOverride)
    if not frame.SetBackdrop then
        Mixin(frame, BackdropTemplateMixin)
    end
    local h = frame.GetHeight and frame:GetHeight() or 0
    local bd = (h > 0 and h < 42) and Theme.BACKDROP_ROUND_SM or Theme.BACKDROP_ROUND
    if frame._wfBackdrop ~= bd then
        frame._wfBackdrop = bd
        frame:SetBackdrop(bd)
    end
    local op = alphaOverride ~= nil and alphaOverride or Theme.GetOpacity()
    local ba = (bgCol[4] or 1) * op
    local ea = (borderCol[4] or 1) * math.max(0.22, op)
    if Theme.Get().hudMode and op <= 0.08 then
        ba, ea = 0, 0
    end
    frame:SetBackdropColor(bgCol[1], bgCol[2], bgCol[3], ba)
    frame:SetBackdropBorderColor(borderCol[1], borderCol[2], borderCol[3], ea)
end

function Theme.CreateButton(parent, w, h, label)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(w, h)
    btn._active = false

    local txt = btn:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(txt, 11)
    txt:SetPoint("LEFT", btn, "LEFT", 5, 0)
    txt:SetPoint("RIGHT", btn, "RIGHT", -5, 0)
    txt:SetJustifyH("CENTER")
    txt:SetWordWrap(false)
    txt:SetText(label or "")
    btn.label = txt

    btn.ApplyTheme = function(self)
        local p = Theme.Get()
        local acc = self._accent or p.accent
        if self._active then
            Theme.StyleBox(self, { acc[1] * 0.25, acc[2] * 0.25, acc[3] * 0.25, 0.92 }, acc, math.max(0.55, Theme.GetOpacity()))
            self.label:SetTextColor(acc[1], acc[2], acc[3])
        else
            Theme.StyleBox(self, p.card, p.border, math.max(0.45, Theme.GetOpacity()))
            self.label:SetTextColor(p.textDim[1], p.textDim[2], p.textDim[3])
        end
    end

    btn.SetActive = function(self, active, accent)
        self._active = active and true or false
        self._accent = accent
        self:ApplyTheme()
    end

    btn:SetScript("OnEnter", function(self)
        local p = Theme.Get()
        if not self._active then
            Theme.StyleBox(self, p.cardHover, p.accentDim, math.max(0.60, Theme.GetOpacity()))
            self.label:SetTextColor(p.text[1], p.text[2], p.text[3])
        end
    end)
    btn:SetScript("OnLeave", function(self)
        self:ApplyTheme()
    end)

    btn:ApplyTheme()
    return btn
end

function Theme.Select(id)
    if not Theme.PALETTES[id] then return end
    if WF.db then
        WF.db.theme = id
        WF.db.bgOpacity = Theme.PALETTES[id].defaultOp or 0.94
    end
    WF.Emit("THEME_CHANGED")
end

function Theme.SetOpacity(val)
    val = math.max(0, math.min(1, tonumber(val) or 0.94))
    if WF.db then WF.db.bgOpacity = val end
    WF.Emit("THEME_CHANGED")
end

function Theme.Cycle()
    local cur = (WF.db and WF.db.theme) or "nebula"
    local nextIdx = 1
    for i, id in ipairs(Theme.ORDER) do
        if id == cur then
            nextIdx = (i % #Theme.ORDER) + 1
            break
        end
    end
    Theme.Select(Theme.ORDER[nextIdx])
end
