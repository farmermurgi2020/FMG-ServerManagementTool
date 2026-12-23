-- FMG Server Management Tool: item weights (RM-11, mod 0.1.8). Takes over from AbsWeight on our server; every rule
-- here is built from the game's own item data (item type, display category, tags, item names), nothing from AbsWeight.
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
-- While AbsWeight is in the mod list this file does nothing (both together would change the weights twice).
require "FMGServerManagement/Core"

local SM = FMGServerManagement
local W = {}
SM.Weights = W

-- The preset only fills the options below it in the sandbox screens (client/FMGServerManagement/WeightPresetUI.lua),
-- as vanilla's Zombies choice fills the population multiplier; the weights always come from the options themselves, so
-- what the admin sees and saves is what applies (owner, Batch 9 IW2, 2026-12-21). Custom leaves the options as they are.
W.PRESETS = { "Custom", "Thunderdome", "Vanilla" }

-- Thunderdome's weights (the server's values on 2026-12-19). Options left out are 1.0 (Overrides empty).
W.PRESET_VALUES = {
    Thunderdome = {
        WeightContainer = 0.8, WeightLiterature = 0.5, WeightVehiclePart = 0.8,
        WeightWood = 0.75, WeightMetal = 0.75, WeightConcretePlaster = 0.75, WeightWalkieTalkie = 0.75,
        WeightOverrides = "Base.LargeStone=0.5",
    },
    Vanilla = {},
}

W.CATEGORY_OPTIONS = { "WeightWeapon", "WeightFood", "WeightClothing", "WeightAmmo", "WeightContainer",
    "WeightLiterature", "WeightMaterial", "WeightMedical", "WeightTool", "WeightVehiclePart", "WeightOther" }
W.GROUP_OPTIONS = { "WeightWood", "WeightMetal", "WeightConcretePlaster", "WeightWalkieTalkie" }

-- ---------------------------------------------------------------------------------------------------------------
-- Which category an item belongs to: the game's own item type decides (what the item is: a weapon, food, clothing, a
-- container, something to read). A few display categories come first because the item type puts them elsewhere
-- (bandages are clothing to the game, grenades are weapons, car batteries are drainables); items without a telling
-- item type (plain items, drainables) go by their display category.
local BY_TYPE = {
    weapon = "WeightWeapon", weaponpart = "WeightWeapon",
    food = "WeightFood",
    clothing = "WeightClothing", alarmclockclothing = "WeightClothing",
    container = "WeightContainer",
    literature = "WeightLiterature", map = "WeightLiterature",
    radio = "WeightTool",
}
local FIRST_BY_DISPLAY = {
    FirstAid = "WeightMedical", Bandage = "WeightMedical", Wound = "WeightMedical",
    Ammo = "WeightAmmo", Explosives = "WeightAmmo",
}
local BY_DISPLAY = {
    Material = "WeightMaterial", RecipeResource = "WeightMaterial", Junk = "WeightMaterial",
    Electronics = "WeightMaterial", Paint = "WeightMaterial",
    Container = "WeightContainer", Bag = "WeightContainer", WaterContainer = "WeightContainer",
    Literature = "WeightLiterature", SkillBook = "WeightLiterature", Cartography = "WeightLiterature",
    Tool = "WeightTool", Gardening = "WeightTool", Fishing = "WeightTool", Trapping = "WeightTool",
    Camping = "WeightTool", Cooking = "WeightTool", Security = "WeightTool", FireSource = "WeightTool",
    LightSource = "WeightTool", Communications = "WeightTool",
}

-- Groups, multiplied on top of the category; each is a rule on the item's name, display category and tags.
local WOOD_STARTS = { "LargePlank", "Plank", "LogStacks", "Log", "TreeBranch", "LargeBranch", "Branch", "LongStick",
    "WoodenStick", "Twigs", "Firewood", "Splinters" }
local WOOD_DISPLAY = { Material = true, MaterialWeapon = true, Camping = true, Junk = true, JunkWeapon = true }
local METAL_DISPLAY = { Material = true, MaterialWeapon = true, Junk = true, JunkWeapon = true }

