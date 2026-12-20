return {
	name = "UI Labs",
	storyRoots = {
		script.Parent.stories,
	},
	-- `groupRoots` tells UI Labs to show each story root as its own folder.
	-- Storyteller ignores it, since grouping is up to the app that lists the
	-- stories. It's set here to check that a storybook with it still loads.
	groupRoots = true,
}
