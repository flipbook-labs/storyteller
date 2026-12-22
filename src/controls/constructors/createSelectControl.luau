local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local assertControl = require("@root/controls/validation/assertControl")

type SelectControl = ControlTypes.SelectControl
type SelectOptions = ControlTypes.SelectOptions
type StoryControlValue = ControlTypes.StoryControlValue

local function createSelectControl(items: { StoryControlValue }, options: SelectOptions?): SelectControl
	local control: SelectControl = {
		type = ControlType.Select,
		items = items,
	}

	if options then
		control.default = options.default
		control.tostring = options.tostring
		control.sort = options.sort
	end

	assertControl(ControlType.Select, control)

	return control
end

return createSelectControl
