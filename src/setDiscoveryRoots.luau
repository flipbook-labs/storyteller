local StorytellerStore = require("@root/stores/StorytellerStore")

--[=[
	Updates the DataModel subtrees that Storyteller's shared discovery runtime
	searches for Storybooks and Stories.

	When discovery is already running, the runtime rescans right away, unloading
	Storybooks under removed roots and queuing Storybooks under added roots
	without re-evaluating Storybooks in roots that stayed in the list. When
	discovery is not running, the roots are saved for the next `startDiscovery`
	call that omits `roots`.

	@tag Discovery
	@within Storyteller
]=]
local function setDiscoveryRoots(roots: { Instance })
	StorytellerStore.get().setRoots(roots)
end

return setDiscoveryRoots
