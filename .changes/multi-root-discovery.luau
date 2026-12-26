return {
	bump = "minor",
	category = "Features",
	kind = "discovery",
	flags = { "Deprecated" },
	summary = "Accept a roots prop on StorytellerProvider to scope discovery, and deprecate scanning game by default.",
	body = "Pass an `Instance` or array of `Instance`s to `StorytellerProvider`'s `roots` prop to limit discovery to those containers. Omitting `roots` continues to scan `game` during 1.x and will be removed in Storyteller 2.0.",
}
