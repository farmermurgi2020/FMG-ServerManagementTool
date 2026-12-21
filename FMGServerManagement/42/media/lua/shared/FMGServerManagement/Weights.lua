-- FMG Server Management Tool: item weights (RM-11, mod 0.1.8). Replaces AbsWeight (3780301677).
--
-- How it works: the weight of every item script is changed once, before any item exists, on the server and on each
-- player's game. Nothing else runs afterwards: no work per loaded square, per filled container, per step or per minute.
-- Why that is enough (decompiled 42.22.2):
--   * An item copies its weight from its script when the game creates it (Item.InstanceItem: setActualWeight and
--     setWeight from the script). Items loaded from a save are created the same way: a weight is only saved with an
--     item when an admin gave it a custom weight (InventoryItem.save flag 128), and those keep their own weight.
--   * Weapons read the script weight every time (HandWeapon.getActualWeight).
--   * The server reads its sandbox file before OnGameBoot (GameServer.doMinimumInit) and builds the world after it
--     (IsoWorld.init), so at OnGameBoot every option is readable and no item exists yet. A player's game gets the
--     server's options while connecting, before OnInitGlobalModData and before its first item arrives.
--   * The game reloads the item scripts together with all Lua (Core.ResetLua), so the original weights read here are
--     always the scripts' own.
-- A change of these options therefore takes effect at the next server restart (players get it when they rejoin).
-- While AbsWeight is in the mod list this file does nothing (both together would apply the multipliers twice).
require "FMGServerManagement/Core"

local SM = FMGServerManagement
local W = {}
SM.Weights = W

-- The preset only fills the options below it in the sandbox screens (client/FMGServerManagement/WeightPresetUI.lua),
-- as vanilla's Zombies choice fills the population multiplier; the weights always come from the options themselves, so
-- what the admin sees and saves is what applies (owner, Batch 9 IW2, 2026-12-21). Custom leaves the options as they are.
W.PRESETS = { "Custom", "Thunderdome", "Vanilla" }

-- Thunderdome's AbsWeight settings (server sandbox file, 2026-12-19). Options left out are 1.0 (Overrides empty).
W.PRESET_VALUES = {
    Thunderdome = {
        WeightContainer = 0.8, WeightLiterature = 0.5, WeightVehiclePart = 0.8,
        WeightWood = 0.75, WeightMetal = 0.75, WeightBlacksmithing = 0.75, WeightConcretePlaster = 0.75,
        WeightWalkieTalkie = 0.75,
        WeightOverrides = "Base.LargeStone=0.5",
    },
    Vanilla = {},
}

W.CATEGORY_OPTIONS = { "WeightWeapon", "WeightFood", "WeightClothing", "WeightAmmo", "WeightContainer",
    "WeightLiterature", "WeightMaterial", "WeightMedical", "WeightTool", "WeightVehiclePart", "WeightOther" }

-- the game's DisplayCategory -> category option (AbsWeight 1.2's list for vanilla categories; anything else is Other)
local CATEGORY = {
    Weapon = "WeightWeapon", WeaponCrafted = "WeightWeapon", ToolWeapon = "WeightWeapon", CookingWeapon = "WeightWeapon",
    MaterialWeapon = "WeightWeapon", HouseholdWeapon = "WeightWeapon", JunkWeapon = "WeightWeapon",
    SportsWeapon = "WeightWeapon", GardeningWeapon = "WeightWeapon", InstrumentWeapon = "WeightWeapon",
    AnimalPartWeapon = "WeightWeapon", FirstAidWeapon = "WeightWeapon", WeaponImprovised = "WeightWeapon",
    VehicleMaintenanceWeapon = "WeightWeapon", FishingWeapon = "WeightWeapon", BrokenWeapon = "WeightWeapon",
    WeaponPart = "WeightWeapon", ZedDmg = "WeightWeapon",
    Food = "WeightFood",
    Clothing = "WeightClothing", Accessory = "WeightClothing", ProtectiveGear = "WeightClothing",
    Appearance = "WeightClothing",
    Ammo = "WeightAmmo", Explosives = "WeightAmmo",
    Container = "WeightContainer", Bag = "WeightContainer", WaterContainer = "WeightContainer",
    Literature = "WeightLiterature", SkillBook = "WeightLiterature", Cartography = "WeightLiterature",
    Material = "WeightMaterial", Junk = "WeightMaterial", RecipeResource = "WeightMaterial",
    Electronics = "WeightMaterial", Paint = "WeightMaterial",
    FirstAid = "WeightMedical", Bandage = "WeightMedical", Wound = "WeightMedical",
    Tool = "WeightTool", Gardening = "WeightTool", Fishing = "WeightTool", Trapping = "WeightTool",
    Camping = "WeightTool", Cooking = "WeightTool", Security = "WeightTool", FireSource = "WeightTool",
    LightSource = "WeightTool", Communications = "WeightTool",
    VehicleMaintenance = "WeightVehiclePart",
}
-- loose tools in the VehicleMaintenance category count as tools, not vehicle parts (AbsWeight 1.2)
local VEHICLE_TOOLS = { ["Base.PetrolCan"] = true, ["Base.JerryCan"] = true, ["Base.Jack"] = true,
    ["Base.LugWrench"] = true, ["Base.TirePump"] = true, ["Base.EngineParts"] = true,
    ["Base.CarBatteryCharger"] = true }

