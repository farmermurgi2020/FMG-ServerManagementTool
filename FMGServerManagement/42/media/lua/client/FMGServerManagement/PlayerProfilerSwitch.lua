-- FMG Server Management Tool: the player profiler's switch, the player's own (mod 0.1.7; owner, 2026-12-21: the server
-- and player profilers are independent; a player who hits a problem turns it on, plays, and sends the report).
-- Options > Mods > FMG Server Management: "Profile my game" (off by default) and "Profiler report every" (30 s / 1 / 2 /
-- 5 min, default 1 min). The profiler (shared/!!!FMGServerManagement_Profiler.lua, and the Java recorder in the Discord
-- add-on) decides when this game loads the mod's Lua, so it reads the file FMGServerManagement_playerprofiler.txt
-- ("on" / "off", Lua can't delete files) in the player's storage folder (42.23: Zomboid/mod_storage/fmgservermanagement)
-- instead: the tick box takes effect from the next join, the Java recording from the next game start. The file is written
-- when the player presses Apply (Options:apply, client/OptionScreens/MainOptions.lua:3724) and checked at game start.
-- Mod options pattern from FMG-RNGesus client/FMG_RNGesus/Options.lua (PZAPI.ModOptions, client/PZAPI/ModOptions.lua).
require "PZAPI/ModOptions"
require "FMGServerManagement/Core"

local SM = FMGServerManagement
local ID = "FMGServerManagement"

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

local opts

local function sync()
    if not opts then return end
    local box = opts:getOption("profiler")
    local want = (box and box:getValue() == true) and "on" or "off"
    local current = readSwitch()
    if current == want or (current == nil and want == "off") then return end
    local ok = pcall(function()
        local w = getFileWriter(SM.FILE_PLAYER_PROFILER, true, false)
        w:writeln(want)
        w:close()
    end)
    if ok then
        print("[FMG-SM Profiler] player profiler switched " .. want:upper() .. " in Options > Mods: takes effect from your"
            .. " next join (the Java recording from your next game start)")
    else
        print("[FMG-SM Profiler] could not write " .. SM.FILE_PLAYER_PROFILER .. "; the player profiler setting applies once it can")
    end
end

if PZAPI and PZAPI.ModOptions then
    -- labels go in as keys: the Mods page runs getText on names, tooltips and combo items itself
    opts = PZAPI.ModOptions:create(ID, "IGUI_FMGSM_Opt_Title")
    opts:addTitle("IGUI_FMGSM_Opt_ProfilerTitle")
    opts:addTickBox("profiler", "IGUI_FMGSM_Opt_Profiler", false, "IGUI_FMGSM_Opt_ProfilerTip")
    local every = opts:addComboBox("profilerReport", "IGUI_FMGSM_Opt_ProfilerReport", "IGUI_FMGSM_Opt_ProfilerReportTip")
    every:addItem("IGUI_FMGSM_Opt_Report30s")
    every:addItem("IGUI_FMGSM_Opt_Report1m", true)
    every:addItem("IGUI_FMGSM_Opt_Report2m")
    every:addItem("IGUI_FMGSM_Opt_Report5m")
    opts:addDescription("IGUI_FMGSM_Opt_ProfilerFiles")
    opts.apply = function(self) sync() end
    Events.OnGameStart.Add(function()
        pcall(function() PZAPI.ModOptions:load() end)
        sync()
    end)
end
