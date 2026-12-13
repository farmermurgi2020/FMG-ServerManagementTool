-- FMG Server Management Tool: seasons and the RNGesus achievement board (owner's design, 2026-12-12).
--   Counting  every achievement a player earns in the running season. Item achievements count once per item (Age of
--             Copper on 10 weapons = 10; owner, 2026-12-12, Batch 1 S7), other achievements once per player.
--             Most Aura = Normal 1, Rare 2, Legendary 4, Mythic 8 points each, titles only while held.
--   Season day  real-world days since the start date (day 1 = start date), in the TimeZone sandbox option.
--   Events    Legendary / Mythic unlocks, the season's firsts and title handoffs always go to the outbox; Normal and
--             Rare unlocks only when the sandbox options say so. The Discord helper posts them (outside the game).
--   Board     Most Aura top 3, the 4 RNGesus titles top 3 each, Firsts of the Season; rebuilt after an event and
--             written only when it changed.
-- RNGesus is read, never required: hooks go in only when FMG_RNGesus and its Aura modules are there, from
-- OnServerStarted (its shared files may load after ours), each wrapped in pcall so RNGesus runs as before.
-- RNGesus functions used (FMG-RNGesus 1.9.0): Aura.unlock(item, achId, who, quiet), Aura.peek(item),
-- Aura.achievement(id), Aura.record() (.titles[id].holders / .value), Aura.resetMythic(remove), Aura.setTaken(id, who),
-- AuraAch.earnClaim(player, a), AuraAch.checkBoard(entries) (entries: { name, stats = { kills, skills, alive, pvp } }),
-- AuraNet.recordDirty (as Registry OPS.auraResetMythic does).
if not isServer() then return end
require "FMGServerManagement/Store"

local SM = FMGServerManagement
local S = SM.Store
local T = {}
SM.Seasons = T

T.hooked = false
T.hookNote = "waiting for the server to start"

local function R() return FMG_RNGesus end
local function Aura() local r = R(); return r and r.Aura end

function T.current()
    local st = S.get()
    return st.current and st.seasons[st.current] or nil
end

-- day 1 = the start date (owner, 2026-12-12: real days, not in-game days)
function T.seasonDay(season)
    season = season or T.current()
    if not season then return 0 end
    local start = tonumber(season.startDate) or SM.dayIndex(season.startMs or SM.nowMs())
    return math.max(1, SM.today() - start + 1)
end

-- names the helper needs (filled by players' games, Server.lua) ----------------------------------------------
T.needAch, T.needItems = {}, {}
local function wantAch(id) if not S.get().names.ach[id] then T.needAch[id] = true end end
local function wantItem(fullType) if fullType and not S.get().names.items[fullType] then T.needItems[fullType] = true end end

-- staff (owner, 2026-12-12): staff accounts earn achievements in RNGesus but are not tracked, unless the sandbox option
-- "Count staff achievements" is on. Roles are checked whenever the player is online and remembered (state.staff), so
-- an offline staff member stays filtered and a role change applies the next time they are seen.
function T.countStaff() return SM.sandbox("CountStaff", false) == true end

local roleLogged = {}   -- name -> true once its role was logged this session (Batch 4 ST1: the check needs to show its work)
function T.noteStaff(name, player)
    if not name or not player then return end
    local m = S.get().staff
    local v = SM.isStaffPlayer(player) or nil
    if not roleLogged[name] then
        roleLogged[name] = true
        SM.log("role check: " .. name .. " role " .. tostring(SM.roleName(player)) .. ", manager " .. tostring(SM.isManager(player))
            .. " -> " .. (v and "staff" or "player"))
    end
    if m[name] ~= v then
        m[name] = v
        T.staffChanged = true
        S.markDirty(false)
        SM.log(name .. (v and " has a staff role: achievements not tracked" or " has a player role: achievements tracked"))
    end
end

-- The online player RNGesus knows by this name. RNGesus names players with AuraAch.who (username, else display name),
-- so the same function is used here; the account name and the character's name are tried as well.
local function onlinePlayer(name)
    local r = R()
    local who = r and r.AuraAch and r.AuraAch.who
    local found
    pcall(function()
        local list = getOnlinePlayers()
        for i = 0, list:size() - 1 do
            local p = list:get(i)
            local n1 = who and who(p) or nil
            local ok2, n2 = pcall(function() return p:getUsername() end)
            local ok3, n3 = pcall(function() return p:getDisplayName() end)
            if n1 == name or (ok2 and n2 == name) or (ok3 and n3 == name) then found = p; return end
        end
    end)
    if not found then pcall(function() found = getPlayerFromUsername(name) end) end
    return found
end

function T.isStaff(name)
    if not name or T.countStaff() then return false end
    local p = onlinePlayer(name)
    if p then T.noteStaff(name, p) end
    return S.get().staff[name] == true
end

-- every online player's role, noted when a season board is built (players who are online but earn nothing yet)
function T.noteOnlineStaff()
    local r = R()
    local who = r and r.AuraAch and r.AuraAch.who
    if not who then return end
    pcall(function()
        local list = getOnlinePlayers()
        for i = 0, list:size() - 1 do
            local p = list:get(i)
            local n = who(p)
            if n and n ~= "?" then T.noteStaff(n, p) end
        end
    end)
end

-- a server-first a staff account took is freed in RNGesus at once, so a player can still be first
function T.freeFirst(id, name)
    local A, r = Aura(), R()
    local ok, err = pcall(function()
        A.setTaken(id, nil)
        if r.AuraNet then r.AuraNet.recordDirty = true end
    end)
    SM.log("server-first " .. tostring(id) .. " earned by staff (" .. tostring(name) .. "): " .. (ok and "freed again for players" or ("freeing FAILED: " .. tostring(err))))
end

-- events -----------------------------------------------------------------------------------------------------------
function T.push(ev)
    local st = S.get()
    local season = T.current()
    st.eventSeq = st.eventSeq + 1
    ev.seq = st.eventSeq
    ev.ms = SM.nowMs()
    ev.worldDay = SM.worldDay()
    if season then
        ev.server = season.server
        ev.season = season.number
        ev.seasonDay = T.seasonDay(season)
    end
    ev.theme = SM.theme()
    ev.tz = SM.zoneHours()
    table.insert(st.outbox, ev)
    while #st.outbox > SM.EVENTS_KEPT do table.remove(st.outbox, 1) end
    S.markDirty(true)
    SM.log("event #" .. ev.seq .. " " .. tostring(ev.kind) .. (ev.ach and (" " .. ev.ach) or "") .. (ev.player and (" by " .. ev.player) or ""))
    return ev
end

local function feedWants(tier)
    if tier == "Legendary" or tier == "Mythic" then return true end
    if tier == "Normal" then return SM.sandbox("FeedNormal", false) == true end
    if tier == "Rare" then return SM.sandbox("FeedRare", false) == true end
    return false
end

-- counting ---------------------------------------------------------------------------------------------------------
local function playerRec(season, name)
    season.players = season.players or {}
    local p = season.players[name]
    if not p then p = { ach = {} }; season.players[name] = p end
    if type(p.ach) ~= "table" then p.ach = {} end
    return p
end

-- returns true when this is new for the player this season; key = achievement id, or id@itemID for one earned on an
-- item, so each item counts once
local function count(season, name, a, key)
    local p = playerRec(season, name)
    if p.ach[key] then return false end
    p.ach[key] = a.tier
    p.at = SM.nowMs()
    return true
end

local function itemInfo(item)
    if not item then return nil end
    local info = {}
    pcall(function() info.type = item:getFullType() end)
    pcall(function() if item:isCustomName() then info.custom = SM.cleanText(item:getName(), 40) end end)
    if not info.type then return nil end
    wantItem(info.type)
    return info
end

local function countKey(a, item)
    if not item then return a.id end
    local ok, id = pcall(function() return item:getID() end)
    if ok and id then return a.id .. "@" .. tostring(id) end
    return a.id .. "@?" .. tostring(SM.nowMs())   -- no item id: count it anyway
end

local function onEarned(name, a, item)
    if a and T.isStaff(name) then
        if SM.FIRST_SET[a.id] then T.freeFirst(a.id, name) end
        return
    end
    local season = T.current()
    if not season or not a or not SM.TIER_POINTS[a.tier] then return end
    if not count(season, name, a, countKey(a, item)) then return end
    wantAch(a.id)
    local first = false
    if SM.FIRST_SET[a.id] then
        season.firsts = season.firsts or {}
        if not season.firsts[a.id] then
            season.firsts[a.id] = { player = name, ms = SM.nowMs(), seasonDay = T.seasonDay(season) }
            first = true
        end
    end
    S.markDirty(false)
    if first or feedWants(a.tier) then
        T.push({ kind = "unlock", ach = a.id, tier = a.tier, player = name, item = itemInfo(item), first = first or nil })
    end
    T.refreshBoard()
end

-- hooks ------------------------------------------------------------------------------------------------------------
function T.onUnlock(item, achId, who)
    local A = Aura()
    local a = A and A.achievement(achId)
    if a and a.title == nil and who and who ~= "?" then onEarned(who, a, item) end
end

function T.onClaim(player, a)
    if not a or a.title ~= nil then return end
    local r = R()
    local name = r and r.AuraAch and r.AuraAch.who(player)
    if name then T.noteStaff(name, player) end
    if name and name ~= "?" then onEarned(name, a, nil) end
end

local function holderSet(rec, id)
    local out = {}
    local t = rec and rec.titles and rec.titles[id]
    if t and type(t.holders) == "table" then for n in pairs(t.holders) do if not T.isStaff(n) then out[n] = true end end end
    return out
end

local function sortedNames(set)
    local list = {}
    for n in pairs(set) do list[#list + 1] = n end
    table.sort(list)
    return list
end

function T.titleDefs()
    local r = R()
    local out = {}
    local ok = pcall(function()
        for _, a in ipairs(r.Config.aura.achievements) do
            if a.title then out[a.id] = a end
        end
    end)
    return ok and out or {}
end

-- before = { [titleId] = { [name] = true } } taken just before AuraAch.checkBoard ran
function T.onBoard(entries, before)
    local season = T.current()
    if not season then return end
    season.stats = season.stats or {}
    for _, e in ipairs(entries or {}) do
        if e and e.name and T.isStaff(e.name) then
            season.stats[e.name] = nil
        elseif e and e.name and type(e.stats) == "table" then
            season.stats[e.name] = { kills = tonumber(e.stats.kills) or 0, skills = tonumber(e.stats.skills) or 0,
                                     alive = tonumber(e.stats.alive) or 0, pvp = tonumber(e.stats.pvp) or 0 }
        end
    end
    S.markDirty(false)
    local A = Aura()
    local rec = A and A.record()
    for id, a in pairs(T.titleDefs()) do
        local now = holderSet(rec, id)
        local was = before[id] or {}
        local changed = false
        for n in pairs(now) do if not was[n] then changed = true end end
        for n in pairs(was) do if not now[n] then changed = true end end
        if changed and SM.hasAny(now) then
            wantAch(id)
            local gone = {}
            for n in pairs(was) do if not now[n] then gone[n] = true end end
            local value = rec.titles[id] and tonumber(rec.titles[id].value) or 0
            T.push({ kind = "handoff", ach = id, tier = a.tier, stat = a.title, to = sortedNames(now), from = sortedNames(gone), value = value })
        end
    end
    T.refreshBoard()
end

function T.installHooks()
    if T.hooked then return end
    local r = R()
    if not r then T.hookNote = "FMG-RNGesus is not running on this server: achievements are not tracked"; SM.log(T.hookNote); return end
    local A, Ach = r.Aura, r.AuraAch
    if not (A and Ach and A.unlock and A.peek and A.achievement and A.record and Ach.earnClaim and Ach.checkBoard) then
        T.hookNote = "FMG-RNGesus is running but its Aura functions were not found (older or newer version?): achievements are not tracked"
        SM.log(T.hookNote)
        return
    end
    local origUnlock = A.unlock
    A.unlock = function(item, achId, who, quiet)
        local fresh = false
        pcall(function()
            local d = A.peek(item)
            fresh = not (d and type(d.unlocked) == "table" and d.unlocked[achId])
        end)
        local set, by = origUnlock(item, achId, who, quiet)
        if set and fresh and not quiet then
            local ok, err = pcall(T.onUnlock, item, achId, who)
            if not ok then SM.log("unlock hook error: " .. tostring(err)) end
        end
        return set, by
    end
    local origClaim = Ach.earnClaim
    Ach.earnClaim = function(player, a)
        local got = origClaim(player, a)
        if got then
            local ok, err = pcall(T.onClaim, player, a)
            if not ok then SM.log("claim hook error: " .. tostring(err)) end
        end
        return got
    end
    local origBoard = Ach.checkBoard
    Ach.checkBoard = function(entries)
        local before = {}
        pcall(function()
            local rec = A.record()
            for id in pairs(T.titleDefs()) do before[id] = holderSet(rec, id) end
        end)
        local changed = origBoard(entries)
        local ok, err = pcall(T.onBoard, entries, before)
        if not ok then SM.log("board hook error: " .. tostring(err)) end
        return changed
    end
    T.hooked = true
    T.hookNote = "listening to FMG-RNGesus achievements"
    SM.log("hooks installed: " .. T.hookNote)
end

-- board ------------------------------------------------------------------------------------------------------------
local function auraTop(season)
    local A = Aura()
    local rec = A and A.record()
    local titles = T.titleDefs()
    local rows = {}
    local function row(name)
        for _, r in ipairs(rows) do if r.name == name then return r end end
        local r = { name = name, N = 0, R = 0, L = 0, M = 0, total = 0, points = 0, at = 0 }
        rows[#rows + 1] = r
        return r
    end
    for name, p in pairs(season.players or {}) do
        if not T.isStaff(name) then   -- Kahlua is Lua 5.1: no goto
            local r = row(name)
            r.at = tonumber(p.at) or 0
            for _, tier in pairs(p.ach or {}) do
                local L = SM.TIER_LETTER[tier]
                if L then r[L] = r[L] + 1; r.total = r.total + 1; r.points = r.points + SM.TIER_POINTS[tier] end
            end
        end
    end
    -- titles count only while held (owner, 2026-12-12)
    for id, a in pairs(titles) do
        for name in pairs(holderSet(rec, id)) do
            local L = SM.TIER_LETTER[a.tier]
            if L then local r = row(name); r[L] = r[L] + 1; r.total = r.total + 1; r.points = r.points + SM.TIER_POINTS[a.tier] end
        end
    end
    table.sort(rows, function(x, y)
        if x.points ~= y.points then return x.points > y.points end
        if x.total ~= y.total then return x.total > y.total end
        if x.at ~= y.at then return x.at < y.at end   -- reached it first
        return x.name < y.name
    end)
    local top = {}
    for i = 1, math.min(3, #rows) do
        if rows[i].points > 0 then
            local r = rows[i]
            top[#top + 1] = { name = r.name, total = r.total, N = r.N, R = r.R, L = r.L, M = r.M }
        end
    end
    return top
end

local function titleRows(season)
    local A = Aura()
    local rec = A and A.record()
    local defs = T.titleDefs()
    local out = {}
    for _, id in ipairs(SM.TITLE_ORDER) do
        local a = defs[id]
        if a then
            wantAch(id)
            local list = {}
            for name, st in pairs(season.stats or {}) do
                local v = tonumber(st[a.title]) or 0
                if v > 0 and not T.isStaff(name) then list[#list + 1] = { name = name, value = v } end
            end
            table.sort(list, function(x, y) if x.value ~= y.value then return x.value > y.value end return x.name < y.name end)
            local rows = {}
            for i = 1, math.min(3, #list) do rows[i] = list[i] end
            out[#out + 1] = { id = id, tier = a.tier, stat = a.title, holders = sortedNames(holderSet(rec, id)), rows = rows }
        end
    end
    return out
end

local function firsts(season)
    local out = {}
    local A = Aura()
    for _, id in ipairs(SM.FIRSTS) do
        local a = A and A.achievement(id)
        if a then
            wantAch(id)
            local f = season.firsts and season.firsts[id]
            if f and T.isStaff(f.player) then f = nil end
            out[#out + 1] = { id = id, tier = a.tier, player = f and f.player or nil, seasonDay = f and f.seasonDay or nil }
        end
    end
    return out
end

function T.buildBoard(season)
    return {
        server = season.server, season = season.number, theme = SM.theme(),
        aura = auraTop(season), titles = titleRows(season), firsts = firsts(season),
    }
end

function T.refreshBoard()
    local season = T.current()
    if not season then return end
    T.noteOnlineStaff()
    local board = T.buildBoard(season)
    local text = SM.Json.encode(board)
    board.seasonDay = T.seasonDay(season)
    board.worldDay = SM.worldDay()
    board.ms = SM.nowMs()
    board.tz = SM.zoneHours()
    if S.setBoard(board, text) then SM.log("board changed (rev " .. S.get().boardRev .. ")") end
end

-- seasons ----------------------------------------------------------------------------------------------------------
-- startDate: day number (SM.parseDate) when the season began before today (mid-season start), else nil = today
function T.start(server, number, freeFirsts, by, startDate)
    local st = S.get()
    if T.current() then return false, "A season is already running. End it first." end
    if S.readOnly then return false, "The mod's files come from a newer version; update the mod first." end
    local season = {
        server = server, number = number, startMs = SM.nowMs(), startDay = SM.worldDay(),
        startDate = startDate or SM.today(),
        startedBy = by, players = {}, stats = {}, firsts = {},
    }
    table.insert(st.seasons, season)
    st.current = #st.seasons
    local freed = ""
    if freeFirsts then
        local A = Aura()
        local r = R()
        local ok, err = pcall(function()
            A.resetMythic(false)                 -- the Mythic firsts (Mark of Cain, Ten Plagues); gems stay
            for _, id in ipairs(SM.FIRSTS) do A.setTaken(id, nil) end   -- and Golem Breaker (Rare)
            if r.AuraNet then r.AuraNet.recordDirty = true end
        end)
        freed = ok and " (server-first achievements freed)" or (" (freeing server-firsts FAILED: " .. tostring(err) .. ")")
    end
    local since = SM.dateText(season.startDate)
    SM.log("season started: " .. server .. " #" .. number .. " by " .. tostring(by) .. ", season day 1 = " .. since .. freed)
    T.push({ kind = "seasonStart", by = by, freedFirsts = freeFirsts and true or nil, startDate = since })
    S.markDirty(true)
    T.refreshBoard()
    S.flush(true)
    local from = startDate and (" (began " .. since .. ", today is day " .. T.seasonDay(season) .. ")") or ""
    return true, "Season " .. number .. " of " .. server .. " started" .. from .. freed .. "."
end

function T.finish(by)
    local st = S.get()
    local season = T.current()
    if not season then return false, "No season is running." end
    local final = T.buildBoard(season)
    final.seasonDay = T.seasonDay(season)
    final.days = final.seasonDay
    final.startMs = season.startMs
    final.startDate = SM.dateText(tonumber(season.startDate) or SM.dayIndex(season.startMs or 0))
    final.endDate = SM.dateText(SM.today())
    final.endMs = SM.nowMs()
    final.tz = SM.zoneHours()
    season.endMs = final.endMs
    season.endDay = SM.worldDay()
    season.endedBy = by
    season.final = final
    T.push({ kind = "seasonEnd", by = by, final = final })
    st.current = nil
    S.markDirty(true)
    S.flush(true)
    SM.log("season ended: " .. tostring(season.server) .. " #" .. tostring(season.number) .. " by " .. tostring(by))
    return true, "Season " .. tostring(season.number) .. " ended; its final standings went to the outbox for the Hall of Legends."
end

-- once a minute: a role change or the "Count staff achievements" option changes the board without anyone earning anything
local lastCount
Events.EveryOneMinute.Add(function()
    if not T.hooked then return end
    pcall(T.noteOnlineStaff)
    local cs = T.countStaff()
    if T.staffChanged or cs ~= lastCount then
        T.staffChanged = false
        if lastCount ~= nil then SM.log("staff tracking changed: board rebuilt") end
        lastCount = cs
        pcall(T.refreshBoard)
    end
end)

Events.OnServerStarted.Add(function()
    S.load()
    local ok, err = pcall(T.installHooks)
    if not ok then T.hookNote = "hook install failed: " .. tostring(err); SM.log(T.hookNote) end
end)
