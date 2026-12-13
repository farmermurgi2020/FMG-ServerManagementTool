-- FMG Server Management Tool: the player's game.
--   * Answers the server's "names?" request with English names from this game's translations (the server has none).
--   * Server managers (role capability ChangeAndReloadServerOptions, or access level "admin") get a right-click entry
--     "FMG Server Management" that opens the season window.
-- Admin rights are checked when the menu opens, never at spawn (the role is stale then), and again by the server.
-- Season window (owner, 2026-12-12, Batch 3 notes; mockup approved in the Workbench, Approvals > Season window): the
-- RNGesus admin panel's look, drawn with this mod's copy of the RNGesus UI kit (UI_Kit.lua) and laid out like
-- FMG-RNGesus UI_AdminPanel.lua: tabs in the title bar, gold spaced headings, a list on the left, footer bar.
-- Tabs: Season (seasons list; the running season, a past season or the start form), Events (latest outbox events),
-- Status (every check in one table). Design size 860 x 560 at Font Size 16px, scaled with the font (K.scaleUI).
require "ISUI/ISPanel"
require "ISUI/ISTextEntryBox"
require "FMGServerManagement/Core"
require "FMGServerManagement/UI_Kit"

local SM = FMGServerManagement
local MODULE = SM.MODULE
local K = SM.UIKit

local function L(key, ...)
    local args = { ... }
    for i = 1, #args do args[i] = tostring(args[i]) end
    return getText("IGUI_FMGSM_" .. key, unpack(args))
end

-- names ------------------------------------------------------------------------------------------------------------
local function language()
    local ok, v = pcall(function() return tostring(Translator.getLanguage():name()) end)
    return ok and v or nil
end

local function answerNames(args)
    local out = { ach = {}, items = {}, lang = language() }
    for _, id in ipairs(args.ach or {}) do
        if type(id) == "string" then
            local t = getTextOrNull("IGUI_FMG_RNGesus_AuraAch_" .. id)
            if t then out.ach[id] = { t = t, d = getTextOrNull("IGUI_FMG_RNGesus_AuraDeed_" .. id) } end
        end
    end
    for _, ft in ipairs(args.items or {}) do
        if type(ft) == "string" then
            local ok, n = pcall(getItemNameFromFullType, ft)
            if ok and type(n) == "string" and n ~= "" and n ~= ft then out.items[ft] = n end
        end
    end
    sendClientCommand(getPlayer(), MODULE, "names", out)
end

-- window -----------------------------------------------------------------------------------------------------------
local FS, FM = K.FS, K.FM
local LS, LM = K.LS, K.LM
local rect, text, textC, textR = K.rect, K.text, K.textC, K.textR
local roundRect, roundFrame, spaced, spacedW, spacedR, fit, inside = K.roundRect, K.roundFrame, K.spaced, K.spacedW,
    K.spacedR, K.fit, K.inside
local textW = K.textW

local rgb = K.rgb
local C = setmetatable({
    well = rgb("15181b"), tabOff = rgb("181b1e"), goldInk = rgb("1d1a10"), rowSel = rgb("262a2e"),
    ok = rgb("8fe38f"), bad = rgb("ff8f8f"),
}, { __index = K.C })
local TIER_C = { Normal = rgb("c9c4b8"), Rare = rgb("5ea8ff"), Legendary = rgb("ffbf47"), Mythic = rgb("b87aff") }
local LETTERS = { { "N", "Normal" }, { "R", "Rare" }, { "L", "Legendary" }, { "M", "Mythic" } }

local W, H = 860, 560
local PAD = 12
local TB_H = LS + 18
local FOOT_H = LS + 16
local SIDE = 270
local ROW = LS + 8

-- the player's own game knows the achievement names; the server's English copy is the fallback
local function achName(id, fallback)
    if not id then return "" end
    return getTextOrNull("IGUI_FMG_RNGesus_AuraAch_" .. id) or fallback or id
