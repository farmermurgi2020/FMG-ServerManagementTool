-- FMG Server Management Tool: drawing kit, a copy of FMG-RNGesus's UI_Kit.lua (owner, 2026-12-12: the season window gets the RNGesus
-- admin panel look, no RNGesus dependency). Keep in step with the RNGesus kit by hand. Generic only: nothing here knows about
-- seasons. Every draw helper takes the ISUIElement it draws on as `ui`.
-- Game calls (client/ISUI/ISUIElement.lua): drawRect :1191, drawRectBorder :1219, drawText :1293,
-- drawTextCentre :1280, drawTextRight :1306, drawTextureScaledAspect :1065, drawTextureAllPoint
-- :1013 (screen coordinates: Java UIElement.DrawTexture(tex, tlx..bly) doesn't add the panel's
-- position, so drawTurned adds getAbsoluteX/Y), setStencilRect :459, clearStencilRect :475.
-- getTexture as client/ISUI/ISBackButtonWheel.lua:32; getTimestampMs as client/Chat/ISChat.lua:469.
-- Item icons as client/ISUI/ISInventoryPane.lua:2307 and client/ISUI/ISEquippedItem.lua:364.
FMGServerManagement = FMGServerManagement or {}
local K = {}
FMGServerManagement.UIKit = K

K.FS, K.FM, K.FL = UIFont.Small, UIFont.Medium, UIFont.Large
K.TM = getTextManager()

-- UI scale with the game's Font Size (owner, 2026-11-27, bug check BUG_UI: Kuma's Enchant window was squashed at a larger
-- font). The panels were designed at Font Size 16px; every kit panel now lays out in those 16px design units and the
-- scale layer (K.scaleUI) multiplies positions and sizes by S = font px / 16, so the whole window grows or shrinks with
-- the font, no cap (owner). The game's Font Size: 16 / 19 / 26 / 33 / 38 px, or "Scale with window height", which
-- getOptionFontSizeReal resolves to one of those from the screen height (decompiled Core.getOptionFontSizeReal: 1-5).
-- Text is drawn in the game's real font (already that much bigger), so K.LS / K.LM / K.LL and K.textW are in design
-- units: the real size / S.
local FONT_PX = { 16, 19, 26, 33, 38 }
local function fontScale()
    local real = 1
    pcall(function() real = getCore():getOptionFontSizeReal() end)
    real = math.max(1, math.min(5, tonumber(real) or 1))
    return FONT_PX[real] / 16, FONT_PX[real]
end
K.S, K.FONT_PX = fontScale()
local S = K.S
K.LS = K.TM:getFontHeight(K.FS) / S
K.LM = K.TM:getFontHeight(K.FM) / S
K.LL = K.TM:getFontHeight(K.FL) / S
local TM, FS = K.TM, K.FS

-- Small helpers ---------------------------------------------------------------------------------
function K.rgb(hex)
    return { tonumber(string.sub(hex, 1, 2), 16) / 255, tonumber(string.sub(hex, 3, 4), 16) / 255,
             tonumber(string.sub(hex, 5, 6), 16) / 255 }
end
function K.now() return getTimestampMs() end
function K.clamp01(x) if x < 0 then return 0 elseif x > 1 then return 1 end return x end
function K.inside(r, x, y) return r and x >= r.x and y >= r.y and x < r.x + r.w and y < r.y + r.h end
function K.lerp(a, b, k) return a + (b - a) * k end
function K.mix(c1, c2, k) return { c1[1] + (c2[1] - c1[1]) * k, c1[2] + (c2[2] - c1[2]) * k, c1[3] + (c2[3] - c1[3]) * k } end
function K.easeOut(p) return 1 - (1 - p) * (1 - p) end
-- Animation progress 0..1 since t0, or nil when not started or finished.
function K.progress(t0, ms, t)
    if not t0 then return nil end
    local p = (t - t0) / ms
    if p >= 1 then return nil end
    return math.max(0, p)
end

