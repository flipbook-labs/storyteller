local checkFieldType = require("@root/validation/checkFieldType")
local checkOptionalStringDict = require("@root/validation/checkOptionalStringDict")
local validateStoryDefinitionSource = require("@root/validation/validateStoryDefinitionSource")

-- Mirrors types.StoryGroupSource. Key discipline on `stories` is enforced by
-- normalizeStoryModule so mixed keys surface an actionable error.
local function validateStoryGroupSource(tbl: { [unknown]: unknown }): string?
	return checkFieldType(tbl, "stories", "table", true)
		or checkFieldType(tbl, "name", "string")
		or checkFieldType(tbl, "summary", "string")
		or checkOptionalStringDict(tbl, "controls")
		or checkOptionalStringDict(tbl, "packages")
		or checkOptionalStringDict(tbl, "props")
		or checkOptionalStringDict(tbl, "journeys")
end

-- Mirrors types.StoryModuleSource.
local function validateStoryModuleSource(value: unknown): string?
	if typeof(value) ~= "table" then
		return `expected a story table or function, got {typeof(value)}`
	end

	local tbl = value :: { [unknown]: unknown }
	if tbl.stories ~= nil then
		return validateStoryGroupSource(tbl)
	end

	if tbl.story ~= nil then
		return validateStoryDefinitionSource(tbl)
	end

	return 'missing required field "story" (or "stories" for a story group)'
end

return validateStoryModuleSource
