local ModuleLoader = require("@pkg/ModuleLoader")

local loadStoryModuleData = require("@root/loadStoryModuleData")
local types = require("@root/types")

type LoadedStorybook = types.LoadedStorybook
type LoadedStory<T> = types.LoadedStory<T>
type ModuleLoader = ModuleLoader.ModuleLoader

--[=[
	Loads every Story defined by a Story module.

	A Story module can define a single Story, or a group of Stories under
	`stories` as an array or a dictionary. Group-level `summary`, `controls`,
	`packages`, `props`, and `journeys` become defaults for each Story. Stories
	are returned in array order, or sorted by key for dictionaries. See the
	[Story format](/storyteller/reference/story-format/#multiple-stories-in-one-module)
	for details.

	Pass a [ModuleLoader](https://github.com/flipbook-labs/module-loader) as
	`providedLoader` to share a loader cache across calls. Otherwise Storyteller
	creates a fresh loader for this call.

	This function throws if the module does not conform to the Story format, if
	two Stories in the module share an id, or if requiring the module throws.

	@tag Story
	@tag Module Loading
	@within Storyteller
]=]
local function loadStories<T>(
	storyModule: ModuleScript,
	storybook: LoadedStorybook,
	providedLoader: ModuleLoader?
): { LoadedStory<T> }
	return loadStoryModuleData(storyModule, storybook, providedLoader).stories
end

return loadStories
