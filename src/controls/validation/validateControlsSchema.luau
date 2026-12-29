local formatTypeList = require("@root/controls/validation/formatTypeList")
local isStoryControlValue = require("@root/controls/validation/isStoryControlValue")
local storyControlValueTypes = require("@root/controls/validation/storyControlValueTypes")
local validateControlTable = require("@root/controls/validation/validateControlTable")

local EXPECTED_ENTRY_TYPES = formatTypeList(storyControlValueTypes, "a control table")

local function validateControlEntry(entry: unknown, controlName: string): string?
	local label = `control "{controlName}"`

	if typeof(entry) ~= "table" then
		if isStoryControlValue(entry) then
			return nil
		end
		return `{label} has unsupported value type "{typeof(entry)}" (expected {EXPECTED_ENTRY_TYPES})`
	end

	return validateControlTable(entry :: { [unknown]: unknown }, label)
end

local function validateControlsSchema(schema: unknown): string?
	if typeof(schema) ~= "table" then
		return `expected a table, got {typeof(schema)}`
	end

	local tbl = schema :: { [unknown]: unknown }
	local stringKeys: { string } = {}
	local issues: { string } = {}

	for key in tbl do
		if typeof(key) ~= "string" then
			table.insert(issues, `control keys must be strings, got {typeof(key)}`)
		else
			table.insert(stringKeys, key)
		end
	end

	table.sort(stringKeys)

	for _, controlName in stringKeys do
		local problem = validateControlEntry(tbl[controlName], controlName)
		if problem then
			table.insert(issues, problem)
		end
	end

	if #issues == 0 then
		return nil
	elseif #issues == 1 then
		return issues[1]
	else
		return "\n- " .. table.concat(issues, "\n- ")
	end
end

return validateControlsSchema
