-- FMG Server Management Tool: shared core (constants, logging, small helpers). Loads on clients and the server.
FMGServerManagement = FMGServerManagement or {}
local SM = FMGServerManagement

SM.MODULE = "FMGServerManagement"
SM.VERSION = "0.1.8"

-- file names in the mod's storage folder (Build 42.22: Zomboid/Lua; 42.23: Zomboid/mod_storage/fmgservermanagement,
-- which still reads a file from Zomboid/Lua until the mod first writes it there)
SM.FILE_STATE_A = "FMGServerManagement_state_a.json"
SM.FILE_STATE_B = "FMGServerManagement_state_b.json"
SM.FILE_EVENTS = "FMGServerManagement_events.json"
SM.FILE_BOARD = "FMGServerManagement_board.json"
SM.FILE_PROFILER = "FMGServerManagement_profiler.txt"   -- the server profiler's switch: "on" / "off" (ProfilerSwitch.lua)
-- the player profiler's switch on each player's own PC: "on" / "off" (client/PlayerProfilerSwitch.lua, 0.1.7)
SM.FILE_PLAYER_PROFILER = "FMGServerManagement_playerprofiler.txt"

SM.EVENTS_KEPT = 300      -- events kept in the outbox file for the Discord helper
SM.FLUSH_MS = 10000       -- state and outbox are written at most every 10 s (and at once on season start / end)

-- RNGesus tiers: points for Most Aura (owner, 2026-12-12) and the letters used on the posters
SM.TIER_POINTS = { Normal = 1, Rare = 2, Legendary = 4, Mythic = 8 }
SM.TIER_LETTER = { Normal = "N", Rare = "R", Legendary = "L", Mythic = "M" }
-- the server-first achievements shown as "Firsts of the Season" (owner, 2026-12-12)
SM.FIRSTS = { "firstNpc", "firstPvp", "tenPvp" }
SM.FIRST_SET = { firstNpc = true, firstPvp = true, tenPvp = true }
-- RNGesus title stats (AuraAch.statsOf) in poster order
SM.TITLE_ORDER = { "topKills", "topSkills", "topAlive", "topPvp" }

SM.THEMES = { "Default", "Thunderdome" }

function SM.log(msg)
    print("[" .. SM.MODULE .. "] " .. tostring(msg))
end

-- Sandbox option "FMGServerManagement.<key>", read from the game's own settings object first.
-- On the dedicated server the Lua copy (SandboxVars) held the defaults after a restart until an admin applied the
-- sandbox options in game (Thunderdome, 2026-12-19: Profiler false, ProfilerReport 3, while the server's sandbox file and
-- the in-game panel said true and 1), so SandboxVars is only the fallback.
function SM.sandboxJava(key)
    local ok, v = pcall(function()
        local opt = getSandboxOptions():getOptionByName(SM.MODULE .. "." .. key)
        if opt then return opt:getValue() end
    end)
    if ok then return v end
end

function SM.sandboxLua(key)
    local ok, v = pcall(function() return SandboxVars.FMGServerManagement[key] end)
    if ok then return v end
end

function SM.sandbox(key, default)
    local v = SM.sandboxJava(key)
    if v == nil then v = SM.sandboxLua(key) end
    if v ~= nil then return v end
    return default
end

function SM.theme()
    local i = tonumber(SM.sandbox("Theme", 1)) or 1
    return SM.THEMES[i] or "Default"
end

-- Text that goes to Discord posters: no control characters, no Discord mention or markup characters, length-limited.
function SM.cleanText(s, maxLen)
    if type(s) ~= "string" then return nil end
    s = s:gsub("[%c]", " "):gsub("[@<>`|*_~]", ""):gsub("^%s+", ""):gsub("%s+$", "")
    if s == "" then return nil end
    if #s > (maxLen or 80) then s = s:sub(1, maxLen or 80) end
    return s
end

-- Staff (owner, 2026-12-12): every role other than the player roles. The game's default roles for players are "user"
-- (also new users) and "priority" (decompiled zombie.characters.Roles); the server's own defaults are read too when the
-- Roles class is reachable from Lua. No role at all counts as a player.
function SM.roleName(player)
    local ok, name = pcall(function() return player:getRole():getName() end)
    if ok and type(name) == "string" then return name end
    return nil
end

-- The player role names, worked out once per start. Roles is not reachable from Lua on the dedicated server (2026-12-19:
-- each failed lookup printed a full stack trace even inside pcall, 3 per online player every in-game minute), so it is
-- only asked when it exists.
local playerRoles
local function playerRoleNames()
    if playerRoles then return playerRoles end
    local t = { user = true, priority = true }
    if Roles ~= nil then
        pcall(function()
            for _, key in ipairs({ "getDefaultForUser", "getDefaultForNewUser", "getDefaultForPriorityUser" }) do
                local getter = Roles[key]
                local r = getter and getter()
                local n = r and r:getName()
                if type(n) == "string" then t[n] = true end
            end
        end)
    end
    playerRoles = t
    return t
