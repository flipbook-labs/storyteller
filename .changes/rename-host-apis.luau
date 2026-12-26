return {
	bump = "minor",
	category = "Features",
	kind = "renderers",
	flags = { "Deprecated" },
	summary = "Add `findStoryModules`, `loadStories`, and `mountStory` with initial options and safe teardown, deprecating their older names.",
	body = [[
`findStoryModules`, `loadStories`, and `mountStory` replace `findStoryModulesForStorybook`, `loadStoriesFromModule`, and `render`. `mountStory` returns a `MountedStory` handle and accepts an optional `MountStoryOptions` table with `controls` and `extraProps` for the initial mount. If a renderer's `unmount` throws, `mountStory` logs a warning and still clears the container.

The older names and `RenderLifecycle` remain exported as deprecated aliases until 2.0.
]],
}
