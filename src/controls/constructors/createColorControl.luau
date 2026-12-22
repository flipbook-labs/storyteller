local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local assertControl = require("@root/controls/validation/assertControl")

type ColorControl = ControlTypes.ColorControl

local function createColorControl(default: Color3?): ColorControl
	local control: ColorControl = {
		type = ControlType.Color,
		default = default,
	}

	assertControl(ControlType.Color, control)

	return control
end

return createColorControl