-- Shared palette (the mockup's dark look). Panels add their own colours on top with
-- setmetatable({...}, { __index = K.C }).
local rgb = K.rgb
K.C = {
    bg = rgb("1b1e21"), panel = rgb("1b1e21"), panel2 = rgb("23272b"), line = rgb("3a4046"), lineSoft = rgb("2c3136"),
    title = rgb("121416"), rowLine = rgb("22262a"), cur = rgb("262a2e"), tip = rgb("0c0d0e"),
    hoverLine = rgb("6b737b"), overlay = rgb("060708"),
    fg = rgb("e9e6df"), muted = rgb("9aa1a8"), dim = rgb("5f666d"),
    gold = rgb("e9c45c"), goldDark = rgb("b99a46"), barBg = rgb("0d0f10"),
    black = { 0, 0, 0 }, white = { 1, 1, 1 },
}
local C = K.C

-- Upper-cased translation of a fixed key, looked up once.
local upCache = {}
function K.UP(key)
    local s = upCache[key]
    if not s then s = string.upper(getText(key)); upCache[key] = s end
    return s
end

-- Images (media/ui/FMGServerManagement/). A missing file just isn't drawn.
local texCache = {}
function K.img(name)
    local t = texCache[name]
    if t == nil then
        t = getTexture("media/ui/FMGServerManagement/" .. name .. ".png") or false
        texCache[name] = t
    end
    return t or nil
end

function K.icon(ui, name, x, y, w, h, c, a)
    local t = name
    if type(name) == "string" then t = K.img(name) end   -- nil when the picture is missing: draw nothing
    if not t then return end
    c = c or C.white
    ui:drawTextureScaledAspect(t, x, y, w, h, a or 1, c[1], c[2], c[3])
end

-- The item's own inventory icon in its own tint; false when the item has no icon (the caller
-- draws its own fallback).
function K.itemIcon(ui, item, x, y, w, h)
    local tex = item:getTex()
    if not tex then return false end
    ui:drawTextureScaledAspect(tex, x, y, w, h, item:getA(), item:getR(), item:getG(), item:getB())
    return true
end

-- Draws a 64-unit icon image in an s-pixel box at (x, y), turned by deg around (pvx, pvy) and moved
-- by (offx, offy), all in 64-units; sc scales it around the pivot.
function K.drawTurned(ui, name, x, y, s, pvx, pvy, deg, offx, offy, c, a, sc)
    local tex = K.img(name)
    if not tex then return end
    local k = s / 64
    sc = sc or 1
    local rad = math.rad(deg)
    local cs, sn = math.cos(rad), math.sin(rad)
    local px, py = pvx * k, pvy * k
    local gx = ui:getAbsoluteX() + x + (pvx + offx) * k
    local gy = ui:getAbsoluteY() + y + (pvy + offy) * k
    -- corners (0,0) (s,0) (s,s) (0,s) relative to the pivot, scaled and turned
    local x0, y0, x1, y1 = -px * sc, -py * sc, (s - px) * sc, (s - py) * sc
    c = c or C.white
    ui:drawTextureAllPoint(tex,
        gx + x0 * cs - y0 * sn, gy + x0 * sn + y0 * cs,
        gx + x1 * cs - y0 * sn, gy + x1 * sn + y0 * cs,
        gx + x1 * cs - y1 * sn, gy + x1 * sn + y1 * cs,
        gx + x0 * cs - y1 * sn, gy + x0 * sn + y1 * cs,
        c[1], c[2], c[3], a or 1)
end

-- Rectangles and text ---------------------------------------------------------------------------
function K.rect(ui, x, y, w, h, c, a)
    if w > 0 and h > 0 then ui:drawRect(x, y, w, h, a or 1, c[1], c[2], c[3]) end
end
function K.border(ui, x, y, w, h, c, a) ui:drawRectBorder(x, y, w, h, a or 1, c[1], c[2], c[3]) end
function K.text(ui, s, x, y, c, a, font) ui:drawText(s, x, y, c[1], c[2], c[3], a or 1, font or FS) end
function K.textC(ui, s, x, y, c, a, font) ui:drawTextCentre(s, x, y, c[1], c[2], c[3], a or 1, font or FS) end
function K.textR(ui, s, x, y, c, a, font) ui:drawTextRight(s, x, y, c[1], c[2], c[3], a or 1, font or FS) end
function K.textW(s, font) return TM:MeasureStringX(font or FS, s) / S end
local rect = K.rect

-- The scale layer. K.scaleUI(o, name) on a new panel (before initialise / addToUIManager): its draw calls, clip
-- rectangles, mouse position, mouse handlers and size work in design units and reach the game multiplied by S.
-- Positions on screen (getX / setX, dragging) stay in real pixels; o.width / o.height and getWidth / getHeight are design
-- units, K.realW / K.realH give the real size. drawTextureAllPoint takes screen coordinates (getAbsoluteX + design
-- offset), so only the offset from the panel's corner is scaled. When the scaled panel is larger than the screen, the
-- player is told once per session (owner: no cap, a warning instead; K.tooBig).
local DRAW4 = { "drawRect", "drawRectBorder" }                         -- (x, y, w, h, ...)
local DRAWT = { "drawText", "drawTextCentre", "drawTextRight" }         -- (str, x, y, ...)
local function px(v) return math.floor(v * S + 0.5) end
function K.realW(o) return (o.width or 0) * S end
function K.realH(o) return (o.height or 0) * S end
local warned = {}
-- Tells the player once per session that a panel (name) needs w x h real pixels, more than the screen has.
function K.warnOnce(name, w, h)
    if warned[name] then return end
    warned[name] = true
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    local msg = getText("IGUI_FMGSM_UiTooBig", tostring(K.FONT_PX))
    pcall(function()
        local p = getSpecificPlayer(0)
        if p then p:setHaloNote(msg, 255, 190, 90, 600) end
    end)
    print("[FMGServerManagement] " .. name .. " is larger than the screen at Font Size " .. K.FONT_PX .. "px ("
        .. math.floor(w) .. "x" .. math.floor(h) .. " on " .. sw .. "x" .. sh .. ")")