end

function SM.isStaffPlayer(player)
    if not player then return false end
    -- server managers are staff whatever their role is called (Batch 4 ST1: the hosting admin was counted)
    if SM.isManager(player) then return true end
    local name = SM.roleName(player)
    if not name then return false end
    return not playerRoleNames()[name]
end

-- Role check: the access level is the role name in 42.22 (custom roles fail an "admin" compare), so check the
-- role's capability; ChangeAndReloadServerOptions = may manage the server's settings.
function SM.isManager(player)
    if not player then return false end
    local ok, yes = pcall(function() return player:getRole():hasCapability(Capability.ChangeAndReloadServerOptions) end)
    if ok and yes then return true end
    local ok2, lvl = pcall(function() return player:getAccessLevel() end)
    return ok2 and type(lvl) == "string" and lvl:lower() == "admin"
end

function SM.nowMs()
    local ok, v = pcall(getTimestampMs)
    if ok and v then return v end
    return 0
end

-- true when a table has any entry (next() doesn't exist in the game's Lua: Batch 1 test S3, 2026-12-12)
function SM.hasAny(t)
    if type(t) ~= "table" then return false end
    for _ in pairs(t) do return true end
    return false
end

-- Real-world days (owner, 2026-12-12: season day N counts real days, the helper posts at the end of the day).
-- Days turn over at midnight of the sandbox time zone (hours from UTC, e.g. -5 for Eastern Standard Time).
local DAY_MS = 86400000
-- hours from UTC (sandbox TimeZone); also sent to the Discord add-on so poster dates match (RM-2)
function SM.zoneHours()
    local h = tonumber(SM.sandbox("TimeZone", 0)) or 0
    if h ~= h or h < -12 or h > 14 then h = 0 end
    return h
end
local function zoneMs()
    return SM.zoneHours() * 3600000
end
-- day number since 1970-01-01 in the server's time zone
function SM.dayIndex(ms) return math.floor(((tonumber(ms) or 0) + zoneMs()) / DAY_MS) end
function SM.today() return SM.dayIndex(SM.nowMs()) end
-- midnight (time zone) that starts the day, in ms
function SM.dayStartMs(day) return day * DAY_MS - zoneMs() end

local floor = math.floor
local function daysFromCivil(y, m, d)
    if m <= 2 then y = y - 1 end
    local era = floor(y / 400)
    local yoe = y - era * 400
    local mp = m > 2 and m - 3 or m + 9
    local doy = floor((153 * mp + 2) / 5) + d - 1
    local doe = yoe * 365 + floor(yoe / 4) - floor(yoe / 100) + doy
    return era * 146097 + doe - 719468
end
local function civilFromDays(z)
    z = z + 719468
    local era = floor(z / 146097)
    local doe = z - era * 146097
    local yoe = floor((doe - floor(doe / 1460) + floor(doe / 36524) - floor(doe / 146096)) / 365)
    local doy = doe - (365 * yoe + floor(yoe / 4) - floor(yoe / 100))
    local mp = floor((5 * doy + 2) / 153)
    local d = doy - floor((153 * mp + 2) / 5) + 1
    local m = mp < 10 and mp + 3 or mp - 9
    local y = yoe + era * 400
    if m <= 2 then y = y + 1 end
    return y, m, d
end
local function pad(n, w) local s = tostring(n); while #s < w do s = "0" .. s end; return s end
-- "YYYY-MM-DD" for a day number
function SM.dateText(day)
    local y, m, d = civilFromDays(day)
    return pad(y, 4) .. "-" .. pad(m, 2) .. "-" .. pad(d, 2)
end
-- day number for "YYYY-MM-DD", or nil when it isn't a real date
function SM.parseDate(s)
    if type(s) ~= "string" then return nil end
    local y, m, d = s:match("^%s*(%d%d%d%d)%-(%d%d?)%-(%d%d?)%s*$")
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if not y or m < 1 or m > 12 or d < 1 or d > 31 then return nil end
    local day = daysFromCivil(y, m, d)
    local y2, m2, d2 = civilFromDays(day)
    if y2 ~= y or m2 ~= m or d2 ~= d then return nil end   -- e.g. 2026-02-30
    return day
end

-- in-game day number of the world (day 1 = first day)
function SM.worldDay()
    local ok, h = pcall(function() return getGameTime():getWorldAgeHours() end)
    if ok and h then return math.floor(h / 24) + 1 end
    return 0
end
