local JestGlobals = require("@pkg/JestGlobals")

local findStoryModulesUnder = require("./findStoryModulesUnder")

local beforeEach = JestGlobals.beforeEach
local expect = JestGlobals.expect
local test = JestGlobals.test

local container: Folder

beforeEach(function()
	container = Instance.new("Folder")
end)

test("find all story modules under a parent", function()
	local storyModule = Instance.new("ModuleScript")
	storyModule.Name = "Sample.story"
	storyModule.Parent = container

	-- Add Folders above the container to build out a nested hierarchy
	for _ = 1, 10 do
		local folder = Instance.new("Folder")
		container.Parent = folder
		container = folder
	end

	expect(findStoryModulesUnder(container)).toEqual({
		storyModule,
	})
end)
