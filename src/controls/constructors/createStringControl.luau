local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local assertControl = require("@root/controls/validation/assertControl")

type StringControl = ControlTypes.StringControl

local function createStringControl(default: string?): StringControl
	local control: StringControl = {
		type = ControlType.String,
		default = default,
	}

	assertControl(ControlType.String, control)

	return control
end

return createStringControl
