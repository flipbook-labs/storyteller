local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local assertControl = require("@root/controls/validation/assertControl")

type RadioControl = ControlTypes.RadioControl
type RadioOptions = ControlTypes.RadioOptions
type StoryControlValue = ControlTypes.StoryControlValue

local function createRadioControl(items: { StoryControlValue }, options: RadioOptions?): RadioControl
	local control: RadioControl = {
		type = ControlType.Radio,
		items = items,
	}

	if options then
		for k, v in options do
			control[k] = v
		end
	end

	assertControl(ControlType.Radio, control)

	return control
end

return createRadioControl
