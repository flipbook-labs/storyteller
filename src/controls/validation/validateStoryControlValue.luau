local formatTypeList = require("@root/controls/validation/formatTypeList")
local isStoryControlValue = require("@root/controls/validation/isStoryControlValue")
local storyControlValueTypes = require("@root/controls/validation/storyControlValueTypes")

local EXPECTED_TYPES = formatTypeList(storyControlValueTypes)

local function validateStoryControlValue(value: unknown, path: string?): string?
	if isStoryControlValue(value) then
		return nil
	end

	if path then
		return `"{path}" must be {EXPECTED_TYPES}, got {typeof(value)}`
	end
	return `expected {EXPECTED_TYPES}, got {typeof(value)}`
end

return validateStoryControlValue
