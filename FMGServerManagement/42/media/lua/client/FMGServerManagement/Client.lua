-- FMG Server Management Tool: the player's game.
--   * Answers the server's "names?" request with English names from this game's translations (the server has none).
--   * Server managers (role capability ChangeAndReloadServerOptions, or access level "admin") get a right-click entry
--     "FMG Server Management" that opens the season window: start / end a season, a test event, outbox status.
-- Admin rights are checked when the menu opens, never at spawn (the role is stale then), and again by the server.
require "ISUI/ISCollapsableWindow"
require "ISUI/ISButton"
require "ISUI/ISTextEntryBox"
require "ISUI/ISTickBox"
require "ISUI/ISModalDialog"
require "FMGServerManagement/Core"

local SM = FMGServerManagement
local MODULE = SM.MODULE

local function L(key, ...) return getText("IGUI_FMGSM_" .. key, ...) end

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
local Win = ISCollapsableWindow:derive("FMGServerManagementWindow")
SM.Window = Win

function Win:new(x, y)
    local fh = getTextManager():getFontHeight(UIFont.Small)
    local o = ISCollapsableWindow.new(self, x, y, math.max(660, fh * 41), fh * 32)
    o.title = L("Title")
    o.resizable = false
    o.fh = fh
    return o
end

function Win:createChildren()
    ISCollapsableWindow.createChildren(self)
    local fh, pad = self.fh, 12
    local th = self:titleBarHeight()
    local rowH = fh + 8
    local y = th + pad + fh * 6
    local lx, ex = pad, pad + fh * 9
    self.yInputs = y
    self.serverBox = ISTextEntryBox:new("", ex, y, fh * 14, rowH)
    self.serverBox:initialise(); self.serverBox:instantiate()
    self:addChild(self.serverBox)
    y = y + rowH + 6
    self.numberBox = ISTextEntryBox:new("1", ex, y, fh * 4, rowH)
    self.numberBox:initialise(); self.numberBox:instantiate()
    self.numberBox:setOnlyNumbers(true)
    self:addChild(self.numberBox)
    y = y + rowH + 6
    -- mid-season start (owner, 2026-12-12): the real date the season began; blank = today
    self.dateBox = ISTextEntryBox:new("", ex, y, fh * 7, rowH)
    self.dateBox:initialise(); self.dateBox:instantiate()
    self:addChild(self.dateBox)
    y = y + rowH + 6
    self.freeTick = ISTickBox:new(lx, y, fh * 28, rowH, "", self, nil)
    self.freeTick:initialise(); self.freeTick:instantiate()
    self.freeTick:addOption(L("FreeFirsts"))
    self:addChild(self.freeTick)
    y = y + rowH + 10
    local bw = fh * 7
    local function button(label, fn, bx)
        local b = ISButton:new(bx, y, bw, rowH + 2, label, self, fn)
        b:initialise(); b:instantiate()
        self:addChild(b)
        return b
    end
    self.startBtn = button(L("Start"), Win.onStart, lx)
    self.endBtn = button(L("End"), Win.onEnd, lx + bw + 8)
    self.testBtn = button(L("Test"), Win.onTest, lx + (bw + 8) * 2)
    self.refreshBtn = button(L("Refresh"), Win.onRefresh, lx + (bw + 8) * 3)
    self.yList = y + rowH + 14
    self.lx = lx
    sendClientCommand(getPlayer(), MODULE, "state", {})
end

function Win:text(s, x, y, r, g, b)
    self:drawText(s, x, y, r or 0.9, g or 0.9, b or 0.9, 1, UIFont.Small)
end

