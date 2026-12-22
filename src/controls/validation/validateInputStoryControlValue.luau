local checkArray = require("@root/validation/checkArray")
local formatTypeList = require("@root/controls/validation/formatTypeList")
local isStoryControlValue = require("@root/controls/validation/isStoryControlValue")
local storyControlValueTypes = require("@root/controls/validation/storyControlValueTypes")
local validateStoryControlValue = require("@root/controls/validation/validateStoryControlValue")

local EXPECTED_TYPES = formatTypeList(storyControlValueTypes, "an array of those")

local function validateInputStoryControlValue(value: unknown, path: string?): string?
	if isStoryControlValue(value) then
		return nil
	end

	if typeof(value) == "table" then
		return checkArray(value, validateStoryControlValue, path)
	end

	if path then
		return `"{path}" must be {EXPECTED_TYPES}, got {typeof(value)}`
	end
	return `expected {EXPECTED_TYPES}, got {typeof(value)}`
end

return validateInputStoryControlValue
