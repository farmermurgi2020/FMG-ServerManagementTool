-- FMG Server Management Tool: keeps this player's profiler switch file in step with the sandbox option "Player profiler"
-- (Off / Staff only / Everyone; mod 0.1.7, 2026-12-20). The profiler (shared/!!!FMGServerManagement_Profiler.lua, and the
-- Java recorder in the Discord add-on) decides when this game loads the mod's Lua, before it knows the server's sandbox
-- settings, so it reads this file instead: a change takes effect from the player's next join. The file is in the player's
-- own storage folder (42.23: Zomboid/mod_storage/fmgservermanagement) and says "on" or "off" (Lua can't delete files).
-- Staff is checked every in-game minute, never only at spawn (the role is stale then).
require "FMGServerManagement/Core"

local SM = FMGServerManagement
local current   -- what the file says: "on", "off", or nil when there is no file

local function readSwitch()
    local state
    pcall(function()
        local r = getFileReader(SM.FILE_PLAYER_PROFILER, false)
        if r then
            local line = r:readLine()
            r:close()
            state = (type(line) == "string" and line:lower():match("^%s*off")) and "off" or "on"
        end
    end)
    return state
end

local function wanted()
    local mode = tonumber(SM.sandbox("PlayerProfiler", 1)) or 1   -- 1 Off, 2 Staff only, 3 Everyone
    if mode == 3 then return "on" end
    if mode == 2 then
        local player = getPlayer()
        return (player and SM.isStaffPlayer(player)) and "on" or "off"
    end
    return "off"
end

local function sync()
    if not isClient() then return end   -- multiplayer only, as the profiler itself
    local want = wanted()
    if current == want or (current == nil and want == "off") then return end
    local ok = pcall(function()
        local w = getFileWriter(SM.FILE_PLAYER_PROFILER, true, false)
        w:writeln(want)
        w:close()
    end)
    if ok then
        current = want
        print("[FMG-SM Profiler] player profiler switched " .. want:upper()
            .. " for this game by the server's sandbox options: takes effect from your next join")
    else
        print("[FMG-SM Profiler] could not write " .. SM.FILE_PLAYER_PROFILER .. "; the player profiler setting applies once it can")
    end
end

Events.OnGameStart.Add(function()
    current = readSwitch()
    sync()
end)
-- every in-game minute: picks up an admin's change and a role change
Events.EveryOneMinute.Add(sync)