end
local function zoneText(z)
    z = tonumber(z) or 0
    if z == 0 then return "UTC" end
    return "UTC" .. (z > 0 and "+" or "") .. tostring(z)
end
local function clock(ms)
    if not ms then return "-" end
    local ok, s = pcall(os.date, "%d %b %H:%M", math.floor(ms / 1000))
    return ok and s or "-"
end
local function dot(ui, x, y, c) roundRect(ui, x, y, 8, 8, 4, c) end

local Win = ISPanel:derive("FMGServerManagementWindow")
SM.Window = Win

function Win:new(x, y, w, h)
    local o = ISPanel:new(x, y, w, h)
    setmetatable(o, self)
    self.__index = self
    K.scaleUI(o, "Season window")   -- grows with the game's Font Size (UI_Kit.lua)
    o.background = false
    o.moveWithMouse = true
    o.tab = "season"
    o.sel = nil                     -- Season tab: index into state.history, or "new"
    o.freeFirsts = false
    o.hits = {}
    o:setWantKeyEvents(true)
    return o
end

-- Text boxes: the game's ISTextEntryBox, in real pixels (as UI_AdminPanel.lua newBox / place). The window paints
-- itself in prerender (under the boxes) and shows only the boxes placed this frame.
local function newBox(panel, w, placeholder)
    local b = ISTextEntryBox:new("", 0, 0, w * K.S, (LS + 8) * K.S)
    b:initialise()
    b:instantiate()
    b.backgroundColor = { r = C.well[1], g = C.well[2], b = C.well[3], a = 1 }
    b.borderColor = { r = C.line[1], g = C.line[2], b = C.line[3], a = 1 }
    if placeholder then pcall(function() b.javaObject:setPlaceholderText(placeholder) end) end
    b:setVisible(false)
    panel:addChild(b)
    return b
end
local BOXES = { "serverBox", "numberBox", "dateBox" }

function Win:createChildren()
    ISPanel.createChildren(self)
    self.serverBox = newBox(self, 260)
    self.serverBox:setMaxTextLength(40)
    self.numberBox = newBox(self, 60)
    self.numberBox:setOnlyNumbers(true)
    self.numberBox:setMaxTextLength(3)
    self.dateBox = newBox(self, 110, "YYYY-MM-DD")
    self.dateBox:setMaxTextLength(10)
end

function Win:place(box, x, y)
    box:setX(x * K.S)
    box:setY(y * K.S)
    box.placed = true
end

-- frame, tabs, footer --------------------------------------------------------------------------------------------
local TABS = { { "season", "TabSeason" }, { "events", "TabEvents" }, { "status", "TabStatus" } }

function Win:drawFrame(mx, my)
    local w, h = self.width, self.height
    K.soft(self, 0, 0, w, h, 4, 16, 0.22)
    roundFrame(self, 0, 0, w, h, 4, C.line, C.bg)
    roundRect(self, 1, 1, w - 2, TB_H - 1, 3, C.title, 1, false, true)
    rect(self, 0, TB_H, w, 1, C.line)
    local x = 10
    for _, t in ipairs(TABS) do
        local label = L(t[2])
        local tw = textW(label) + 32
        local r = { x = x, y = 6, w = tw, h = TB_H - 6 }
        local on = self.tab == t[1]
        roundRect(self, r.x, r.y, r.w, r.h + 1, 6, C.line, 1, false, true)
        roundRect(self, r.x + 1, r.y + 1, r.w - 2, r.h + 1, 5, on and C.bg or C.tabOff, 1, false, true)
        textC(self, label, r.x + tw / 2, r.y + math.floor((r.h - LS) / 2), (on or inside(r, mx, my)) and C.fg or C.muted)
        K.hit(self, r.x, r.y, r.w, r.h, Win.onTab, t[1])
        x = x + tw + 2
    end
    local s = 16
    local bx, by = w - 10 - s, math.floor((TB_H - s) / 2)
    local brand = string.upper(L("Menu"))
    spaced(self, brand, bx - 10 - spacedW(brand, FS, 2), math.floor((TB_H - LS) / 2), C.muted, 1, FS, 2)
    local hover = inside({ x = bx, y = by, w = s, h = s }, mx, my)
    K.border(self, bx, by, s, s, hover and C.hoverLine or C.line)
    for i = 4, 11 do
        rect(self, bx + i, by + i, 1, 1, hover and C.fg or C.muted)
        rect(self, bx + s - 1 - i, by + i, 1, 1, hover and C.fg or C.muted)
    end
    K.hit(self, bx, by, s, s, Win.close)