end
function K.tooBig(o)
    local name = o.fmgScaleName
    if not name or warned[name] then return end
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    if K.realW(o) <= sw and K.realH(o) <= sh then return end
    K.warnOnce(name, K.realW(o), K.realH(o))
end
function K.scaleUI(o, name)
    o.fmgScaleName = name
    if S == 1 then
        local setH = o.setHeight
        o.setHeight = function(self, h) setH(self, h); K.tooBig(self) end
        return o
    end
    local base = getmetatable(o) and getmetatable(o).__index or ISUIElement
    local function orig(n) return base[n] or ISUIElement[n] end
    for _, n in ipairs(DRAW4) do
        local f = orig(n)
        o[n] = function(self, x, y, w, h, ...) return f(self, px(x), px(y), px(w), px(h), ...) end
    end
    for _, n in ipairs(DRAWT) do
        local f = orig(n)
        o[n] = function(self, s, x, y, ...) return f(self, s, px(x), px(y), ...) end
    end
    local fScaledAspect = orig("drawTextureScaledAspect")
    o.drawTextureScaledAspect = function(self, t, x, y, w, h, ...) return fScaledAspect(self, t, x * S, y * S, w * S, h * S, ...) end
    local fScaled = orig("drawTextureScaled")
    o.drawTextureScaled = function(self, t, x, y, w, h, ...) return fScaled(self, t, x * S, y * S, w * S, h * S, ...) end
    local fAll = orig("drawTextureAllPoint")
    o.drawTextureAllPoint = function(self, t, x1, y1, x2, y2, x3, y3, x4, y4, ...)
        local ax, ay = self:getAbsoluteX(), self:getAbsoluteY()
        local function sx(v) return ax + (v - ax) * S end
        local function sy(v) return ay + (v - ay) * S end
        return fAll(self, t, sx(x1), sy(y1), sx(x2), sy(y2), sx(x3), sy(y3), sx(x4), sy(y4), ...)
    end
    local fStencil = orig("setStencilRect")
    o.setStencilRect = function(self, x, y, w, h) return fStencil(self, px(x), px(y), px(w), px(h)) end
    local fMX, fMY = orig("getMouseX"), orig("getMouseY")
    o.getMouseX = function(self) return fMX(self) / S end
    o.getMouseY = function(self) return fMY(self) / S end
    for _, n in ipairs({ "onMouseDown", "onMouseUp", "onMouseUpOutside", "onRightMouseDown", "onRightMouseUp", "onMouseDoubleClick" }) do
        local f = base[n]
        if f then o[n] = function(self, x, y, ...) return f(self, (x or 0) / S, (y or 0) / S, ...) end end
    end
    -- size: design units on the Lua side, real pixels on the Java side
    local fSetW, fSetH = orig("setWidth"), orig("setHeight")
    o.setWidth = function(self, w) fSetW(self, w * S); self.width = w; K.tooBig(self) end
    o.setHeight = function(self, h) fSetH(self, h * S); self.height = h; K.tooBig(self) end
    o.getWidth = function(self) return self.width end
    o.getHeight = function(self) return self.height end
    local fInst = orig("instantiate")
    o.instantiate = function(self)
        local w, h = self.width, self.height
        self.width, self.height = w * S, h * S
        fInst(self)
        self.width, self.height = w, h
        K.tooBig(self)
    end
    return o
end

-- Dashed outline (dash px on, gap px off).
function K.dashed(ui, x, y, w, h, c, dash, gap)
    dash, gap = dash or 4, gap or 3
    local step = dash + gap
    for xx = 0, w - 1, step do
        rect(ui, x + xx, y, math.min(dash, w - xx), 1, c)
        rect(ui, x + xx, y + h - 1, math.min(dash, w - xx), 1, c)
    end
    for yy = 0, h - 1, step do
        rect(ui, x, y + yy, 1, math.min(dash, h - yy), c)
        rect(ui, x + w - 1, y + yy, 1, math.min(dash, h - yy), c)
    end
