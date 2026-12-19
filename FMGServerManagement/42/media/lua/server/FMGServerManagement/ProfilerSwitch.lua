-- FMG Server Management Tool: keeps the server profiler's switch file in step with the sandbox option "Server profiler".
-- The profiler (shared/!!!FMGServerManagement_Profiler.lua and the Java recorder in the Discord add-on) decides when the
-- server starts, before the server has read its sandbox settings (decompiled GameServer.main), so it reads this file
-- instead. A change in the sandbox options therefore takes effect at the next restart. Lua can't delete files, so the file
-- says "on" or "off" (an empty file, made by hand, also counts as on).
if not isServer() then return end
require "FMGServerManagement/Core"

local SM = FMGServerManagement
local current   -- what the file says: "on", "off", or nil when there is no file

local function readSwitch()
    local state
    pcall(function()
        local r = getFileReader(SM.FILE_PROFILER, false)
        if r then
            local line = r:readLine()
            r:close()
            state = (type(line) == "string" and line:lower():match("^%s*off")) and "off" or "on"
        end
    end)
    return state
end

local function sync()
    local want = SM.sandbox("Profiler", false) == true and "on" or "off"
    if current == want or (current == nil and want == "off") then return end
    local ok = pcall(function()
        local w = getFileWriter(SM.FILE_PROFILER, true, false)
        w:writeln(want)
        w:close()
    end)
    if ok then
        current = want
        print("[FMG-SM Profiler] switched " .. want:upper() .. " in the sandbox options: takes effect at the next restart")
    else
        print("[FMG-SM Profiler] could not write " .. SM.FILE_PROFILER .. "; the profiler setting applies once it can")
    end
end

Events.OnServerStarted.Add(function()
    current = readSwitch()
    -- one line when the game's settings and its Lua copy disagree (the dedicated-server case that wrote "off" by mistake)
    local j, l = SM.sandboxJava("Profiler"), SM.sandboxLua("Profiler")
    if j ~= nil and l ~= nil and j ~= l then
        print("[FMG-SM Profiler] sandbox check: game settings say " .. tostring(j) .. ", SandboxVars says " .. tostring(l)
            .. "; using the game settings")
    end
    sync()
end)
-- every in-game minute: picks up a change an admin makes in the sandbox options while the server runs
Events.EveryOneMinute.Add(sync)
