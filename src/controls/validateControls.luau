local ControlType = require("@root/controls/enums/ControlType")
local validate = require("@root/validate")

type ControlType = ControlType.ControlType

local STORY_CONTROL_VALUE_TYPES: { [string]: boolean } = {
	boolean = true,
	number = true,
	string = true,
	Color3 = true,
	DateTime = true,
	EnumItem = true,
	Instance = true,
}

local STORY_CONTROL_VALUE_LABEL = "boolean, number, string, Color3, DateTime, EnumItem, or Instance"

local SUPPORTED_UILABS_CONTROL_TYPES: { [string]: boolean } = {
	Boolean = true,
	Choose = true,
	Color3 = true,
	EnumList = true,
	Number = true,
	Object = true,
	RGBA = true,
	Slider = true,
	String = true,
}

local function isStoryControlValue(value: unknown): boolean
	return STORY_CONTROL_VALUE_TYPES[typeof(value)] == true
end

local function validateStoryControlValue(value: unknown, path: string?): string?
	if isStoryControlValue(value) then
		return nil
	end

	if path then
		return `"{path}" must be {STORY_CONTROL_VALUE_LABEL}, got {typeof(value)}`
	end
	return `expected {STORY_CONTROL_VALUE_LABEL}, got {typeof(value)}`
end

local function validateInputStoryControlValue(value: unknown, path: string?): string?
	if isStoryControlValue(value) then
		return nil
	end

	if typeof(value) == "table" then
		return validate.checkArray(value, validateStoryControlValue, path)
	end

	if path then
		return `"{path}" must be {STORY_CONTROL_VALUE_LABEL}, or an array of those, got {typeof(value)}`
	end
	return `expected {STORY_CONTROL_VALUE_LABEL}, or an array of those, got {typeof(value)}`
end

local function makeBaseControlValidator(defaultType: string): (tbl: { [unknown]: unknown }) -> string?
	return function(tbl)
		return validate.checkFieldType(tbl, "default", defaultType)
	end
end

local function validateNumberBasedControl(tbl: { [unknown]: unknown }): string?
	local fieldError = validate.checkFieldType(tbl, "default", "number")
		or validate.checkFieldType(tbl, "range", "NumberRange")
		or validate.checkFieldType(tbl, "step", "number")
	if fieldError then
		return fieldError
	end

	local default = tbl.default :: number?
	local range = tbl.range :: NumberRange?
	if default ~= nil and range ~= nil then
		if default < range.Min or default > range.Max then
			return `default value "{default}" must be a number within the range [{range.Min}, {range.Max}]`
		end
	end

	return nil
end

local function validateListCommon(tbl: { [unknown]: unknown }): string?
	if tbl.items == nil then
		return 'missing required field "items" (expected an array)'
	end

	return validate.checkArray(tbl.items, validateStoryControlValue, "items")
		or validate.checkFieldType(tbl, "sort", "function")
		or validate.checkFieldType(tbl, "tostring", "function")
end

local function validateSelectOneControl(tbl: { [unknown]: unknown }): string?
	local commonError = validateListCommon(tbl)
	if commonError then
		return commonError
	end

	if tbl.default ~= nil then
		local defaultError = validateStoryControlValue(tbl.default, "default")
		if defaultError then
			return defaultError
		end

		local items = tbl.items :: { unknown }
		if not table.find(items, tbl.default) then
			return `value "{tbl.default}" not found in 'items'`
		end
	end

	return nil
end

local function validateSelectManyControl(tbl: { [unknown]: unknown }): string?
	local commonError = validateListCommon(tbl)
	if commonError then
		return commonError
	end

	if tbl.default ~= nil then
		local defaultError = validate.checkArray(tbl.default, validateStoryControlValue, "default")
		if defaultError then
			return defaultError
		end

		local items = tbl.items :: { unknown }
		for _, defaultOption in tbl.default :: { unknown } do
			if not table.find(items, defaultOption) then
				return `value "{defaultOption}" not found in 'items'`
			end
		end
	end

	return nil
end

-- Mirrors every ControlType variant in ControlTypes.luau.
local CONTROL_VALIDATORS: { [string]: (tbl: { [unknown]: unknown }) -> string? } = {
	[ControlType.Boolean] = makeBaseControlValidator("boolean"),
	[ControlType.Check] = validateSelectManyControl,
	[ControlType.Color] = makeBaseControlValidator("Color3"),
	[ControlType.Date] = makeBaseControlValidator("DateTime"),
	[ControlType.MultiSelect] = validateSelectManyControl,
	[ControlType.Number] = validateNumberBasedControl,
	[ControlType.Object] = makeBaseControlValidator("Instance"),
	[ControlType.Radio] = validateSelectOneControl,
	[ControlType.Select] = validateSelectOneControl,
	[ControlType.Slider] = validateNumberBasedControl,
	[ControlType.String] = makeBaseControlValidator("string"),
}

local VALID_CONTROL_TYPES_LIST = (function(): string
	local names: { string } = {}
	for controlType in CONTROL_VALIDATORS do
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

local function validateControlByType(controlType: ControlType, control: unknown): string?
	if typeof(control) ~= "table" then
		return `expected a table, got {typeof(control)}`
	end

	local tbl = control :: { [unknown]: unknown }
	local entryType = rawget(tbl, "type")
	if entryType ~= controlType then
		local got = if typeof(entryType) == "string" then validate.formatLiteral(entryType) else typeof(entryType)
		return `"type" must be "{controlType}", got {got}`
	end

	local validator = CONTROL_VALIDATORS[controlType]
	if not validator then
		return `unknown control type "{controlType}"`
	end

	return validator(tbl)
end

local function assertControl(controlType: ControlType, control: unknown)
	local problem = validateControlByType(controlType, control)
	if problem then
		error(`Invalid {controlType} control: {problem}`, 3)
	end
end

local function validateControlTable(tbl: { [unknown]: unknown }, label: string): string?
	local entryType = rawget(tbl, "type")

	if entryType ~= nil then
		if typeof(entryType) ~= "string" then
			return `{label} has invalid "type" field (expected string, got {typeof(entryType)})`
		end

		local validator = CONTROL_VALIDATORS[entryType]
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

local function validateControlEntry(entry: unknown, controlName: string?): string?
	local label = if controlName then `control "{controlName}"` else "control"

	if typeof(entry) ~= "table" then
		if isStoryControlValue(entry) then
			return nil
		end
		return `{label} has unsupported value type "{typeof(entry)}" (expected boolean, number, string, Color3, DateTime, EnumItem, Instance, or a control table)`
	end

	return validateControlTable(entry :: { [unknown]: unknown }, label)
end

local function validateStoryControl(entry: unknown, controlName: string?): string?
	local label = if controlName then `control "{controlName}"` else "control"

	if typeof(entry) ~= "table" then
		return `{label} must be a control table, got {typeof(entry)}`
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

return {
	isStoryControlValue = isStoryControlValue,
	validateStoryControlValue = validateStoryControlValue,
	validateInputStoryControlValue = validateInputStoryControlValue,
	validateControlByType = validateControlByType,
	assertControl = assertControl,
	validateControlEntry = validateControlEntry,
	validateStoryControl = validateStoryControl,
	validateControlsSchema = validateControlsSchema,
}