end

function Win:drawFooter(mx, my, s)
    local w, h = self.width, self.height
    local y = h - FOOT_H
    roundRect(self, 1, y, w - 2, FOOT_H - 1, 3, C.title, 1, true, false)
    rect(self, 0, y, w, 1, C.line)
    local ty = y + math.floor((FOOT_H - LS) / 2)
    local buttons = { { L("Refresh"), Win.onRefresh } }
    if self.tab == "events" then table.insert(buttons, { L("Test"), Win.onTest }) end
    local x = w - PAD
    for _, b in ipairs(buttons) do
        local bw = textW(b[1]) + 18
        x = x - bw
        K.button(self, b[1], { x = x, y = y + 4, w = bw, h = FOOT_H - 8 }, mx, my, b[2], nil, C.panel)
        x = x - 6
    end
    if not s then return end
    dot(self, PAD, ty + math.floor((LS - 8) / 2), (s.hooked and not s.readOnly) and C.ok or C.bad)
    local line = s.hooked and L("FootOk", s.outbox, s.eventSeq, s.boardRev) or L("FootNoHook")
    text(self, fit(line, FS, x - PAD - 24), PAD + 14, ty, C.muted)
end

-- the reply to the last action, just above the footer
function Win:drawMessage()
    local m = self.msg
    if not m then return end
    local y = self.height - FOOT_H - LS - 18
    local x, w = PAD, self.width - PAD * 2
    if self.tab == "season" then x = SIDE + 17; w = self.width - SIDE - 33 end
    rect(self, x, y, w, LS + 10, C.well)
    rect(self, x, y, 3, LS + 10, m.ok and C.ok or C.bad)
    text(self, fit(tostring(m.message), FS, w - 20), x + 12, y + 5, m.ok and C.fg or C.bad)
end

local function heading(ui, s, x, y) spaced(ui, string.upper(s), x, y, C.gold, 1, FS, 2) end

-- buttons in the window's three styles: gold (main action), red (ending something), plain
local function styledButton(ui, label, x, y, mx, my, fn, style)
    local bw = textW(label) + 24
    local r = { x = x, y = y, w = bw, h = LS + 10 }
    local hover = inside(r, mx, my)
    local line, fill, fg = C.line, C.bg, C.fg
    if style == "gold" then line, fill, fg = C.gold, C.goldInk, C.gold
    elseif style == "red" then line, fill, fg = C.bad, C.bg, C.bad end
    K.box(ui, r.x, r.y, r.w, r.h, hover and C.fg or line, hover and C.panel2 or fill)
    textC(ui, label, r.x + bw / 2, r.y + 5, fg)
    K.hit(ui, r.x, r.y, r.w, r.h, fn)
    return r
end

