local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local validateControls = require("@root/controls/validateControls")

type ObjectControl = ControlTypes.ObjectControl

local function createObjectControl(default: Instance?): ObjectControl
	local control: ObjectControl = {
		type = ControlType.Object,
		default = default,
	}

	validateControls.assertControl(ControlType.Object, control)

	return control
end

return createObjectControl
