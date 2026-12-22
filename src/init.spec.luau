local JestGlobals = require("@pkg/JestGlobals")
local ModuleLoader = require("@pkg/ModuleLoader")

local expect = JestGlobals.expect
local test = JestGlobals.test

test("Storyteller can be required", function()
	local Storyteller: unknown
	expect(function()
		Storyteller = require("@self")
	end).never.toThrow()

	expect(Storyteller).toBeDefined()
end)

test("exposes Storyteller discovery state", function()
	local Storyteller = require("@self")

	expect(Storyteller.getLoadedStorybooks()).toEqual({})
	expect(Storyteller.getUnavailableStorybooks()).toEqual({})
	expect(Storyteller.getOrphanedStoryModules()).toEqual({})
end)

test("Storyteller can be required in a ModuleLoader context", function()
	local loader = ModuleLoader.createModuleLoader()

	local Storyteller: unknown
	expect(function()
		Storyteller = loader.require(script.Parent :: ModuleScript)
	end).never.toThrow()

	expect(Storyteller).toBeDefined()
end)
