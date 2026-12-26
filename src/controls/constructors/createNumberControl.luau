local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local assertControl = require("@root/controls/validation/assertControl")

type NumberControl = ControlTypes.NumberControl

local function createNumberControl(default: number?, range: NumberRange?, step: number?): NumberControl
	local control: NumberControl = {
		type = ControlType.Number,
		default = default,
		range = range,
		step = step,
	}

	assertControl(ControlType.Number, control)

	return control
end

return createNumberControl
