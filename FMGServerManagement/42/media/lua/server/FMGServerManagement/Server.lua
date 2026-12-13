-- FMG Server Management Tool: client commands and English names.
--   Commands (managers only: role capability ChangeAndReloadServerOptions, or access level "admin"):
--     state                      -> reply "state" with the season, outbox and hook status
--     start { server, number, freeFirsts, startDate }   (startDate "YYYY-MM-DD" for a mid-season start, blank = today)
--     finish                     (ends the running season)
--     test                       (puts a test event in the outbox, to check the files reach the helper)
--   Names: a dedicated server has no translations, so the English achievement titles, requirements and item names
--   come from players' games. The server asks one online player (a manager first) for the names it is missing and
--   accepts only the names it asked that player for, only from an English game, cleaned and length-limited.
if not isServer() then return end
require "FMGServerManagement/Seasons"

local SM = FMGServerManagement
local S = SM.Store
local T = SM.Seasons
local MODULE = SM.MODULE

local lastCmd = {}          -- username -> ms (rate limit)
local asked = {}            -- username -> { ach = set, items = set, ms = when asked }
local ASK_BATCH = 60

local function reply(player, cmd, args) sendServerCommand(player, MODULE, cmd, args or {}) end

local function online()
    local out = {}
    local list = getOnlinePlayers()
    if list then for i = 0, list:size() - 1 do out[#out + 1] = list:get(i) end end
    return out
end

-- names ------------------------------------------------------------------------------------------------------------
local function allAchIds()
    local ids = {}
    pcall(function()
        for _, a in ipairs(FMG_RNGesus.Config.aura.achievements) do
            if SM.TIER_POINTS[a.tier] then ids[#ids + 1] = a.id end
        end
    end)
    return ids
end

local function askNames(force)
    local st = S.get()
    -- the first time (or after an RNGesus update adds achievements) ask for every achievement at once
    for _, id in ipairs(allAchIds()) do if not st.names.ach[id] then T.needAch[id] = true end end
    if not SM.hasAny(T.needAch) and not SM.hasAny(T.needItems) then return end
    local players = online()
    if #players == 0 then return end
    local pick
    for _, p in ipairs(players) do if SM.isManager(p) then pick = p; break end end
    pick = pick or players[ZombRand(#players) + 1]
    local name = pick:getUsername()
    local prev = asked[name]
    if prev and not force and SM.nowMs() - prev.ms < 60000 then return end
    local req = { ach = {}, items = {} }
    local rec = { ach = {}, items = {}, ms = SM.nowMs() }
    for id in pairs(T.needAch) do
        if #req.ach >= ASK_BATCH then break end
        req.ach[#req.ach + 1] = id; rec.ach[id] = true
    end
    for ft in pairs(T.needItems) do
        if #req.items >= ASK_BATCH then break end
        req.items[#req.items + 1] = ft; rec.items[ft] = true
    end
    asked[name] = rec
    reply(pick, "names?", req)
end
T.askNames = askNames

local function takeNames(player, args)
    local name = player:getUsername()
    local rec = asked[name]
    if not rec then return end
    if args.lang ~= nil and args.lang ~= "EN" then
        asked[name] = nil
        return   -- only English names go on the posters; another player is asked next time
    end
    local st = S.get()
    local got = 0
    if type(args.ach) == "table" then
        for id, v in pairs(args.ach) do
            if rec.ach[id] and type(v) == "table" then
                local title, deed = SM.cleanText(v.t, 60), SM.cleanText(v.d, 120)
                if title then
                    st.names.ach[id] = { t = title, d = deed }
                    T.needAch[id] = nil
                    got = got + 1
                end
            end
        end
    end
    if type(args.items) == "table" then
        for ft, v in pairs(args.items) do
            if rec.items[ft] then
                local n = SM.cleanText(v, 60)
                if n then st.names.items[ft] = n; T.needItems[ft] = nil; got = got + 1 end
            end
        end
    end
    asked[name] = nil
    if got > 0 then
        S.markDirty(true)
        SM.log("names: " .. got .. " received from " .. name)
    end
end

Events.EveryOneMinute.Add(function() pcall(askNames, false) end)

-- state for the admin window ---------------------------------------------------------------------------------------
local function count(t) local n = 0; for _ in pairs(t or {}) do n = n + 1 end; return n end

-- one outbox event for the window's Events tab (the player's game adds the translated names)
local function eventRow(ev)
    local st = S.get()
    local n = ev.ach and st.names.ach[ev.ach]
    local row = { seq = ev.seq, ms = ev.ms, kind = ev.kind, ach = ev.ach, achName = n and n.t or nil, tier = ev.tier,
                  first = ev.first and true or nil, season = ev.season }
    if ev.kind == "unlock" then
        row.player = ev.player
        if type(ev.item) == "table" then
            row.item = ev.item.custom or st.names.items[ev.item.type or ""] or ev.item.type
            row.itemType = ev.item.type
        end
    elseif ev.kind == "handoff" then
        row.player = table.concat(ev.from or {}, ", ") .. " > " .. table.concat(ev.to or {}, ", ")
    else
        row.player = ev.by
    end
    return row
end

local function sortedKeys(t)
    local out = {}
    for k in pairs(t or {}) do out[#out + 1] = k end
    table.sort(out)
    return out
end

local function stateFor()
    local st = S.get()
    local season = T.current()
    local staff = T.countStaff() and {} or sortedKeys(st.staff)
    local out = {
        version = SM.VERSION, theme = SM.theme(), hooked = T.hooked, hookNote = T.hookNote, readOnly = S.readOnly,
        outbox = #st.outbox, eventSeq = st.eventSeq, boardRev = st.boardRev,
        namesAch = count(st.names.ach), namesAchTotal = #allAchIds(), namesItems = count(st.names.items),
        namesPending = count(T.needAch) + count(T.needItems),
        folder = getModStorage and "Zomboid/mod_storage/fmgservermanagement" or "Zomboid/Lua",
        today = SM.dateText(SM.today()), zone = tonumber(SM.sandbox("TimeZone", 0)) or 0,
        feedNormal = SM.sandbox("FeedNormal", false) == true, feedRare = SM.sandbox("FeedRare", false) == true,
        countStaff = T.countStaff(), staff = staff,
        events = {}, history = {},
    }
    if season then
        local ach = 0
        for name, p in pairs(season.players or {}) do if not T.isStaff(name) then ach = ach + count(p.ach) end end
        local board = T.buildBoard(season)
        local players = 0
        for name in pairs(season.players or {}) do if not T.isStaff(name) then players = players + 1 end end
        out.season = { server = season.server, number = season.number, day = T.seasonDay(season),
                       since = SM.dateText(tonumber(season.startDate) or SM.dayIndex(season.startMs or 0)),
                       players = players, achievements = ach, top = board.aura, firsts = board.firsts }
    end
    for i = #st.outbox, math.max(1, #st.outbox - 19), -1 do out.events[#out.events + 1] = eventRow(st.outbox[i]) end
    -- seasons, newest first; the form suggests the last server name and the next number
    for i = #st.seasons, math.max(1, #st.seasons - 7), -1 do
        local s = st.seasons[i]
        local f = s.final
        local h = { server = s.server, number = s.number, running = (not s.endMs) and true or nil }
        if f then
            h.since, h.ended, h.days, h.top, h.firsts = f.startDate, f.endDate, f.days, f.aura, f.firsts
        else
            h.since = SM.dateText(tonumber(s.startDate) or SM.dayIndex(s.startMs or 0))
            h.days = T.seasonDay(s)
        end
        out.history[#out.history + 1] = h
    end
    local last = st.seasons[#st.seasons]
    out.suggest = { server = last and last.server or "", number = last and ((tonumber(last.number) or 0) + 1) or 1 }
    return out
end

-- commands ---------------------------------------------------------------------------------------------------------
local function validStart(args)
    if type(args) ~= "table" then return nil, "Bad request." end
    local server = SM.cleanText(args.server, 40)
    if not server then return nil, "Enter a server name (up to 40 characters)." end
    local n = tonumber(args.number)
    if not n or n ~= n or n ~= math.floor(n) or n < 1 or n > 999 then return nil, "The season number must be a whole number from 1 to 999." end
    local startDate = nil
    local text = type(args.startDate) == "string" and args.startDate:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if text ~= "" then
        startDate = SM.parseDate(text)
        if not startDate then return nil, "The start date must be a real date written YYYY-MM-DD, e.g. " .. SM.dateText(SM.today()) .. "." end
        if startDate > SM.today() then return nil, "The start date can't be in the future (today is " .. SM.dateText(SM.today()) .. ")." end
        if startDate < SM.today() - 366 then return nil, "The start date can be at most a year ago." end
        if startDate == SM.today() then startDate = nil end
    end
    return { server = server, number = n, freeFirsts = args.freeFirsts == true, startDate = startDate }
end

Events.OnClientCommand.Add(function(module, command, player, args)
    if module ~= MODULE then return end
    if command == "names" then
        if type(args) == "table" then pcall(takeNames, player, args) end
        return
    end
    if not SM.isManager(player) then
        SM.log("refused '" .. tostring(command) .. "' from " .. tostring(player:getUsername()) .. " (no server-options rights)")
        return
    end
    local name = player:getUsername()
    local now = SM.nowMs()
    if lastCmd[name] and now - lastCmd[name] < 500 then return end
    lastCmd[name] = now
    if command == "state" then
        reply(player, "state", stateFor())
        pcall(askNames, false)
    elseif command == "start" then
        local a, why = validStart(args)
        local ok, msg
        if a then ok, msg = T.start(a.server, a.number, a.freeFirsts, name, a.startDate) else ok, msg = false, why end
        reply(player, "result", { ok = ok, message = msg })
        reply(player, "state", stateFor())
    elseif command == "finish" then
        local ok, msg = T.finish(name)
        reply(player, "result", { ok = ok, message = msg })
        reply(player, "state", stateFor())
    elseif command == "test" then
        T.push({ kind = "test", by = name })
        S.flush(true)
        reply(player, "result", { ok = true, message = "Test event #" .. S.get().eventSeq .. " written to the outbox." })
        reply(player, "state", stateFor())
    else
        reply(player, "result", { ok = false, message = "Unknown command: " .. tostring(command) })
    end
end)
