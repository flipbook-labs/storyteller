local StorytellerStore = require("@root/stores/StorytellerStore")

--[=[
	Updates the DataModel containers that Storyteller's shared discovery runtime
	searches for Storybooks and Stories.

	Accepts either a single `Instance` or an array of `Instance`s. When
	discovery is already running, matches update immediately without
	re-evaluating Storybooks in roots that stayed in the list. When discovery
	has not started yet, the roots are saved for the next `startDiscovery` call.

	@tag Discovery
	@within Storyteller
]=]
local function setDiscoveryRoots(roots: Instance | { Instance })
	StorytellerStore.get().setRoots(roots)
end

return setDiscoveryRoots
