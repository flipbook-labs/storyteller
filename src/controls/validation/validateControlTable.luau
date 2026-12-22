local controlValidators = require("@root/controls/validation/controlValidators")

local SUPPORTED_UILABS_CONTROL_TYPES: { [string]: boolean } = table.freeze({
	Boolean = true,
	Choose = true,
	Color3 = true,
	EnumList = true,
	Number = true,
	Object = true,
	RGBA = true,
	Slider = true,
	String = true,
})

local VALID_CONTROL_TYPES_LIST = (function(): string
	local names: { string } = {}
	for controlType in controlValidators do
		table.insert(names, controlType)
	end
	table.sort(names)
	return table.concat(names, ", ")
end)()

local function isLegacyPrimitive(value: unknown): boolean
	local valueType = typeof(value)
	return valueType == "boolean" or valueType == "number" or valueType == "string" or valueType == "EnumItem"
end

local function describeLegacyArrayTable(tbl: { [unknown]: unknown }, label: string): string?
	if next(tbl) == nil then
		return nil
	end

	local count = 0
	local maxIndex = 0
	for key in tbl do
		if typeof(key) ~= "number" or key < 1 or math.floor(key) ~= key then
			return nil
		end
		count += 1
		if key > maxIndex then
			maxIndex = key
		end
	end

	if count ~= maxIndex then
		return nil
	end

	for index = 1, maxIndex do
		local item = tbl[index]
		if not isLegacyPrimitive(item) then
			return `{label} is a table without a "type" field (item [{index}] is {typeof(item)}; legacy list controls only support boolean, number, string, and EnumItem)`
		end
	end

	return `{label} is a legacy list control that cannot be mixed with newer control formats (use createSelectControl or \{ type = "Select", items = ... \})`
end

local function describeUILabsTable(tbl: { [unknown]: unknown }, label: string): string?
	local uiLabsEntryType = rawget(tbl, "EntryType")
	local uiLabsType = rawget(tbl, "Type")
	local hasControlValue = rawget(tbl, "ControlValue") ~= nil

	if uiLabsEntryType == "ControlGroup" then
		return `{label} is a UI Labs ControlGroup that could not be migrated`
	end

	if uiLabsEntryType == "Control" or (hasControlValue and typeof(uiLabsType) == "string") then
		if typeof(uiLabsType) == "string" then
			if not SUPPORTED_UILABS_CONTROL_TYPES[uiLabsType] then
				return `{label} uses unsupported UI Labs control type "{uiLabsType}"`
			end
			if uiLabsType ~= "Object" and not hasControlValue then
				return `{label} is a UI Labs "{uiLabsType}" control missing "ControlValue"`
			end
			return `{label} is a UI Labs "{uiLabsType}" control that could not be migrated (all controls in a schema must use a compatible format)`
		end
		return `{label} looks like a UI Labs control that could not be migrated`
	end

	return nil
end

local function validateControlTable(tbl: { [unknown]: unknown }, label: string): string?
	local entryType = rawget(tbl, "type")

	if entryType ~= nil then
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

	local uiLabsProblem = describeUILabsTable(tbl, label)
	if uiLabsProblem then
		return uiLabsProblem
	end

	local legacyProblem = describeLegacyArrayTable(tbl, label)
	if legacyProblem then
		return legacyProblem
	end

	return `{label} is a table without a "type" field (expected a control definition with "type" set to one of: {VALID_CONTROL_TYPES_LIST})`
end

return validateControlTable