function Win:render()
    ISCollapsableWindow.render(self)
    if self.isCollapsed then return end
    local fh, x = self.fh, self.lx
    local y = self:titleBarHeight() + 12
    local s = self.state
    if not s then
        self:text(L("Waiting"), x, y, 0.7, 0.7, 0.7)
        return
    end
    if s.season then
        self:text(L("SeasonOn", s.season.server, s.season.number, s.season.day, tostring(s.season.since)), x, y, 1, 0.82, 0.3)
        self:text(L("SeasonCounts", s.season.players, s.season.achievements), x, y + fh, 0.8, 0.8, 0.8)
    else
        self:text(L("SeasonOff"), x, y, 0.8, 0.6, 0.6)
    end
    local hr, hg, hb = 0.5, 0.9, 0.5
    if not s.hooked then hr, hg, hb = 1, 0.5, 0.4 end
    self:text(tostring(s.hookNote), x, y + fh * 2, hr, hg, hb)
    self:text(L("Outbox", s.outbox, s.eventSeq, s.boardRev, s.theme), x, y + fh * 3, 0.8, 0.8, 0.8)
    self:text(L("Names", s.namesAch, s.namesAchTotal, s.namesItems, s.namesPending), x, y + fh * 4, 0.8, 0.8, 0.8)
    if s.readOnly then self:text(L("ReadOnly"), x, y + fh * 5, 1, 0.4, 0.4) else self:text(L("Folder", s.folder), x, y + fh * 5, 0.6, 0.6, 0.6) end
    -- input labels
    local rowH = fh + 8
    self:text(L("ServerName"), x, self.yInputs + 4)
    self:text(L("SeasonNumber"), x, self.yInputs + rowH + 10)
    self:text(L("StartDate"), x, self.yInputs + (rowH + 6) * 2 + 4)
    self:text(L("StartDateHint", tostring(s.today), tostring(s.zone)), x + self.fh * 9 + self.fh * 7 + 8, self.yInputs + (rowH + 6) * 2 + 4, 0.6, 0.6, 0.6)
    -- message, recent events, past seasons
    local ly = self.yList
    if self.msg then
        local ok = self.msg.ok
        self:text(tostring(self.msg.message), x, ly, ok and 0.5 or 1, ok and 0.9 or 0.45, ok and 0.5 or 0.4)
    end
    ly = ly + fh + 6
    self:text(L("Recent"), x, ly, 1, 0.82, 0.3)
    for i, line in ipairs(s.last or {}) do self:text(line, x + 8, ly + fh * i, 0.85, 0.85, 0.85) end
    ly = ly + fh * 7.5
    self:text(L("Seasons"), x, ly, 1, 0.82, 0.3)
    for i, line in ipairs(s.history or {}) do self:text(line, x + 8, ly + fh * i, 0.85, 0.85, 0.85) end
end

function Win:onStart()
    local server = self.serverBox:getText()
    local number = tonumber(self.numberBox:getText())
    sendClientCommand(getPlayer(), MODULE, "start", { server = server, number = number, freeFirsts = self.freeTick:isSelected(1),
        startDate = self.dateBox:getText() })
end

function Win:onEnd()
    local w, h = self.fh * 26, self.fh * 8
    local core = getCore()
    local modal = ISModalDialog:new((core:getScreenWidth() - w) / 2, (core:getScreenHeight() - h) / 2, w, h, L("EndConfirm"), true, self, Win.onEndAnswer)
    modal:initialise()
    modal:addToUIManager()
end

function Win:onEndAnswer(button)
    if button.internal == "YES" then sendClientCommand(getPlayer(), MODULE, "finish", {}) end
end

function Win:onTest() sendClientCommand(getPlayer(), MODULE, "test", {}) end
function Win:onRefresh() sendClientCommand(getPlayer(), MODULE, "state", {}) end

function Win:close()
    ISCollapsableWindow.close(self)
    self:removeFromUIManager()
    SM.window = nil
end

function SM.openWindow()
    if SM.window then SM.window:bringToTop(); sendClientCommand(getPlayer(), MODULE, "state", {}); return end
    local w = Win:new(200, 150)
    w:initialise()
    w:addToUIManager()
    SM.window = w
end

-- events -----------------------------------------------------------------------------------------------------------
Events.OnServerCommand.Add(function(module, command, args)
    if module ~= MODULE then return end
    if command == "names?" then
        if type(args) == "table" then pcall(answerNames, args) end
    elseif command == "state" then
        if SM.window and type(args) == "table" then SM.window.state = args end
    elseif command == "result" then
        if SM.window and type(args) == "table" then SM.window.msg = args end
    end
end)

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
    if test or not isClient() then return end
    local player = getSpecificPlayer(playerNum)
    if not SM.isManager(player) then return end
    context:addOption(L("Menu"), nil, SM.openWindow)
end)
