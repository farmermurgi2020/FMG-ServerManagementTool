-- FMG Server Management Tool: the server's files (never the world save, never player files).
--   state  two copies (state_a / state_b) written in turn, each with a counter: if the server stops in the middle of a
--          write, the other copy is still whole and is loaded next time (the newer of the two that read back cleanly).
--   events the outbox the Discord helper reads: the last SM.EVENTS_KEPT events plus the names it needs.
--   board  the current leaderboard data; rewritten only when its content changes.
-- Files live in the mod's storage folder (42.22: Zomboid/Lua; 42.23: Zomboid/mod_storage/fmgservermanagement).
-- Writes happen at most every SM.FLUSH_MS, on world save, and at once for season start / end.
if not isServer() then return end
require "FMGServerManagement/Json"

local SM = FMGServerManagement
local J = SM.Json
local S = {}
SM.Store = S

local STATE_VERSION = 1
local state
local dirty, outboxDirty = false, false
local pendingBoard, lastBoardText
local lastFlush = 0
S.readOnly = false

local function fresh()
    return {
        version = STATE_VERSION, seq = 0,
        seasons = {}, current = nil,
        names = { ach = {}, items = {} },
        staff = {},
        eventSeq = 0, outbox = {}, boardRev = 0,
    }
end

local function fill(st)
    if type(st.seasons) ~= "table" then st.seasons = {} end
    if type(st.names) ~= "table" then st.names = {} end
    if type(st.names.ach) ~= "table" then st.names.ach = {} end
    if type(st.names.items) ~= "table" then st.names.items = {} end
    if type(st.outbox) ~= "table" then st.outbox = {} end
    if type(st.staff) ~= "table" then st.staff = {} end   -- name -> true: last seen with a staff role
    st.seq = tonumber(st.seq) or 0
    st.eventSeq = tonumber(st.eventSeq) or 0
    st.boardRev = tonumber(st.boardRev) or 0
    if st.current ~= nil and not st.seasons[tonumber(st.current) or 0] then st.current = nil end
    return st
end

function S.load()
    local a, whyA = J.readFile(SM.FILE_STATE_A)
    local b, whyB = J.readFile(SM.FILE_STATE_B)
    if a ~= nil and type(a) ~= "table" then a, whyA = nil, "not an object" end
    if b ~= nil and type(b) ~= "table" then b, whyB = nil, "not an object" end
    if whyA and whyA ~= "missing" then SM.log("state copy A unreadable (" .. whyA .. "); using the other copy") end
    if whyB and whyB ~= "missing" then SM.log("state copy B unreadable (" .. whyB .. "); using the other copy") end
    local pick = a
    if b and (not a or (tonumber(b.seq) or 0) > (tonumber(a.seq) or 0)) then pick = b end
    if not pick then
        if (whyA and whyA ~= "missing") or (whyB and whyB ~= "missing") then
            SM.log("WARNING: both state copies are unreadable; starting empty (the broken files are overwritten on the next save)")
        end
        state = fresh()
    else
        if (tonumber(pick.version) or 0) > STATE_VERSION then
            S.readOnly = true
            SM.log("WARNING: the state files come from a newer version of this mod; nothing will be saved until the mod is updated")
        end
        state = fill(pick)
    end
    local seasons = 0
    for _ in pairs(state.seasons) do seasons = seasons + 1 end
    SM.log("state loaded: " .. seasons .. " season(s), " .. (state.current and ("season running: " .. tostring(state.seasons[state.current].server) .. " #" .. tostring(state.seasons[state.current].number)) or "no season running")
        .. ", " .. #state.outbox .. " event(s) in the outbox")
    return state
end

function S.get()
    if not state then S.load() end
    return state
end

function S.markDirty(withOutbox)
    dirty = true
    if withOutbox then outboxDirty = true end
end

-- the board is written only when its content (without the day fields) changes; returns true when it changed
function S.setBoard(board, contentText)
    if contentText == lastBoardText then return false end
    lastBoardText = contentText
    local st = S.get()
    st.boardRev = st.boardRev + 1
    board.rev = st.boardRev
    pendingBoard = board
    dirty = true
    return true
end

function S.flush(force)
    if not state or S.readOnly then return end
    if not (dirty or outboxDirty or pendingBoard) then return end
    local now = SM.nowMs()
    if not force and now - lastFlush < SM.FLUSH_MS then return end
    lastFlush = now
    if dirty then
        state.seq = state.seq + 1
        local file = (state.seq % 2 == 0) and SM.FILE_STATE_A or SM.FILE_STATE_B
        local ok, why = J.writeFile(file, state)
        if ok then dirty = false else SM.log("state save FAILED (" .. tostring(why) .. "); will retry") ; state.seq = state.seq - 1 end
    end
    if outboxDirty then
        local ok, why = J.writeFile(SM.FILE_EVENTS, { rev = state.eventSeq, events = state.outbox, names = state.names, mod = SM.VERSION })
        if ok then outboxDirty = false else SM.log("outbox save FAILED (" .. tostring(why) .. "); will retry") end
    end
    if pendingBoard then
        local ok, why = J.writeFile(SM.FILE_BOARD, pendingBoard)
        if ok then pendingBoard = nil else SM.log("board save FAILED (" .. tostring(why) .. "); will retry") end
    end
end

local ticks = 0
Events.OnTick.Add(function()
    ticks = ticks + 1
    if ticks < 60 then return end
    ticks = 0
    S.flush(false)
end)
if Events.OnSave then Events.OnSave.Add(function() S.flush(true) end) end
