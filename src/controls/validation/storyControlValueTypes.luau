-- Mirrors StoryControlValue in ControlTypes.luau.
local storyControlValueTypes: { string } = table.freeze({
	"boolean",
	"number",
	"string",
	"Color3",
	"DateTime",
	"EnumItem",
	"Instance",
})

return storyControlValueTypes
