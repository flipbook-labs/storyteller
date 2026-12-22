local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local assertControl = require("@root/controls/validation/assertControl")

type CheckControl = ControlTypes.CheckControl
type CheckOptions = ControlTypes.CheckOptions
type StoryControlValue = ControlTypes.StoryControlValue

local function createCheckControl(items: { StoryControlValue }, options: CheckOptions?): CheckControl
	local control: CheckControl = {
		type = ControlType.Check,
		items = items,
	}

	if options then
		control.default = options.default
		control.tostring = options.tostring
		control.sort = options.sort
	end

	assertControl(ControlType.Check, control)

	return control
end

return createCheckControl
