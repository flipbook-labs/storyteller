local ControlTypes = require("@root/controls/ControlTypes")
local validateControls = require("@root/controls/validateControls")

type StoryControlValue = ControlTypes.StoryControlValue

local function toStoryControlValue<T>(value: T): StoryControlValue?
	if validateControls.isStoryControlValue(value) then
		return (value :: unknown) :: StoryControlValue
	end
	return nil
end

return toStoryControlValue