-- Season tab -------------------------------------------------------------------------------------------------------
function Win:drawSeasonList(mx, my, s)
    local top = TB_H + 1
    local bottom = self.height - FOOT_H
    rect(self, SIDE, top, 1, bottom - top, C.lineSoft)
    heading(self, L("Seasons"), PAD + 2, top + 10)
    local y = top + LS + 20
    rect(self, 0, y - 1, SIDE, 1, C.lineSoft)
    local rh = LS * 2 + 12
    local function row(id, title, sub, right, rc)
        local sel = self.sel == id
        if sel then rect(self, 1, y, SIDE - 1, rh, C.rowSel); rect(self, 1, y, 3, rh, C.gold)
        elseif inside({ x = 0, y = y, w = SIDE, h = rh }, mx, my) then rect(self, 1, y, SIDE - 1, rh, C.panel2) end
        local rw = right and (textW(right) + 8) or 0
        text(self, fit(title, FS, SIDE - PAD * 2 - rw), PAD + 2, y + 5, id == "new" and C.gold or C.fg)
        if right then textR(self, right, SIDE - PAD, y + 5, rc) end
        text(self, fit(sub, FS, SIDE - PAD * 2), PAD + 2, y + 5 + LS, C.muted)
        if not sel then K.hit(self, 0, y, SIDE, rh, Win.onPick, id) end
        rect(self, 0, y + rh, SIDE, 1, C.lineSoft)
        y = y + rh + 1
    end
    for i, h in ipairs(s.history or {}) do
        if y + rh * 2 > bottom then break end
        local sub = h.running and L("SinceDay", h.since, h.days) or L("FromTo", h.since, h.ended or "-", h.days or "-")
        row(i, L("SeasonRow", h.number, h.server), sub, h.running and L("Running") or nil, C.ok)
    end
    row("new", "+ " .. L("NewSeason"), L("NewSeasonSub"))
end

