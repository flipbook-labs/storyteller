local checkArray = require("@root/validation/checkArray")
local checkFieldType = require("@root/validation/checkFieldType")
local checkOptionalStringDict = require("@root/validation/checkOptionalStringDict")

local function checkInstanceElement(item: unknown, path: string): string?
	if typeof(item) ~= "Instance" then
		return `"{path}" must be Instance, got {typeof(item)}`
	end
	return nil
end

-- Mirrors types.Storybook.
local function validateStorybook(value: unknown): string?
	if typeof(value) ~= "table" then
		return `expected a table, got {typeof(value)}`
	end

	local tbl = value :: { [unknown]: unknown }
	if tbl.storyRoots == nil then
		return 'missing required field "storyRoots" (expected an array of Instance)'
	end

	return checkArray(tbl.storyRoots, checkInstanceElement, "storyRoots")
		or checkFieldType(tbl, "name", "string")
		or checkOptionalStringDict(tbl, "packages")
end

return validateStorybook
