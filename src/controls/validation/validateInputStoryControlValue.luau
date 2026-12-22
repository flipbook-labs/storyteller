local checkArray = require("@root/validation/checkArray")
local isStoryControlValue = require("@root/controls/validation/isStoryControlValue")
local validateStoryControlValue = require("@root/controls/validation/validateStoryControlValue")

local STORY_CONTROL_VALUE_LABEL = "boolean, number, string, Color3, DateTime, EnumItem, or Instance"

local function validateInputStoryControlValue(value: unknown, path: string?): string?
	if isStoryControlValue(value) then
		return nil
	end

	if typeof(value) == "table" then
		return checkArray(value, validateStoryControlValue, path)
	end

	if path then
		return `"{path}" must be {STORY_CONTROL_VALUE_LABEL}, or an array of those, got {typeof(value)}`
	end
	return `expected {STORY_CONTROL_VALUE_LABEL}, or an array of those, got {typeof(value)}`
end

return validateInputStoryControlValue
