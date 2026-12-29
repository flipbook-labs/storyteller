local storyControlValueTypes = require("@root/controls/validation/storyControlValueTypes")

local function isStoryControlValue(value: unknown): boolean
	return table.find(storyControlValueTypes, typeof(value)) ~= nil
end

return isStoryControlValue
