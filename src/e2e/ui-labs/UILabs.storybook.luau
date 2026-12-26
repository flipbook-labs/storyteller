local stories = assert((script.Parent :: Instance):FindFirstChild("stories"), "expected stories folder")

return {
	name = "UI Labs",
	storyRoots = {
		stories,
	},
	-- `groupRoots` tells UI Labs to show each story root as its own folder.
	-- Storyteller ignores it, since grouping is up to the app that lists the
	-- stories. It's set here to check that a storybook with it still loads.
	groupRoots = true,
}
