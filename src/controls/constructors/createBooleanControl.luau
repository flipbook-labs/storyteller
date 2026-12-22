local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local assertControl = require("@root/controls/validation/assertControl")

type BooleanControl = ControlTypes.BooleanControl

local function createBooleanControl(default: boolean?): BooleanControl
	local control: BooleanControl = {
		type = ControlType.Boolean,
		default = default,
	}

	assertControl(ControlType.Boolean, control)

	return control
end

return createBooleanControl
