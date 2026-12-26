local isStoryModule = require("@root/validation/isStoryModule")

local function findStoryModulesUnder(parent: Instance): { ModuleScript }
	local candidates = (parent:QueryDescendants("ModuleScript") :: unknown) :: { ModuleScript }
	local storyModules: { ModuleScript } = {}

	for _, candidate in candidates do
		if isStoryModule(candidate) then
			table.insert(storyModules, candidate)
		end
	end

	return storyModules
end

return findStoryModulesUnder
