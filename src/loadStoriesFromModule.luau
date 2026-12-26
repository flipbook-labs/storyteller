local ModuleLoader = require("@pkg/ModuleLoader")

local loadStories = require("@root/loadStories")
local types = require("@root/types")

type LoadedStorybook = types.LoadedStorybook
type LoadedStory<T> = types.LoadedStory<T>
type ModuleLoader = ModuleLoader.ModuleLoader

--[=[
	Loads every Story defined by a Story module.

	@tag Story
	@tag Module Loading
	@within Storyteller
	@deprecated v1.20.0 -- Use `loadStories` instead.
]=]
@deprecated
local function loadStoriesFromModule<T>(
	storyModule: ModuleScript,
	storybook: LoadedStorybook,
	providedLoader: ModuleLoader?
): { LoadedStory<T> }
	return loadStories(storyModule, storybook, providedLoader)
end

return loadStoriesFromModule
