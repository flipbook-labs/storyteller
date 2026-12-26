local checkFieldType = require("@root/validation/checkFieldType")
local checkOptionalStringDict = require("@root/validation/checkOptionalStringDict")

-- Mirrors types.StoryDefinitionSource.
local function validateStoryDefinitionSource(value: unknown): string?
	if typeof(value) ~= "table" then
		return `expected a table, got {typeof(value)}`
	end

	local tbl = value :: { [unknown]: unknown }
	if tbl.story == nil then
		return 'missing required field "story"'
	end

	return checkFieldType(tbl, "id", "string")
		or checkFieldType(tbl, "name", "string")
		or checkFieldType(tbl, "summary", "string")
		or checkOptionalStringDict(tbl, "controls")
		or checkOptionalStringDict(tbl, "packages")
		or checkOptionalStringDict(tbl, "props")
		or checkOptionalStringDict(tbl, "journeys")
end

return validateStoryDefinitionSource
