local ControlType = require("@root/controls/enums/ControlType")
local controlValidators = require("@root/controls/validation/controlValidators")
local validate = require("@root/validate")

type ControlType = ControlType.ControlType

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

	local validator = controlValidators[controlType]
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

return assertControl