local function startsWithAny(name, list)
    for _, p in ipairs(list) do
        if name:sub(1, #p) == p then return true end
    end
    return false
end

-- the item's tags as a set of lower-case strings ("base:hasmetal"), read once per item and only when a rule needs them
local function tagSet(script)
    local set = {}
    pcall(function()
        local it = script:getTags():iterator()
        while it:hasNext() do set[string.lower(tostring(it:next()))] = true end
    end)
    return set
end

local function hasMetalTag(tags)
    if tags["base:hasmetal"] then return true end
    for t in pairs(tags) do
        if t:sub(1, 14) == "base:smeltable" then return true end
    end
    return false
end

-- one item's facts, as the rules below need them
local function describe(script)
    local d = {
        fullType = script:getFullName(),
        name = script:getName() or "",
        module = script:getModuleName(),
        display = script:getDisplayCategory() or "",
        itemType = "",
    }
    pcall(function() d.itemType = string.lower(tostring(script:getItemType()):gsub("^%w+:", "")) end)
    local tags
    d.tags = function()
        if not tags then tags = tagSet(script) end
        return tags
    end
    return d
end

function W.categoryOf(d)
    local key = FIRST_BY_DISPLAY[d.display]
    if key then return key end
    -- vehicle parts: the game's VehicleMaintenance items, except fuel cans
    if d.display == "VehicleMaintenance" then
        if d.tags()["base:petrol"] then return "WeightTool" end
        return "WeightVehiclePart"
    end
    return BY_TYPE[d.itemType] or BY_DISPLAY[d.display] or "WeightOther"
end

function W.groupOf(d)
    if WOOD_DISPLAY[d.display] and (startsWithAny(d.name, WOOD_STARTS) or d.name:sub(-4) == "Wood")
            and not d.tags()["base:dice"] then
        return "WeightWood"
    end
    if METAL_DISPLAY[d.display] and not d.name:find("Bucket", 1, true) and not d.name:find("Crucible", 1, true)
            and hasMetalTag(d.tags()) then
        return "WeightMetal"
    end
    if d.display == "Material" and (d.name:find("Concrete", 1, true) or d.name:find("Plaster", 1, true)) then
        return "WeightConcretePlaster"
    end
    if d.itemType == "radio" and d.name:find("WalkieTalkie", 1, true) then
        return "WeightWalkieTalkie"
    end
end

-- ---------------------------------------------------------------------------------------------------------------
W.original = {}   -- full type -> the script's own weight, read before the first change in this Lua session
W.changed = {}    -- full type -> weight set by this file
W.applied = false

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
    for _, key in ipairs(W.GROUP_OPTIONS) do table.insert(keys, key) end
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
    for _, key in ipairs(W.GROUP_OPTIONS) do s[key] = tonumber(SM.sandbox(key, 1.0)) or 1.0 end
    s.WeightOverrides = tostring(SM.sandbox("WeightOverrides", "") or "")
    return s
end

-- Overrides, separated by ";". Left of "=": an item (Base.Axe), "tag:base:hammer", "category:Literature" (the game's
-- display category) or "module:Base". Right: a weight (2 or 0.5) or a multiplier with x in front (x0.8).
function W.parseOverrides(text)
    local list = { item = {}, tag = {}, category = {}, module = {}, count = 0, bad = {} }
    for raw in (text .. ";"):gmatch("(.-);") do
        local entry = trim(raw)
        if entry ~= "" then
            local eq = entry:find("=", 1, true)
            local what = eq and trim(entry:sub(1, eq - 1)) or ""
            local val = eq and string.lower(trim(entry:sub(eq + 1))) or ""
            local times = val:sub(1, 1) == "x"
            local num = tonumber(times and val:sub(2) or val)
            local kind, key = "item", what
            local colon = what:find(":", 1, true)
            if colon then
                kind = string.lower(what:sub(1, colon - 1))
                key = trim(what:sub(colon + 1))
                if kind == "tag" then key = string.lower(key) end
            end
            if what == "" or key == "" or num == nil or num < 0 or not list[kind] or kind == "count" or kind == "bad" then
                table.insert(list.bad, entry)
            else
                list[kind][key] = { times = times, num = num }
                list.count = list.count + 1
            end
        end
    end
    return list
end

local function entryWeight(e, weight)
    if e.times then return weight * e.num end
    return e.num
end

local function tagEntry(d, tags)
    for t in pairs(d.tags()) do
        if tags[t] then return tags[t] end
    end
end

-- The new weight of one item from its original weight. The item's own override wins outright. Otherwise: an override
-- for its tag, display category or module replaces the category multiplier; the group multiplier goes on top.
function W.newWeight(s, ov, hasTagEntries, d, weight)
    local own = ov.item[d.fullType]
    if own then return math.max(0, entryWeight(own, weight)) end
    local e = (hasTagEntries and tagEntry(d, ov.tag)) or ov.category[d.display] or (d.module and ov.module[d.module])
    local value
    if e then
        value = entryWeight(e, weight)
    else
        value = weight * s[W.categoryOf(d)]
    end
    local g = W.groupOf(d)
    if g then value = value * s[g] end
    return math.max(0, value)
end

local function side()
    if isServer() then return "server" end
    if isClient() then return "player" end
    return "single player"
end

function W.apply(reason)
    if W.applied then return end
    W.applied = true
    if absWeightActive() then
        SM.log("item weights: AbsWeight is in the mod list, so this mod leaves item weights to it (" .. side() .. ")")
        return
    end
    local s = W.settings()
    local ov = W.parseOverrides(s.WeightOverrides)
    for _, bad in ipairs(ov.bad) do SM.log("item weights: override not understood, skipped: " .. bad) end
    local hasTagEntries = false
    for _ in pairs(ov.tag) do hasTagEntries = true; break end

    local nothingToDo = ov.count == 0
    for _, key in ipairs(W.optionKeys()) do
        if key ~= "WeightOverrides" and s[key] ~= 1.0 then nothingToDo = false end
    end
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
            local d = describe(script)
            local weight = W.original[d.fullType]
            if weight == nil then
                weight = script:getActualWeight()
                W.original[d.fullType] = weight
            end
            local new = math.floor(W.newWeight(s, ov, hasTagEntries, d, weight) * 1000 + 0.5) / 1000
            if math.abs(new - script:getActualWeight()) > 0.0005 then
                script:DoParam("Weight = " .. tostring(new))
                W.changed[d.fullType] = new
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

-- Fuel burn times stay vanilla: the fire code reads the item's weight, so books at half weight would burn half as long.
-- Same sums as vanilla ISCampingMenu.getFuelDurationForItemInHours (42.22), with the item's weight scaled back to the
-- script's original. A weight changed by another mod per item (FMG-RNGesus) keeps its share.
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
