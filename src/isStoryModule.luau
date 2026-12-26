local isStoryModuleInternal = require("@root/validation/isStoryModule")

--[=[
	Validates a given [Instance] is a Story.

	No validation is performed on the internals of the module. Only name and class are checked.

	See [Storyteller.loadStoryModule] for validation of the module source.

	@deprecated v1.20.0 -- Use `findOrphanedStoryModules` or `findStoryModules` instead.
	@tag Validation
	@tag Story
	@within Storyteller
	@since 0.1.0
]=]
@deprecated
local function isStoryModule(instance: Instance): boolean
	return isStoryModuleInternal(instance)
end

return isStoryModule