end

-- Rounded shapes ---------------------------------------------------------------------------------
-- Corner mask for a radius r: for each of the corner's r rows, how many pixels at the edge fall
-- outside the quarter circle (a pixel is kept when its centre is inside the circle).
local cornerMask = {}
local function insets(r)
    local mask = cornerMask[r]
    if mask then return mask end
    mask = {}
    for row = 1, r do
        local cy = r - row + 0.5            -- pixel-centre distance from the circle's centre row
        local cut = 0
        for col = 1, r do
            local cx = r - col + 0.5
            if cx * cx + cy * cy > r * r then cut = col else break end
        end
        mask[row] = cut
    end
    cornerMask[r] = mask
    return mask
end

-- Filled rectangle with rounded corners: the corner rows are shortened by the corner mask.
-- squareTop / squareBottom keep that edge's corners square.
function K.roundRect(ui, x, y, w, h, r, c, a, squareTop, squareBottom)
    r = math.min(r, math.floor(math.min(w, h) / 2))
    if r < 1 then rect(ui, x, y, w, h, c, a); return end
    local ins = insets(r)
    local top, bottom = squareTop and 0 or r, squareBottom and 0 or r
    for i = 0, top - 1 do rect(ui, x + ins[i + 1], y + i, w - 2 * ins[i + 1], 1, c, a) end
    for i = 0, bottom - 1 do rect(ui, x + ins[i + 1], y + h - 1 - i, w - 2 * ins[i + 1], 1, c, a) end
    rect(ui, x, y + top, w, h - top - bottom, c, a)
end
local roundRect = K.roundRect

-- Rounded box with a border: border colour underneath, fill inset on top.
function K.roundFrame(ui, x, y, w, h, r, line, fill, a, bw)
    bw = bw or 1
    roundRect(ui, x, y, w, h, r, line, a)
    roundRect(ui, x + bw, y + bw, w - 2 * bw, h - 2 * bw, math.max(0, r - bw), fill, a)
end

-- Rounded outline (no fill): straight edges plus corner runs that follow the same corner mask.
function K.roundBorder(ui, x, y, w, h, r, c, a)
    r = math.min(r, math.floor(math.min(w, h) / 2))
    if r < 1 then K.border(ui, x, y, w, h, c, a); return end
    local ins = insets(r)
    rect(ui, x + r, y, w - 2 * r, 1, c, a)
    rect(ui, x + r, y + h - 1, w - 2 * r, 1, c, a)
    rect(ui, x, y + r, 1, h - 2 * r, c, a)
    rect(ui, x + w - 1, y + r, 1, h - 2 * r, c, a)
    for i = 0, r - 1 do
        local from = ins[i + 1]
        local to = (i == 0) and r or ins[i]
        local len = math.max(1, to - from)
        rect(ui, x + from, y + i, len, 1, c, a)                       -- top left
        rect(ui, x + w - from - len, y + i, len, 1, c, a)             -- top right
        rect(ui, x + from, y + h - 1 - i, len, 1, c, a)               -- bottom left
        rect(ui, x + w - from - len, y + h - 1 - i, len, 1, c, a)     -- bottom right
    end
end

-- Corner radius of bordered buttons, tags, chips and thumbnails, matching the action tiles
-- (owner, 2026-11-17).
K.RADIUS = 3

-- A bordered box with rounded corners: optional fill, then the outline.
function K.box(ui, x, y, w, h, line, fill, a, r)
    r = r or K.RADIUS
    if fill then roundRect(ui, x, y, w, h, r, fill, a) end
    K.roundBorder(ui, x, y, w, h, r, line, a)
end

-- Bands needed so neighbouring bands differ by about one colour step.
local function bandStep(len, c1, c2)
    local diff = math.max(math.abs(c1[1] - c2[1]), math.abs(c1[2] - c2[2]), math.abs(c1[3] - c2[3])) * 255
    return math.max(3, math.floor(len / (diff + 1)))
end

-- Vertical gradient with rounded corners (card faces).
function K.gradV(ui, x, y, w, h, r, c1, c2, a)
    local ins = insets(math.max(1, r))
    local band = bandStep(h, c1, c2)
    local den = math.max(1, h - 1)
    a = a or 1
    local yy = 0
    while yy < h do
        local k, step = 0, band
        if yy < r then k, step = ins[yy + 1], 1
        elseif yy >= h - r then k, step = ins[h - yy], 1
        else step = math.min(step, h - r - yy) end
        step = math.max(1, math.min(step, h - yy))
        local f = yy / den
        if w - 2 * k > 0 then
            ui:drawRect(x + k, y + yy, w - 2 * k, step, a, c1[1] + (c2[1] - c1[1]) * f,
                c1[2] + (c2[2] - c1[2]) * f, c1[3] + (c2[3] - c1[3]) * f)
        end
        yy = yy + step
    end
