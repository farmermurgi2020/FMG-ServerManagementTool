-- FMG Server Management Tool: shared core (constants, logging, small helpers). Loads on clients and the server.
FMGServerManagement = FMGServerManagement or {}
local SM = FMGServerManagement

SM.MODULE = "FMGServerManagement"
SM.VERSION = "0.1.0"

-- file names in the mod's storage folder (Build 42.22: Zomboid/Lua; 42.23: Zomboid/mod_storage/fmgservermanagement,
-- which still reads a file from Zomboid/Lua until the mod first writes it there)
SM.FILE_STATE_A = "FMGServerManagement_state_a.json"
SM.FILE_STATE_B = "FMGServerManagement_state_b.json"
SM.FILE_EVENTS = "FMGServerManagement_events.json"
SM.FILE_BOARD = "FMGServerManagement_board.json"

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

-- Sandbox option with a fallback (SandboxVars.FMGServerManagement.<key>)
function SM.sandbox(key, default)
    local ok, v = pcall(function() return SandboxVars.FMGServerManagement[key] end)
    if ok and v ~= nil then return v end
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

-- in-game day number of the world (day 1 = first day)
function SM.worldDay()
    local ok, h = pcall(function() return getGameTime():getWorldAgeHours() end)
    if ok and h then return math.floor(h / 24) + 1 end
    return 0
end
