local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local assertControl = require("@root/controls/validation/assertControl")

type ObjectControl = ControlTypes.ObjectControl

local function createObjectControl(default: Instance?): ObjectControl
	local control: ObjectControl = {
		type = ControlType.Object,
		default = default,
	}

	assertControl(ControlType.Object, control)

	return control
end

return createObjectControl
