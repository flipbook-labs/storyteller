local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local assertControl = require("@root/controls/validation/assertControl")

type CheckControl<T> = ControlTypes.CheckControl<T>
type CheckOptions<T> = ControlTypes.CheckOptions<T>

local function createCheckControl<T>(items: { T }, options: CheckOptions<T>?): CheckControl<T>
	local control: CheckControl<T> = {
		type = ControlType.Check,
		items = items,
		default = if options then options.default else nil,
		tostring = if options then options.tostring else nil,
		sort = if options then options.sort else nil,
	}

	assertControl(ControlType.Check, control)

	return control
end

return createCheckControl
