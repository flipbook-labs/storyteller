local StorytellerStore = require("@root/stores/StorytellerStore")
local types = require("@root/types")

type LoadedStorybook = types.LoadedStorybook

--[=[
	Returns the Storybooks loaded by Storyteller's shared runtime.

	This is a Charm getter for the shared runtime only; it does not start discovery. Call `startDiscovery` to start
	shared discovery.

	A provider with a custom `store` and its descendant hooks use that store instead. They do not start the shared
	runtime or supply results to this getter.

	@tag Storybook
	@within Storyteller
]=]
local function getLoadedStorybooks(): { LoadedStorybook }
	return StorytellerStore.get().getLoadedStorybooks()
end

return getLoadedStorybooks