end

-- Horizontal gradient through evenly spaced colour stops (Wildfire band, XP bar).
function K.gradH(ui, x, y, w, h, stops, a)
    local n = #stops - 1
    local band = math.huge
    for i = 1, n do band = math.min(band, bandStep(w / n, stops[i], stops[i + 1])) end
    a = a or 1
    local xx = 0
    while xx < w do
        local step = math.min(band, w - xx)
        local f = (xx / math.max(1, w - 1)) * n
        local i = math.min(n - 1, math.floor(f))
        local c1, c2, k = stops[i + 1], stops[i + 2], f - i
        ui:drawRect(x + xx, y, step, h, a, c1[1] + (c2[1] - c1[1]) * k, c1[2] + (c2[2] - c1[2]) * k,
            c1[3] + (c2[3] - c1[3]) * k)
        xx = xx + step
    end
end

-- Diamond from 1 px rows, half = rows above the middle row.
function K.diamond(ui, cx, cy, half, c, a)
    for dy = -half, half do
        local hw = half - math.abs(dy)
        rect(ui, cx - hw, cy + dy, hw * 2 + 1, 1, c, a)
    end
end
-- Diamond outline, thick = horizontal width of each edge.
function K.diamondOutline(ui, cx, cy, half, thick, c, a)
    for dy = -half, half do
        local ow = half - math.abs(dy)
        local iw = ow - thick
        if iw < 0 then
            rect(ui, cx - ow, cy + dy, ow * 2 + 1, 1, c, a)
        else
            rect(ui, cx - ow, cy + dy, ow - iw, 1, c, a)
            rect(ui, cx + iw + 1, cy + dy, ow - iw, 1, c, a)
        end
    end
end

-- Small caret from 1 px rows; down = points down.
function K.caret(ui, x, y, down, c, a)
    for i = 0, 3 do
        local row = down and i or (3 - i)
        rect(ui, x + row, y + i, 7 - row * 2, 1, c, a)
    end
end

-- Soft drop shadow: a few widening translucent layers.
function K.soft(ui, x, y, w, h, r, spread, a)
    for i = 1, 4 do
        local s = math.floor(spread * i / 4)
        roundRect(ui, x - s, y - s + math.floor(spread / 2), w + s * 2, h + s * 2, r + s, C.black, a / i)
    end
end

