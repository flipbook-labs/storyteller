local ControlTypes = require("@root/controls/ControlTypes")
local isStoryControlValue = require("@root/controls/validation/isStoryControlValue")

type StoryControlValue = ControlTypes.StoryControlValue

local function toStoryControlValue<T>(value: T): StoryControlValue?
	if isStoryControlValue(value) then
		return (value :: unknown) :: StoryControlValue
	end
	return nil
end

return toStoryControlValue
