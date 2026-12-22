local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local assertControl = require("@root/controls/validation/assertControl")

type SelectControl<T> = ControlTypes.SelectControl<T>
type SelectOptions<T> = ControlTypes.SelectOptions<T>

local function createSelectControl<T>(items: { T }, options: SelectOptions<T>?): SelectControl<T>
	local control: SelectControl<T> = {
		type = ControlType.Select,
		items = items,
		default = if options then options.default else nil,
		tostring = if options then options.tostring else nil,
		sort = if options then options.sort else nil,
	}

	assertControl(ControlType.Select, control)

	return control
end

return createSelectControl
