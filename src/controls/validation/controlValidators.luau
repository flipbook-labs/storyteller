local ControlType = require("@root/controls/enums/ControlType")
local checkArray = require("@root/validation/checkArray")
local checkFieldType = require("@root/validation/checkFieldType")
local validateStoryControlValue = require("@root/controls/validation/validateStoryControlValue")

local function makeBaseControlValidator(defaultType: string): (tbl: { [unknown]: unknown }) -> string?
	return function(tbl)
		return checkFieldType(tbl, "default", defaultType)
	end
end

local function validateNumberBasedControl(tbl: { [unknown]: unknown }): string?
	local fieldError = checkFieldType(tbl, "default", "number")
		or checkFieldType(tbl, "range", "NumberRange")
		or checkFieldType(tbl, "step", "number")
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

	return checkArray(tbl.items, validateStoryControlValue, "items")
		or checkFieldType(tbl, "sort", "function")
		or checkFieldType(tbl, "tostring", "function")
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
		local defaultError = checkArray(tbl.default, validateStoryControlValue, "default")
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
local controlValidators: { [string]: (tbl: { [unknown]: unknown }) -> string? } = {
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

return table.freeze(controlValidators)