-- Letter-spaced capitals (the mockup's small-caps labels). UTF-8 safe; each string's character
-- offsets are measured once per font and spacing.
local spacedCache = {}
local function layoutSpaced(s, font, sp)
    local byFont = spacedCache[font]
    if not byFont then byFont = {}; spacedCache[font] = byFont end
    local key = sp .. "|" .. s
    local L = byFont[key]
    if L then return L end
    L = { chars = {}, xs = {} }
    local x = 0
    for ch in string.gmatch(s, "[%z\1-\127\194-\244][\128-\191]*") do
        table.insert(L.chars, ch)
        table.insert(L.xs, x)
        x = x + TM:MeasureStringX(font, ch) / S + sp   -- design units (UI scale)
    end
    L.w = math.max(0, x - (#L.chars > 0 and sp or 0))
    byFont[key] = L
    return L
end
function K.spacedW(s, font, sp) return layoutSpaced(s, font or FS, sp).w end
function K.spaced(ui, s, x, y, c, a, font, sp)
    font = font or FS
    local L = layoutSpaced(s, font, sp)
    for i, ch in ipairs(L.chars) do ui:drawText(ch, x + L.xs[i], y, c[1], c[2], c[3], a or 1, font) end
end
function K.spacedC(ui, s, cx, y, c, a, font, sp) K.spaced(ui, s, cx - K.spacedW(s, font, sp) / 2, y, c, a, font, sp) end
function K.spacedR(ui, s, rx, y, c, a, font, sp) K.spaced(ui, s, rx - K.spacedW(s, font, sp), y, c, a, font, sp) end

-- Word wrap (remembered per font, width and text).
local wrapCache = {}
function K.wrap(s, font, maxW)
    s = s or ""
    local byFont = wrapCache[font]
    if not byFont then byFont = {}; wrapCache[font] = byFont end
    local key = maxW .. "|" .. s
    local lines = byFont[key]
    if lines then return lines end
    lines = {}
    local cur = ""
    for word in string.gmatch(s, "%S+") do
        local try = cur == "" and word or (cur .. " " .. word)
        if cur ~= "" and TM:MeasureStringX(font, try) / S > maxW then   -- design units (UI scale)
            table.insert(lines, cur); cur = word
        else
            cur = try
        end
    end
    if cur ~= "" then table.insert(lines, cur) end
    byFont[key] = lines
    return lines
end

-- Trims text with ".." until it fits (remembered per font, width and text).
local fitCache = {}
function K.fit(s, font, maxW)
    local byFont = fitCache[font]
    if not byFont then byFont = {}; fitCache[font] = byFont end
    local key = maxW .. "|" .. s
    local out = byFont[key]
    if out then return out end
    out = s
    if K.textW(s, font) > maxW then
        while #out > 1 and K.textW(out .. "..", font) > maxW do out = string.sub(out, 1, -2) end
        out = out .. ".."
    end
    byFont[key] = out
    return out
end

-- Popups ----------------------------------------------------------------------------------------
-- Position for a w x h popup next to the mouse, kept inside the panel; above the mouse when it
-- would run off the bottom.
function K.popupPos(ui, w, h, mx, my)
    local x = math.min(ui.width - w - 4, math.max(4, mx + 14))
    local y = my + 16
    if y + h > ui.height - 4 then y = my - h - 8 end
    return x, y
end

-- Plain text tooltip next to the mouse.
-- line = optional border colour (an event class tag passes its fading colour; owner, 2026-11-17)
function K.tip(ui, s, mx, my, maxW, line)
    local lines = K.wrap(s, FS, (maxW or 240) - 18)
    local lw = 0
    for _, l in ipairs(lines) do lw = math.max(lw, K.textW(l)) end
    local w, h = lw + 18, #lines * K.LS + 12
    local x, y = K.popupPos(ui, w, h, mx, my)
    K.soft(ui, x, y, w, h, 2, 8, 0.4)
    rect(ui, x, y, w, h, C.tip)
    K.border(ui, x, y, w, h, line or C.line)
    if line then K.border(ui, x + 1, y + 1, w - 2, h - 2, line, 0.5) end
    for i, l in ipairs(lines) do K.text(ui, l, x + 9, y + 6 + (i - 1) * K.LS, C.fg) end
end

-- Floating tooltip (owner, Aura batch D0 notes 2026-12-10): the same tooltip in its own panel at the mouse, always on
-- top, so it is never cut off by the panel that asks for it and draws over other windows (the Enchant drawer's tips stayed
-- inside the drawer, under the Enchant window). Call it every frame while hovering; it hides itself 0.15 s after the last
-- call. It never takes the mouse. Game calls: ISPanel:derive / new, addToUIManager, setAlwaysOnTop
-- (ISUI/ISUIElement.lua:1319), setVisible (:657), javaObject:setConsumeMouseEvents(false) (ISUI/ISSleepingUI.lua:79),
-- getMouseX / getMouseY and getCore():getScreenWidth / getScreenHeight (screen pixels).
local floatTip
local FLOAT_M = 10   -- room around the box for its soft shadow (design units)
function K.floatTip(s, maxW, line)
    if not s or s == "" then return end
    if not floatTip then
        local P = ISPanel:derive("FMGServerManagementFloatTip")
        function P:prerender()
            if K.now() - (self.at or 0) > 150 then self:setVisible(false); return end
            local m, w, h = FLOAT_M, self.boxW, self.boxH
            K.soft(self, m, m, w, h, 2, 8, 0.4)
            rect(self, m, m, w, h, C.tip)
            K.border(self, m, m, w, h, self.line or C.line)
            if self.line then K.border(self, m + 1, m + 1, w - 2, h - 2, self.line, 0.5) end
            for i, l in ipairs(self.lines) do K.text(self, l, m + 9, m + 6 + (i - 1) * K.LS, C.fg) end
        end
        function P:render() end
        floatTip = ISPanel.new(P, 0, 0, 1, 1)
        K.scaleUI(floatTip, "Tooltip")
        floatTip.background = false
        floatTip:initialise()
        floatTip:addToUIManager()
        floatTip:setAlwaysOnTop(true)
        floatTip.javaObject:setConsumeMouseEvents(false)
    end
    local lines = K.wrap(s, FS, (maxW or 240) - 18)
    local lw = 0
    for _, l in ipairs(lines) do lw = math.max(lw, K.textW(l)) end
    local w, h = lw + 18, #lines * K.LS + 12
    local pw, ph = w + FLOAT_M * 2, h + FLOAT_M * 2
    -- next to the mouse (box corner 14 / 16 px off it), flipped left / above when it would leave the screen
    local mx, my = getMouseX(), getMouseY()
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    local rw, rh, m = pw * S, ph * S, FLOAT_M * S
    local x = mx + 14 * S - m
    if x + rw - m > sw - 4 then x = mx - 14 * S - rw + m end
    local y = my + 16 * S - m
    if y + rh - m > sh - 4 then y = my - 8 * S - rh + m end
    floatTip.lines, floatTip.boxW, floatTip.boxH, floatTip.line = lines, w, h, line
    floatTip.at = K.now()
    floatTip:setX(math.floor(math.max(-m, x)))
    floatTip:setY(math.floor(math.max(-m, y)))
    if floatTip.width ~= pw then floatTip:setWidth(pw) end
    if floatTip.height ~= ph then floatTip:setHeight(ph) end
    if not floatTip:getIsVisible() then
        floatTip:setVisible(true)
        floatTip:bringToTop()   -- ISUI/ISUIElement.lua:1548
    end
end

-- Click areas -------------------------------------------------------------------------------------
-- A panel keeps ui.hits = {} (reset at the start of each render) and registers clickable areas
-- while drawing; the last registered (topmost) area that contains the click wins.
function K.hit(ui, x, y, w, h, fn, arg)
    table.insert(ui.hits, { x = x, y = y, w = w, h = h, fn = fn, arg = arg })
end
-- An area that takes clicks and does nothing (stops clicks reaching what's underneath).
function K.block(ui, x, y, w, h) K.hit(ui, x, y, w, h, nil) end
-- Runs the topmost area under (x, y); true when an area took the click.
function K.click(ui, x, y)
    for i = #ui.hits, 1, -1 do
        local h = ui.hits[i]
        if K.inside(h, x, y) then
            if h.fn then h.fn(ui, h.arg) end
            return true
        end
    end
    return false
end

-- Outlined text button; fill = background colour or nil. Returns true while hovered.
function K.button(ui, label, r, mx, my, fn, arg, fill)
    local hover = K.inside(r, mx, my)
    K.box(ui, r.x, r.y, r.w, r.h, hover and C.hoverLine or C.line, fill and (hover and C.panel2 or fill) or nil)
    K.textC(ui, label, r.x + r.w / 2, r.y + math.floor((r.h - K.LS) / 2), hover and C.fg or (fill and C.fg or C.muted))
    if fn then K.hit(ui, r.x, r.y, r.w, r.h, fn, arg) end
    return hover
end

-- Scrolling list ----------------------------------------------------------------------------------
-- State: s = K.newScroll(). Rows are tables with a height field h. The panel forwards its mouse
-- wheel to K.scrollWheel and its onMouseUp / onMouseUpOutside to K.scrollRelease.
function K.newScroll() return { pos = 0, drag = nil } end
function K.listHeight(rows)
    local h = 10
    for _, e in ipairs(rows) do h = h + e.h end
    return h
end
function K.scrollWheel(s, del, step) s.pos = s.pos + (del > 0 and (step or 30) or -(step or 30)) end
function K.scrollRelease(s) if s then s.drag = nil end end
local function onThumb(ui, s) s.drag = { y = ui:getMouseY(), pos = s.pos } end
local function onTrack(ui, arg)
    local s = arg.s
    s.pos = s.pos + (ui:getMouseY() < arg.thumbY and -arg.page or arg.page)
end

-- Draws the visible rows of a list box at (x, y, w, h) (frame drawn by the caller), with a
-- scrollbar on the right when the rows don't fit: drag the handle, or click the track to jump a
-- page. drawRow(ui, row, rect, over, clip, hasBar) draws one row; clip is the part of the row
-- inside the box (use it for the row's click area).
function K.scrollList(ui, s, x, y, w, h, rows, mx, my, drawRow)
    local contentH = K.listHeight(rows)
    local maxScroll = math.max(0, contentH - h)
    local bar
    if maxScroll > 0 then
        local trackH = h - 8
        local thumbH = math.max(20, math.floor(trackH * h / contentH))
        bar = { x = x + w - 9, y = y + 4, w = 5, h = trackH, thumbH = thumbH }
        if s.drag then s.pos = s.drag.pos + (my - s.drag.y) * maxScroll / math.max(1, trackH - thumbH) end
    end
    s.pos = math.max(0, math.min(s.pos, maxScroll))
    -- clicks in the box that miss a row do nothing (registered first, so rows are checked before it)
    K.block(ui, x, y, w, h)
    ui:setStencilRect(x + 1, y + 1, w - 2, h - 2)
    local ry = y + 4 - s.pos
    for _, e in ipairs(rows) do
        if ry + e.h > y and ry < y + h then
            local r = { x = x + 1, y = ry, w = w - 2, h = e.h }
            local top, bottom = math.max(r.y, y), math.min(r.y + r.h, y + h)
            local clip = { x = r.x, y = top, w = r.w, h = bottom - top }
            drawRow(ui, e, r, K.inside(clip, mx, my), clip, bar ~= nil)
        end
        ry = ry + e.h
    end
    ui:clearStencilRect()
    if bar then
        local thumbY = bar.y + math.floor((bar.h - bar.thumbH) * s.pos / maxScroll)
        local thumb = { x = bar.x - 2, y = thumbY, w = bar.w + 4, h = bar.thumbH }
        roundRect(ui, bar.x, bar.y, bar.w, bar.h, 2, C.panel2)
        roundRect(ui, bar.x, thumbY, bar.w, bar.thumbH, 2,
            (s.drag and C.muted) or (K.inside(thumb, mx, my) and C.hoverLine) or C.line)
        K.hit(ui, bar.x - 3, bar.y, bar.w + 6, bar.h, onTrack, { s = s, thumbY = thumbY, page = h - 20 })
        K.hit(ui, thumb.x - 1, thumb.y, thumb.w + 2, thumb.h, onThumb, s)
    end
end

-- List with one row height for long lists (thousands of items): only the rows on screen are visited.
-- drawRow(ui, i, rect, over, clip, hasBar) draws row i (1-based). Same scrollbar as scrollList.
function K.fixedList(ui, s, x, y, w, h, count, rowH, mx, my, drawRow)
    local contentH = count * rowH
    local maxScroll = math.max(0, contentH - h)
    local bar
    if maxScroll > 0 then
        local trackH = h - 8
        local thumbH = math.max(20, math.floor(trackH * h / contentH))
        bar = { x = x + w - 9, y = y + 4, w = 5, h = trackH, thumbH = thumbH }
        if s.drag then s.pos = s.drag.pos + (my - s.drag.y) * maxScroll / math.max(1, trackH - thumbH) end
    end
    s.pos = math.max(0, math.min(s.pos, maxScroll))
    K.block(ui, x, y, w, h)
    ui:setStencilRect(x, y, w, h)
    local first = math.floor(s.pos / rowH) + 1
    local last = math.min(count, math.floor((s.pos + h) / rowH) + 1)
    for i = first, last do
        local ry = y + (i - 1) * rowH - s.pos
        local r = { x = x, y = ry, w = w, h = rowH }
        local top, bottom = math.max(ry, y), math.min(ry + rowH, y + h)
        local clip = { x = x, y = top, w = bar and (w - 12) or w, h = bottom - top }
        drawRow(ui, i, r, K.inside(clip, mx, my), clip, bar ~= nil)
    end
    ui:clearStencilRect()
    if bar then
        local thumbY = bar.y + math.floor((bar.h - bar.thumbH) * s.pos / maxScroll)
        local thumb = { x = bar.x - 2, y = thumbY, w = bar.w + 4, h = bar.thumbH }
        roundRect(ui, bar.x, bar.y, bar.w, bar.h, 2, C.panel2)
        roundRect(ui, bar.x, thumbY, bar.w, bar.thumbH, 2, (s.drag and C.muted) or (K.inside(thumb, mx, my) and C.hoverLine) or C.line)
        K.hit(ui, bar.x - 3, bar.y, bar.w + 6, bar.h, onTrack, { s = s, thumbY = thumbY, page = h - rowH })
        K.hit(ui, thumb.x - 1, thumb.y, thumb.w + 2, thumb.h, onThumb, s)
    end
end

-- Small square tick box; returns its rect.
function K.tick(ui, x, y, on, hover)
    local s = 13
    rect(ui, x, y, s, s, C.bg)
    K.border(ui, x, y, s, s, (on or hover) and C.gold or C.line)
    if on then rect(ui, x + 3, y + 3, s - 6, s - 6, C.gold) end
    return { x = x, y = y, w = s, h = s }
end

-- Round option button; returns its rect.
function K.radio(ui, x, y, on)
    K.border(ui, x, y, 12, 12, on and C.gold or C.line)
    if on then rect(ui, x + 3, y + 3, 6, 6, C.gold) end
    return { x = x, y = y, w = 12, h = 12 }
end

-- On/off switch; returns its rect.
function K.switch(ui, x, y, on)
    local w, h = 30, 16
    roundRect(ui, x, y, w, h, 8, on and C.gold or C.line)
    roundRect(ui, x + 1, y + 1, w - 2, h - 2, 7, on and K.rgb("1d1a10") or C.panel2)
    roundRect(ui, on and (x + w - 13) or (x + 3), y + 3, 10, 10, 5, on and C.gold or C.dim)
    return { x = x, y = y, w = w, h = h }
end

return K
