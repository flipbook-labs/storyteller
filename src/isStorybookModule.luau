local isStorybookModuleInternal = require("@root/validation/isStorybookModule")

--[=[
	Validates a given [Instance] is a Storybook module.

	No validation is performed on the internals of the module. Only name and class are checked.

	See [Storyteller.loadStorybookModule] for validation of the module source.

	@deprecated v1.20.0 -- Use `findStorybookModules` instead.
	@within Storyteller
	@tag Validation
	@tag Storybook
	@since 1.0.0
]=]
@deprecated
local function isStorybookModule(instance: Instance): boolean
	return isStorybookModuleInternal(instance)
end

return isStorybookModule
