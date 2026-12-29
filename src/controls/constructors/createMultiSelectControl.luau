local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local assertControl = require("@root/controls/validation/assertControl")

type MultiSelectControl<T> = ControlTypes.MultiSelectControl<T>
type MultiSelectOptions<T> = ControlTypes.MultiSelectOptions<T>

local function createMultiSelectControl<T>(items: { T }, options: MultiSelectOptions<T>?): MultiSelectControl<T>
	local control: MultiSelectControl<T> = {
		type = ControlType.MultiSelect,
		items = items,
		default = if options then options.default else nil,
		tostring = if options then options.tostring else nil,
		sort = if options then options.sort else nil,
	}

	assertControl(ControlType.MultiSelect, control)

	return control
end

return createMultiSelectControl
