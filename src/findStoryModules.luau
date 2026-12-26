local Sift = require("@pkg/Sift")

local findStoryModulesUnder = require("@root/findStoryModulesUnder")
local types = require("@root/types")

--[=[
	Discovers all Story modules that are managed by the given Storybook.

	@tag Storybook
	@tag Story
	@tag Discovery
	@within Storyteller
]=]
local function findStoryModules(storybook: types.LoadedStorybook): { ModuleScript }
	local storyModules: { ModuleScript } = {}
	for _, root in storybook.storyRoots do
		storyModules = Sift.List.join(storyModules, findStoryModulesUnder(root)) :: { ModuleScript }
	end
	return storyModules
end

return findStoryModules
