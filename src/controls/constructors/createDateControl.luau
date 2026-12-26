local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local assertControl = require("@root/controls/validation/assertControl")

type DateControl = ControlTypes.DateControl

local function createDateControl(default: DateTime?): DateControl
	local control: DateControl = {
		type = ControlType.Date,
		default = default,
	}

	assertControl(ControlType.Date, control)

	return control
end

return createDateControl
