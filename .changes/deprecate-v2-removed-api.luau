return {
	bump = "patch",
	category = "Changes",
	kind = "react",
	flags = { "Deprecated" },
	summary = "Deprecate legacy React, validation, loading, and renderer APIs slated for removal in Storyteller 2.0.",
	body = [[
The following APIs remain available in 1.x and are scheduled for removal in Storyteller 2.0:

- `isStoryModule`: use `findOrphanedStoryModules` or `findStoryModules` instead.
- `isStorybookModule`: use `findStorybookModules` instead.
- `loadStoryModule`: use `loadStories(...)[1]` instead.
- `useStorybooks`: use `getLoadedStorybooks` and `getUnavailableStorybooks` with `ReactCharm.useSignalState` instead.
- `useOrphanedStoryModules`: use `getOrphanedStoryModules` with `ReactCharm.useSignalState` instead.
- `useStory`: use `requestStoryModule` and `getStoryModuleRecord` with `ReactCharm.useSignalState` instead.
- `StoryContainer`: use `mountStory` instead.
- `StoryRenderer`: internal type with no public consumer, marked deprecated in comments.
- Default `theme = "Dark"` story prop in `mountStory`: use `colorMode` supplied as an extra prop instead.
]],
}
