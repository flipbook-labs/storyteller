local StorytellerStore = require("@root/stores/StorytellerStore")

--[=[
	Starts Storyteller's shared discovery runtime and returns a cleanup function
	that releases the caller's lease.

	Pass `roots` (an `Instance` or array of `Instance`s) to scope discovery to
	specific DataModel containers. Roots are applied before discovery begins so
	the runtime never scans `game` when `roots` is provided. Call
	`setDiscoveryRoots` to update the active roots while discovery is running.

	Omitting `roots` falls back to whatever roots are currently configured on
	the shared runtime (`game` by default). Default `game` scanning is
	deprecated and will be removed in Storyteller 2.0, where `roots` becomes
	required.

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
local function startDiscovery(roots: (Instance | { Instance })?): () -> ()
	local store = StorytellerStore.get()
	if roots ~= nil then
		store.setRoots(roots)
	end

	return store.acquire()
end

return startDiscovery
