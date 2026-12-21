-- FMG Server Management Tool: the Weight preset choice fills the weight options in the sandbox screens (RM-11, 0.1.8).
-- Vanilla does the same for its Zombies choice (it writes the population multiplier into its box). Here it works in every
-- screen that shows sandbox options: new game, Host > Settings (Page3 in ServerSettingsScreen, a local class) and the
-- in-game admin panel (ISServerSandboxOptionsUI). They all build enum options as ISComboBox with the option's full name
-- as a change argument, and double / string options as text boxes in a `controls` table (Page3: one table per category,
-- the category name is the first argument). So the hook sits on ISComboBox:new and only touches the preset's combo.
-- Saving the screen then saves the filled values like any other sandbox option; the mod applies those values.
require "ISUI/ISComboBox"
require "FMGServerManagement/Weights"

local SM = FMGServerManagement
local W = SM.Weights
local PRESET_OPTION = SM.MODULE .. ".WeightPreset"

local function asText(v)
    if type(v) == "number" then
        if v == math.floor(v) then return string.format("%.1f", v) end
        return tostring(v)
    end
    return tostring(v or "")
end

local function fill(combo, arg1, arg2)
    local preset = W.PRESETS[combo.selected]
    if not preset or not W.PRESET_VALUES[preset] then return end   -- Custom: leave the options as they are
    local controls = combo.target and combo.target.controls
    if type(controls) ~= "table" then return end
    if arg2 == PRESET_OPTION then controls = controls[arg1] end    -- Host > Settings: controls per category
    if type(controls) ~= "table" then return end
    local filled = 0
    for _, key in ipairs(W.optionKeys()) do
        local control = controls[SM.MODULE .. "." .. key]
        if control and control.setText then
            control:setText(asText(W.presetValue(preset, key)))
            filled = filled + 1
        end
    end
    SM.log("item weights: preset " .. preset .. " filled " .. filled .. " options in the sandbox screen")
end

if not ISComboBox.fmgWeightPresetHooked then
    ISComboBox.fmgWeightPresetHooked = true
    local originalNew = ISComboBox.new
    ISComboBox.new = function(self, x, y, width, height, target, onChange, arg1, arg2)
        local o = originalNew(self, x, y, width, height, target, onChange, arg1, arg2)
        if arg1 == PRESET_OPTION or arg2 == PRESET_OPTION then
            local original = o.onChange
            o.onChange = function(t, combo, a1, a2)
                if original then original(t, combo, a1, a2) end
                local ok, err = pcall(fill, combo, a1, a2)
                if not ok then SM.log("item weights: preset fill failed: " .. tostring(err)) end
            end
        end
        return o
    end
end
