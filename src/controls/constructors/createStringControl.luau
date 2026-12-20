local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local validateControls = require("@root/controls/validateControls")

type StringControl = ControlTypes.StringControl

local function createStringControl(default: string?): StringControl
	local control: StringControl = {
		type = ControlType.String,
		default = default,
	}

	validateControls.assertControl(ControlType.String, control)

	return control
end

return createStringControl
