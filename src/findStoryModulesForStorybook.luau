local findStoryModules = require("@root/findStoryModules")
local types = require("@root/types")

--[=[
	Discovers all Story modules that are managed by the given Storybook.

	@tag Storybook
	@tag Story
	@tag Discovery
	@within Storyteller
	@since 0.1.0
	@deprecated v1.20.0 -- Use `findStoryModules` instead.
]=]
@deprecated
local function findStoryModulesForStorybook(storybook: types.LoadedStorybook): { ModuleScript }
	return findStoryModules(storybook)
end

return findStoryModulesForStorybook
