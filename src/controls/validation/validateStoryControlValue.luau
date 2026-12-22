local isStoryControlValue = require("@root/controls/validation/isStoryControlValue")

local STORY_CONTROL_VALUE_LABEL = "boolean, number, string, Color3, DateTime, EnumItem, or Instance"

local function validateStoryControlValue(value: unknown, path: string?): string?
	if isStoryControlValue(value) then
		return nil
	end

	if path then
		return `"{path}" must be {STORY_CONTROL_VALUE_LABEL}, got {typeof(value)}`
	end
	return `expected {STORY_CONTROL_VALUE_LABEL}, got {typeof(value)}`
end

return validateStoryControlValue
