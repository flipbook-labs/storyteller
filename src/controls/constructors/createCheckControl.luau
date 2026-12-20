local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local validateControls = require("@root/controls/validateControls")

type CheckControl = ControlTypes.CheckControl
type CheckOptions = ControlTypes.CheckOptions
type StoryControlValue = ControlTypes.StoryControlValue

local function createCheckControl(items: { StoryControlValue }, options: CheckOptions?): CheckControl
	local control: CheckControl = {
		type = ControlType.Check,
		items = items,
	}

	if options then
		for k, v in options do
			control[k] = v
		end
	end

	validateControls.assertControl(ControlType.Check, control)

	return control
end

return createCheckControl
