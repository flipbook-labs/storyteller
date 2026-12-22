local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local assertControl = require("@root/controls/validation/assertControl")

type MultiSelectControl = ControlTypes.MultiSelectControl
type MultiSelectOptions = ControlTypes.MultiSelectOptions
type StoryControlValue = ControlTypes.StoryControlValue

local function createMultiSelectControl(items: { StoryControlValue }, options: MultiSelectOptions?): MultiSelectControl
	local control: MultiSelectControl = {
		type = ControlType.MultiSelect,
		items = items,
	}

	if options then
		control.default = options.default
		control.tostring = options.tostring
		control.sort = options.sort
	end

	assertControl(ControlType.MultiSelect, control)

	return control
end

return createMultiSelectControl
