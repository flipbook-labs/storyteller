local STORY_CONTROL_VALUE_TYPES: { [string]: boolean } = table.freeze({
	boolean = true,
	number = true,
	string = true,
	Color3 = true,
	DateTime = true,
	EnumItem = true,
	Instance = true,
})

local function isStoryControlValue(value: unknown): boolean
	return STORY_CONTROL_VALUE_TYPES[typeof(value)] == true
end

return isStoryControlValue
