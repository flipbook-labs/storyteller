local StorytellerStore = require("@root/stores/StorytellerStore")

--[=[
	Starts Storyteller's shared discovery runtime and returns a cleanup function
	that releases the caller's lease.

	Pass `roots` (an array of `Instance`s) to set which DataModel subtrees the
	shared runtime searches. When discovery is not yet running, `roots` are
	applied before the first scan so the runtime does not scan `game`. Call
	`setDiscoveryRoots` to update the active roots while discovery is running.

	Omitting `roots` uses whatever roots are currently configured on the shared
	runtime (`game` by default). Default `game` scanning is deprecated and will
	be removed in Storyteller 2.0, where `roots` becomes required.

	Read discovered state through `getLoadedStorybooks`,
	`getUnavailableStorybooks`, and `getOrphanedStoryModules`.

	```lua
	local stopDiscovery = Storyteller.startDiscovery({ ReplicatedStorage, Workspace })

	-- Update roots later without restarting discovery
	Storyteller.setDiscoveryRoots({ ReplicatedStorage })

	-- When discovery is no longer needed
	stopDiscovery()
	```

	@tag Discovery
	@within Storyteller
]=]
local function startDiscovery(roots: { Instance }?): () -> ()
	local store = StorytellerStore.get()
	if roots ~= nil then
		store.setRoots(roots)
	end

	return store.acquire()
end

return startDiscovery
