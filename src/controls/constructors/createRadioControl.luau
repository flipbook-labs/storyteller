local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local assertControl = require("@root/controls/validation/assertControl")

type RadioControl<T> = ControlTypes.RadioControl<T>
type RadioOptions<T> = ControlTypes.RadioOptions<T>

local function createRadioControl<T>(items: { T }, options: RadioOptions<T>?): RadioControl<T>
	local control: RadioControl<T> = {
		type = ControlType.Radio,
		items = items,
		default = if options then options.default else nil,
		tostring = if options then options.tostring else nil,
		sort = if options then options.sort else nil,
	}

	assertControl(ControlType.Radio, control)

	return control
end

return createRadioControl