function Win:tiles(x0, y, w, list)
    local gap = 8
    local tw = (w - gap * (#list - 1)) / #list
    local th = 8 + LS + 4 + LM + 8
    for i, t in ipairs(list) do
        local x = x0 + (i - 1) * (tw + gap)
        K.box(self, x, y, tw, th, C.line, C.well)
        spaced(self, string.upper(t[1]), x + 10, y + 8, C.muted, 1, FS, 1)
        text(self, fit(tostring(t[2]), FM, tw - 20), x + 10, y + 12 + LS, C.fg, 1, FM)
    end
    return y + th + 14
end

-- Most Aura top 3 (achievement counts per tier, as the poster shows them)
function Win:leaders(x0, y, w, top, title)
    heading(self, title, x0, y)
    y = y + LS + 8
    local colW = 50
    local cx = x0 + w - colW * 4
    for i, t in ipairs(LETTERS) do textR(self, t[1], cx + colW * i - 10, y, TIER_C[t[2]]) end
    y = y + LS + 4
    rect(self, x0, y, w, 1, C.lineSoft)
    if not top or #top == 0 then
        text(self, L("NoLeaders"), x0 + 6, y + 6, C.dim)
        return y + ROW + 12
    end
    for i, r in ipairs(top) do
        text(self, tostring(i), x0 + 6, y + 4, C.gold)
        text(self, fit(tostring(r.name), FS, cx - x0 - 40), x0 + 26, y + 4, C.fg)
        for j, t in ipairs(LETTERS) do textR(self, tostring(r[t[1]] or 0), cx + colW * j - 10, y + 4, TIER_C[t[2]]) end
        rect(self, x0, y + ROW, w, 1, C.rowLine)
        y = y + ROW + 1
    end
    return y + 12
end

function Win:firstsTable(x0, y, w, firsts)
    if not firsts or #firsts == 0 then return y end
    heading(self, L("Firsts"), x0, y)
    y = y + LS + 8
    rect(self, x0, y, w, 1, C.lineSoft)
    for _, f in ipairs(firsts) do
        text(self, fit(achName(f.id), FS, math.floor(w * 0.45) - 10), x0 + 6, y + 4, TIER_C[f.tier] or C.fg)
        if f.player then
            text(self, fit(tostring(f.player), FS, math.floor(w * 0.35)), x0 + math.floor(w * 0.45), y + 4, C.fg)
            if f.seasonDay then textR(self, L("DayN", f.seasonDay), x0 + w - 6, y + 4, C.dim) end
        else
            text(self, L("Unclaimed"), x0 + math.floor(w * 0.45), y + 4, C.dim)
        end
        rect(self, x0, y + ROW, w, 1, C.rowLine)
        y = y + ROW + 1
    end
    return y + 12
end

function Win:drawRunning(x0, w, s, mx, my)
    local se = s.season
    local y = TB_H + 13
    heading(self, L("SeasonHead", se.number, se.server), x0, y)
    y = self:tiles(x0, y + LS + 8, w, { { L("TileDay"), se.day }, { L("TilePlayers"), se.players },
        { L("TileAch"), se.achievements }, { L("TileStarted"), se.since } })
    y = self:leaders(x0, y, w, se.top, L("MostAura"))
    y = self:firstsTable(x0, y, w, se.firsts)
    local staff = s.staff or {}
    if s.countStaff then text(self, fit(L("StaffCounted"), FS, w), x0, y, C.muted); y = y + LS + 8
    elseif #staff > 0 then text(self, fit(L("StaffLine", table.concat(staff, ", ")), FS, w), x0, y, C.muted); y = y + LS + 8 end
    local r = styledButton(self, L("End"), x0, y + 2, mx, my, Win.onEnd, "red")
    text(self, fit(L("EndNote"), FS, w - r.w - 14), x0 + r.w + 12, y + 7, C.dim)
end

function Win:drawPast(x0, w, h)
    local y = TB_H + 13
    heading(self, L("SeasonHead", h.number, h.server), x0, y)
    y = self:tiles(x0, y + LS + 8, w, { { L("TileDays"), h.days or "-" }, { L("TileStarted"), h.since or "-" },
        { L("TileEnded"), h.ended or "-" } })
    y = self:leaders(x0, y, w, h.top, L("FinalAura"))
    y = self:firstsTable(x0, y, w, h.firsts)
    text(self, fit(L("PastNote"), FS, w), x0, y, C.dim)
end

function Win:drawStart(x0, w, s, mx, my)
    local y = TB_H + 13
    heading(self, L("StartHead"), x0, y)
    y = y + LS + 10
    if s.season then
        for _, l in ipairs(K.wrap(L("EndFirst"), FS, w)) do text(self, l, x0, y, C.muted); y = y + LS end
        return
    end
    for _, l in ipairs(K.wrap(L("StartNote"), FS, w)) do text(self, l, x0, y, C.muted); y = y + LS end
    y = y + 10
    if not self.prefilled and s.suggest then
        self.serverBox:setText(tostring(s.suggest.server or ""))
        self.numberBox:setText(tostring(s.suggest.number or 1))
        self.prefilled = true
    end
    local bx = x0 + 150
    local fields = { { "ServerName", self.serverBox }, { "SeasonNumber", self.numberBox }, { "StartDate", self.dateBox } }
    for _, f in ipairs(fields) do
        text(self, L(f[1]), x0, y + 4, C.fg)
        self:place(f[2], bx, y)
        y = y + LS + 14
    end
    text(self, fit(L("StartDateHint", s.today, zoneText(s.zone)), FS, w - 150 - 120), bx + 120, y - LS - 10, C.dim)
    y = y + 6
    local label = L("FreeFirsts")
    local rr = { x = x0, y = y, w = math.min(w, textW(label) + 24), h = LS + 4 }
    K.tick(self, x0, y + math.floor((LS - 13) / 2) + 2, self.freeFirsts, inside(rr, mx, my))
    text(self, fit(label, FS, w - 22), x0 + 22, y + 2, C.fg)
    K.hit(self, rr.x, rr.y, rr.w, rr.h, Win.onFreeTick)
    y = y + LS + 18
    styledButton(self, L("Start"), x0, y, mx, my, Win.onStart, "gold")
end

function Win:drawSeason(mx, my, s)
    if self.sel == nil or (self.sel ~= "new" and not (s.history or {})[self.sel]) then
        self.sel = (s.season and s.history and s.history[1] and s.history[1].running) and 1 or "new"
    end
    self:drawSeasonList(mx, my, s)
    local x0, w = SIDE + 17, self.width - SIDE - 33
    if self.sel == "new" then return self:drawStart(x0, w, s, mx, my) end
    local h = s.history[self.sel]
    if h.running and s.season then return self:drawRunning(x0, w, s, mx, my) end
    self:drawPast(x0, w, h)
end

-- Events tab -------------------------------------------------------------------------------------------------------
local KINDS = { unlock = "KindUnlock", handoff = "KindHandoff", seasonStart = "KindStart", seasonEnd = "KindEnd", test = "KindTest" }

function Win:drawEvents(mx, my, s)
    local x0, w = PAD + 4, self.width - PAD * 2 - 8
    local y = TB_H + 13
    heading(self, L("EventsHead"), x0, y)
    text(self, L("EventsSub"), x0 + spacedW(string.upper(L("EventsHead")), FS, 2) + 10, y, C.dim)
    y = y + LS + 10
    local cols = { x0, x0 + 44, x0 + 150, x0 + 250, x0 + 440 }
    local chipW = 92
    local heads = { "#", L("ColTime"), L("ColKind"), L("ColPlayer"), L("ColWhat") }
    for i, hd in ipairs(heads) do spaced(self, string.upper(hd), cols[i], y, C.muted, 1, FS, 1) end
    spacedR(self, string.upper(L("ColTier")), x0 + w, y, C.muted, 1, FS, 1)
    y = y + LS + 6
    rect(self, x0, y - 1, w, 1, C.lineSoft)
    local bottom = self.height - FOOT_H - (self.msg and (LS + 22) or 0) - LS - 16
    local list = s.events or {}
    if #list == 0 then text(self, L("NoEvents"), x0 + 6, y + 6, C.dim); y = y + ROW + 6 end
    for _, e in ipairs(list) do
        if y + ROW > bottom then break end
        local ty = y + 4
        text(self, tostring(e.seq), cols[1], ty, C.dim)
        text(self, clock(e.ms), cols[2], ty, C.muted)
        local kind = (e.kind == "unlock" and e.first) and L("KindFirst") or (KINDS[e.kind] and L(KINDS[e.kind]) or tostring(e.kind))
        text(self, fit(kind, FS, cols[4] - cols[3] - 8), cols[3], ty, C.fg)
        text(self, fit(tostring(e.player or "-"), FS, cols[5] - cols[4] - 10), cols[4], ty, C.fg)
        local what
        if e.kind == "unlock" or e.kind == "handoff" then
            what = achName(e.ach, e.achName)
            if e.item then what = what .. " - " .. tostring(e.item) end
        elseif e.kind == "seasonStart" or e.kind == "seasonEnd" then what = L("SeasonN", e.season or "-")
        elseif e.kind == "test" then what = L("TestWhat")
        else what = "" end
        text(self, fit(what, FS, x0 + w - chipW - 10 - cols[5]), cols[5], ty, C.fg)
        local tc = e.tier and TIER_C[e.tier]
        if tc then
            local label = string.upper(tostring(e.tier))
            local cw = spacedW(label, FS, 1) + 12
            K.box(self, x0 + w - cw, y + 2, cw, ROW - 4, tc, C.bg)
            spaced(self, label, x0 + w - cw + 6, y + 3, tc, 1, FS, 1)
        end
        rect(self, x0, y + ROW, w, 1, C.rowLine)
        y = y + ROW + 1
    end
    if not s.countStaff then text(self, fit(L("EventsStaff"), FS, w), x0, y + 10, C.dim) end
end

-- Status tab -------------------------------------------------------------------------------------------------------
function Win:drawStatus(mx, my, s)
    local x0, w = PAD + 4, self.width - PAD * 2 - 8
    local y = TB_H + 13
    heading(self, L("StatusHead"), x0, y)
    y = y + LS + 10
    local c2, c3 = x0 + 200, x0 + 520
    spaced(self, string.upper(L("ColCheck")), x0, y, C.muted, 1, FS, 1)
    spaced(self, string.upper(L("ColNow")), c2, y, C.muted, 1, FS, 1)
    spaced(self, string.upper(L("ColNote")), c3, y, C.muted, 1, FS, 1)
    y = y + LS + 6
    rect(self, x0, y - 1, w, 1, C.lineSoft)
    local staffN = #(s.staff or {})
    local namesOk = (tonumber(s.namesPending) or 0) == 0 and (tonumber(s.namesAch) or 0) >= (tonumber(s.namesAchTotal) or 0)
    local rows = {
        s.hooked and { C.ok, L("RowRNGesus"), L("Hooked"), L("HookedNote") }
            or { C.bad, L("RowRNGesus"), L("NotHooked"), tostring(s.hookNote or "") },
        s.readOnly and { C.bad, L("RowFiles"), L("ReadOnlyNow"), L("ReadOnlyNote") }
            or { C.ok, L("RowFiles"), tostring(s.folder), L("FilesNote") },
        { C.ok, L("RowOutbox"), L("OutboxNow", s.outbox, s.eventSeq, s.boardRev), L("OutboxNote") },
        { namesOk and C.ok or C.gold, L("RowNames"), L("NamesNow", s.namesAch, s.namesAchTotal, s.namesItems, s.namesPending), L("NamesNote") },
        { C.muted, L("RowTheme"), tostring(s.theme), L("SandboxNote") },
        { C.muted, L("RowZone"), zoneText(s.zone), L("ZoneNote") },
        { C.muted, L("RowStaff"), s.countStaff and L("StaffOn") or L("StaffOff", staffN), L("StaffNote") },
        { C.muted, L("RowFeed"), L("FeedNow", s.feedNormal and L("On") or L("Off"), s.feedRare and L("On") or L("Off")), L("SandboxNote") },
        { C.muted, L("RowVersion"), tostring(s.version), "" },
    }
    for _, r in ipairs(rows) do
        dot(self, x0 + 4, y + 4 + math.floor((LS - 8) / 2), r[1])
        text(self, fit(r[2], FS, c2 - x0 - 30), x0 + 20, y + 4, C.fg)
        text(self, fit(r[3], FS, c3 - c2 - 12), c2, y + 4, r[1] == C.bad and C.bad or C.fg)
        text(self, fit(r[4], FS, x0 + w - c3), c3, y + 4, C.dim)
        rect(self, x0, y + ROW, w, 1, C.rowLine)
        y = y + ROW + 1
    end
end

-- drawing, mouse, keys ------------------------------------------------------------------------------------------------
-- A drawing error closes the window and is logged once instead of repeating every frame (as UI_AdminPanel.lua).
local function guarded(self, fn)
    local ok, err = pcall(fn, self)
    if not ok then
        SM.log("season window closed after a drawing error: " .. tostring(err))
        self:close()
    end
end

function Win:drawBase()
    self.hits = {}
    for _, k in ipairs(BOXES) do self[k].placed = false end
    local mx, my = self:getMouseX(), self:getMouseY()
    self:drawFrame(mx, my)
    local s = self.state
    if not s then text(self, L("Waiting"), PAD + 4, TB_H + 14, C.muted)
    elseif self.tab == "season" then self:drawSeason(mx, my, s)
    elseif self.tab == "events" then self:drawEvents(mx, my, s)
    else self:drawStatus(mx, my, s) end
    self:drawMessage()
    self:drawFooter(mx, my, s)
    if self.dialog then
        for _, k in ipairs(BOXES) do self[k].placed = false end
        self:drawDialog(mx, my)
    end
    for _, k in ipairs(BOXES) do
        local b = self[k]
        if b:getIsVisible() ~= b.placed then b:setVisible(b.placed) end
    end
end

-- confirmation inside the window (Batch 4 W3: the game's ISModalDialog looked out of place and opened behind the window)
function Win:drawDialog(mx, my)
    local w, h = self.width, self.height
    rect(self, 1, 1, w - 2, h - 2, C.overlay, 0.6)
    K.block(self, 0, 0, w, h)
    local dw = 440
    local lines = K.wrap(L("EndConfirm"), FS, dw - 32)
    local dh = 16 + LS + 12 + #lines * LS + 18 + LS + 10 + 16
    local x, y = math.floor((w - dw) / 2), math.floor((h - dh) / 2)
    K.soft(self, x, y, dw, dh, 4, 16, 0.35)
    roundFrame(self, x, y, dw, dh, 4, C.line, C.bg)
    heading(self, L("EndHead"), x + 16, y + 16)
    local ty = y + 16 + LS + 12
    for _, l in ipairs(lines) do text(self, l, x + 16, ty, C.muted); ty = ty + LS end
    local by = ty + 18
    local r = styledButton(self, L("EndYes"), x + 16, by, mx, my, Win.onEndYes, "red")
    styledButton(self, L("Cancel"), x + 16 + r.w + 8, by, mx, my, Win.onDialogNo)
end
function Win:onEndYes() self.dialog = nil; sendClientCommand(getPlayer(), MODULE, "finish", {}) end
function Win:onDialogNo() self.dialog = nil end

function Win:prerender() guarded(self, Win.drawBase) end
function Win:render() end

function Win:onMouseDown(x, y)
    if not self:getIsVisible() then return end
    if K.click(self, x, y) then return true end
    if y < TB_H then return ISPanel.onMouseDown(self, x, y) end
    return true
end

function Win:isKeyConsumed(key) return key == Keyboard.KEY_ESCAPE end
function Win:onKeyPress(key)
    if key ~= Keyboard.KEY_ESCAPE then return end
    GameKeyboard.eatKeyPress(key)
    if self.dialog then self.dialog = nil else self:close() end
end

function Win:onTab(id) self.tab = id end
function Win:onPick(id) self.sel = id end
function Win:onFreeTick() self.freeFirsts = not self.freeFirsts end

function Win:onStart()
    sendClientCommand(getPlayer(), MODULE, "start", { server = self.serverBox:getText(), number = tonumber(self.numberBox:getText()),
        freeFirsts = self.freeFirsts, startDate = self.dateBox:getText() })
end

function Win:onEnd() self.dialog = "end" end

function Win:onTest() sendClientCommand(getPlayer(), MODULE, "test", {}) end
function Win:onRefresh() self.msg = nil; sendClientCommand(getPlayer(), MODULE, "state", {}) end

function Win:close()
    self:removeFromUIManager()
    if SM.window == self then SM.window = nil end
end

function SM.openWindow()
    if SM.window then SM.window:bringToTop(); sendClientCommand(getPlayer(), MODULE, "state", {}); return end
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    -- kept on screen, with a warning when the font makes it larger than the screen (as the RNGesus admin panel)
    if W * K.S > sw - 40 or H * K.S > sh - 40 then K.warnOnce("Season window", W * K.S, H * K.S) end
    local w, h = math.min(W, (sw - 40) / K.S), math.min(H, (sh - 40) / K.S)
    local win = Win:new(math.floor((sw - w * K.S) / 2), math.floor((sh - h * K.S) / 2), w, h)
    win:initialise()
    win:addToUIManager()
    SM.window = win
    sendClientCommand(getPlayer(), MODULE, "state", {})
end

-- events -----------------------------------------------------------------------------------------------------------
Events.OnServerCommand.Add(function(module, command, args)
    if module ~= MODULE then return end
    if command == "names?" then
        if type(args) == "table" then pcall(answerNames, args) end
    elseif command == "state" then
        if SM.window and type(args) == "table" then SM.window.state = args end
    elseif command == "result" then
        if SM.window and type(args) == "table" then
            SM.window.msg = args
            if args.ok then SM.window.sel = nil; SM.window.prefilled = nil; SM.window.dateBox:setText("") end
        end
    end
end)

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
    if test or not isClient() then return end
    local player = getSpecificPlayer(playerNum)
    if not SM.isManager(player) then return end
    context:addOption(L("Menu"), nil, SM.openWindow)
end)
