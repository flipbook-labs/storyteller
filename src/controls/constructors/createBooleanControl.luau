local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local validateControls = require("@root/controls/validateControls")

type BooleanControl = ControlTypes.BooleanControl

local function createBooleanControl(default: boolean?): BooleanControl
	local control: BooleanControl = {
		type = ControlType.Boolean,
		default = default,
	}

	validateControls.assertControl(ControlType.Boolean, control)

	return control
end

return createBooleanControl