-- item groups, multiplied on top of the category (AbsWeight 1.2's lists)
W.GROUPS = {
    { option = "WeightWood", items = { "Base.Plank", "Base.Log", "Base.Splinters", "Base.LargePlank",
        "Base.LargeBranch", "Base.LongStick", "Base.TreeBranch2", "Base.WoodenStick2", "Base.Twigs", "Base.TwigsBundle",
        "Base.Firewood", "Base.FirewoodBundle", "Base.UnusableWood", "Base.PercedWood", "Base.LogStacks2",
        "Base.LogStacks3", "Base.LogStacks4", "Base.Plank_Broken", "Base.LongStick_Broken", "Base.WoodenStick_Broken",
        "Base.Branch_Broken" } },
    { option = "WeightMetal", items = { "Base.ScrapMetal", "Base.SheetMetal", "Base.MetalBar", "Base.MetalPipe",
        "Base.SmallSheetMetal", "Base.Wire", "Base.WireStack", "Base.BarbedWire", "Base.BarbedWireStack",
        "Base.HeavyChain", "Base.HeavyChainLink", "Base.HeavyChain_Hook", "Base.UnusableMetal", "Base.MetalPipe_Broken" } },
    { option = "WeightBlacksmithing", items = { "Base.Aluminum", "Base.AluminumFragments", "Base.AluminumScrap",
        "Base.BrassIngot", "Base.BrassScrap", "Base.CopperOre", "Base.CopperIngot", "Base.CopperScrap", "Base.IronOre",
        "Base.IronBloom", "Base.IronIngot", "Base.IronBlock", "Base.IronChunk", "Base.IronPiece", "Base.IronScrap",
        "Base.SteelIngot", "Base.SteelBlock", "Base.SteelChunk", "Base.SteelPiece", "Base.SteelScrap",
        "Base.PiercedIronIngot", "Base.PiercedIronBlock", "Base.PiercedIronChunk", "Base.PiercedSteelIngot",
        "Base.PiercedSteelBlock", "Base.PiercedSteelChunk" } },
    { option = "WeightConcretePlaster", items = { "Base.ConcretePowder", "Base.PlasterPowder",
        "Base.BucketConcreteFull", "Base.BucketPlasterFull", "Base.BucketCarvedConcreteFull",
        "Base.BucketCarvedPlasterFull" } },
    { option = "WeightWalkieTalkie", items = { "Base.WalkieTalkie1", "Base.WalkieTalkie2", "Base.WalkieTalkie3",
        "Base.WalkieTalkie4", "Base.WalkieTalkie5", "Base.WalkieTalkieMakeShift" } },
}

W.original = {}   -- full type -> the script's own weight, read before the first change in this Lua session
W.changed = {}    -- full type -> weight set by this file
W.applied = false

local function round3(x)
    return math.floor(x * 1000 + 0.5) / 1000
end

local function trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function absWeightActive()
    local ok, on = pcall(function()
        local mods = getActivatedMods()
        return mods:contains("AbsWeight") or mods:contains("\\AbsWeight")
    end)
    return ok and on == true
end

-- every weight option a preset sets, in page order (the preset UI fills these)
function W.optionKeys()
    local keys = {}
    for _, key in ipairs(W.CATEGORY_OPTIONS) do table.insert(keys, key) end
    for _, g in ipairs(W.GROUPS) do table.insert(keys, g.option) end
    table.insert(keys, "WeightOverrides")
    return keys
end

-- a preset's value for one option: its own value, else 1.0 (Overrides: empty)
function W.presetValue(preset, key)
    local v = (W.PRESET_VALUES[preset] or {})[key]
    if v ~= nil then return v end
    if key == "WeightOverrides" then return "" end
    return 1.0
end

-- the option values in force (always the options themselves; the preset name is only logged)
function W.settings()
    local s = { preset = W.PRESETS[tonumber(SM.sandbox("WeightPreset", 1)) or 1] or "Custom" }
    for _, key in ipairs(W.CATEGORY_OPTIONS) do s[key] = tonumber(SM.sandbox(key, 1.0)) or 1.0 end
    for _, g in ipairs(W.GROUPS) do s[g.option] = tonumber(SM.sandbox(g.option, 1.0)) or 1.0 end
    s.WeightOverrides = tostring(SM.sandbox("WeightOverrides", "") or "")
    return s
end

-- "Base.Axe=2; cat:Literature=*0.5; tag:base:hammer=*0.8; Base.*=*0.9": "=N" sets the weight, "=*N" multiplies it.
function W.parseOverrides(text)
    local list = { item = {}, cat = {}, tag = {}, module = {}, count = 0, bad = {} }
    for raw in (text .. ";"):gmatch("(.-);") do
        local seg = trim(raw)
        if seg ~= "" then
            local eq = seg:find("=", 1, true)
            local sel = eq and trim(seg:sub(1, eq - 1)) or ""
            local val = eq and trim(seg:sub(eq + 1)) or ""
            local mult = val:sub(1, 1) == "*"
            local num = tonumber(mult and val:sub(2) or val)
            if sel == "" or num == nil or num < 0 then
                table.insert(list.bad, seg)
            else
                local e = { mult = mult, num = num, raw = seg }
                if sel:sub(1, 4) == "cat:" then list.cat[sel:sub(5)] = e
                elseif sel:sub(1, 4) == "tag:" then list.tag[string.lower(sel:sub(5))] = e
                elseif sel:sub(-2) == ".*" then list.module[sel:sub(1, -3)] = e
                else list.item[sel] = e end
                list.count = list.count + 1
            end
        end
    end
    return list
end

local function useEntry(e, weight)
    if e.mult then return weight * e.num end
    return e.num
end

local function tagEntry(script, tags)
    local found
    pcall(function()
        local it = script:getTags():iterator()
        while it:hasNext() do
            local e = tags[string.lower(tostring(it:next()))]
            if e then found = e; return end
        end
    end)
    return found
end

-- the new weight of one item script, from its original weight. Order (as AbsWeight 1.2): an override for the item,
-- else for its DisplayCategory, tag or module, else the category multiplier; the group multiplier goes on top unless the
-- item has its own override.
function W.resolve(s, ov, groupOf, hasTags, fullType, moduleName, displayCategory, script, weight)
    local e = ov.item[fullType]
    local value
    if e then
        value = useEntry(e, weight)
    else
        e = (displayCategory and ov.cat[displayCategory]) or (hasTags and tagEntry(script, ov.tag))
            or (moduleName and ov.module[moduleName])
        if e then
            value = useEntry(e, weight)
        else
            local key = CATEGORY[displayCategory or ""] or "WeightOther"
            if key == "WeightVehiclePart" and VEHICLE_TOOLS[fullType] then key = "WeightTool" end
            value = weight * s[key]
        end
        local g = groupOf[fullType]
        if g then value = value * s[g] end
    end
    if value < 0 then value = 0 end
    return round3(value)
end

local function side()
    if isServer() then return "server" end
    if isClient() then return "player" end
    return "single player"
end

function W.apply(reason)
    if W.applied then return end
    if absWeightActive() then
        W.applied = true
        SM.log("item weights: AbsWeight is in the mod list, so this mod leaves item weights to it (" .. side() .. ")")
        return
    end
    local s = W.settings()
    local ov = W.parseOverrides(s.WeightOverrides)
    for _, bad in ipairs(ov.bad) do SM.log("item weights: override not understood, skipped: " .. bad) end
    local hasTags = false
    for _ in pairs(ov.tag) do hasTags = true; break end

    local groupOf = {}
    for _, g in ipairs(W.GROUPS) do
        if s[g.option] ~= 1.0 then
            for _, ft in ipairs(g.items) do groupOf[ft] = g.option end
        end
    end

    local nothingToDo = ov.count == 0
    for _, key in ipairs(W.CATEGORY_OPTIONS) do if s[key] ~= 1.0 then nothingToDo = false end end
    for _, g in ipairs(W.GROUPS) do if s[g.option] ~= 1.0 then nothingToDo = false end end
    W.applied = true
    if nothingToDo then
        SM.log("item weights: preset " .. s.preset .. ", every multiplier 1.0, no weights changed (" .. side() .. ")")
        return
    end

    local t0 = getTimestampMs()
    local all = getScriptManager():getAllItems()
    local n = all:size()
    local changed, sum, failed = 0, 0, 0
    for i = 0, n - 1 do
        local script = all:get(i)
        local ok, err = pcall(function()
            local fullType = script:getFullName()
            local weight = W.original[fullType]
            if weight == nil then
                weight = script:getActualWeight()
                W.original[fullType] = weight
            end
            local new = W.resolve(s, ov, groupOf, hasTags, fullType, script:getModuleName(), script:getDisplayCategory(),
                script, weight)
            if math.abs(new - script:getActualWeight()) > 0.0005 then
                script:DoParam("Weight = " .. tostring(new))
                W.changed[fullType] = new
                changed = changed + 1
                sum = sum + new
            end
        end)
        if not ok then
            failed = failed + 1
            if failed <= 3 then SM.log("item weights: item " .. tostring(i) .. " skipped: " .. tostring(err)) end
        end
    end
    -- the same line on the server and on each player's game: "changed" and "sum" must match, or the two disagree
    SM.log(string.format("item weights: preset %s, %d of %d item weights changed (sum %.3f) in %d ms (%s, %s)%s",
        s.preset, changed, n, sum, getTimestampMs() - t0, side(), reason,
        failed > 0 and (", " .. failed .. " items skipped") or ""))
end

-- Fuel burn times stay vanilla (as AbsWeight 1.2): the fire code reads the item's weight, so books at half weight would
-- burn half as long. Same sums as vanilla ISCampingMenu.getFuelDurationForItemInHours (42.22), with the item's weight
-- scaled back to the script's original. A weight changed by another mod per item (FMG-RNGesus) keeps its share.
function W.installFuel()
    if W.fuelInstalled or not ISCampingMenu or type(ISCampingMenu.getFuelDurationForItemInHours) ~= "function" then
        return
    end
    local original = ISCampingMenu.getFuelDurationForItemInHours
    ISCampingMenu.getFuelDurationForItemInHours = function(item)
        if not item or item:isCustomWeight() then return original(item) end
        local fullType = item:getFullType()
        local new = W.changed[fullType]
        local old = W.original[fullType]
        if new == nil or old == nil then return original(item) end
        local weight = new > 0 and (item:getActualWeight() * old / new) or old
        -- the fuel tables live in vanilla server/Camping/camping_fuel.lua (loaded on players' games too)
        local cat, typ = item:getCategory(), item:getType()
        local value = (campingLightFireCategory or {})[cat] or (campingFuelCategory or {})[cat] or
            (campingLightFireType or {})[typ] or (campingFuelType or {})[typ]
        local burnRatio = 2 / 3   -- vanilla DefaultBurnRatio (a local in ISCampingMenu.lua)
        if item:getFireFuelRatio() > 0 then
            burnRatio = item:getFireFuelRatio()
        elseif item:IsClothing() or item:IsInventoryContainer() or item:IsLiterature() or item:IsMap() then
            burnRatio = 0.25
        end
        if value then return math.min(value, weight * burnRatio) end
        return weight * burnRatio
    end
    W.fuelInstalled = true
end

-- Server: at OnGameBoot (options read, no world yet). Player's game: at OnInitGlobalModData (the server's options have
-- arrived, no item yet); OnGameBoot there is the main menu, before any server's options. Each runs once per Lua session.
Events.OnGameBoot.Add(function()
    W.installFuel()
    if isServer() then W.apply("OnGameBoot") end
end)
Events.OnInitGlobalModData.Add(function()
    W.installFuel()
    W.apply("OnInitGlobalModData")
end)
