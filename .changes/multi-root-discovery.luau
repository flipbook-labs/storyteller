return {
	bump = "minor",
	category = "Features",
	kind = "discovery",
	flags = { "Deprecated" },
	summary = "Add startDiscovery and setDiscoveryRoots for scoped multi-root discovery, and deprecate StorytellerProvider and default game scanning.",
	body = "Call `Storyteller.startDiscovery(roots)` with an `Instance` or array of `Instance`s to start scoped discovery, and `Storyteller.setDiscoveryRoots(roots)` to update active roots live. `StorytellerProvider` and omitting `roots` to scan `game` remain supported in 1.x and will be removed in Storyteller 2.0.",
}
