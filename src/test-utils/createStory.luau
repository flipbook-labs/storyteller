local Sift = require("@pkg/Sift")

local migrateControlsSchema = require("@root/controls/migrateControlsSchema")
local types = require("@root/types")

local function createStory<T>(partial: {
	story: T,
	[string]: unknown,
}): types.LoadedStory<T>
	local story = Sift.Dictionary.join({
		id = "sample",
		name = "Sample",
		source = Instance.new("ModuleScript"),
		storybook = {
			name = "Storybook",
			source = Instance.new("ModuleScript"),
			storyRoots = {},
		},
	}, partial) :: types.LoadedStory<T>

	if story.controls then
		story.controls = migrateControlsSchema(story.controls)
	end

	return story
end

return createStory
