local controlValidators = require("@root/controls/validation/controlValidators")

local VALID_CONTROL_TYPES_LIST = (function(): string
	local names: { string } = {}
	for controlType in controlValidators do
		table.insert(names, controlType)
	end
	table.sort(names)
	return table.concat(names, ", ")
end)()

local function validateControlTable(tbl: { [unknown]: unknown }, label: string): string?
	local entryType = rawget(tbl, "type")

	if entryType == nil then
		return `{label} is a table without a "type" field (expected a control definition with "type" set to one of: {VALID_CONTROL_TYPES_LIST})`
	end

	if typeof(entryType) ~= "string" then
		return `{label} has invalid "type" field (expected string, got {typeof(entryType)})`
	end

	local validator = controlValidators[entryType]
	if not validator then
		return `{label} has unknown type "{entryType}" (expected one of: {VALID_CONTROL_TYPES_LIST})`
	end

	local problem = validator(tbl)
	if problem then
		return `{label} ({entryType}): {problem}`
	end

	return nil
end

return validateControlTable
