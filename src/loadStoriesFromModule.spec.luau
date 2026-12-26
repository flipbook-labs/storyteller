local JestGlobals = require("@pkg/JestGlobals")
local ModuleLoader = require("@pkg/ModuleLoader")

local loadStoriesFromModule = require("./loadStoriesFromModule")
local types = require("@root/types")

local expect = JestGlobals.expect
local test = JestGlobals.test

test("forwards to loadStories and passes the provided loader", function()
	local root = Instance.new("Folder")

	local dependency = Instance.new("ModuleScript")
	dependency.Name = "Dependency"
	dependency.Source = [[return { label = "from-source" }]]
	dependency.Parent = root

	local storybook: types.LoadedStorybook = {
		name = "Plain Storybook",
		storyRoots = {},
		source = Instance.new("ModuleScript"),
	}

	local storyModule = Instance.new("ModuleScript")
	storyModule.Name = "Buttons.story"
	storyModule.Source = [[
		local dep = require(script.Parent.Dependency)
		return {
			stories = {
				{ id = "primary", name = dep.label, story = function() end },
				{ id = "secondary", name = "Secondary", story = function() end },
			},
		}
	]]
	storyModule.Parent = root

	local loader = ModuleLoader.createModuleLoader()
	loader.cache(dependency, { label = "from-provided-loader" })

	local stories = loadStoriesFromModule(storyModule, storybook, loader)

	expect(#stories).toBe(2)
	expect(stories[1].id).toBe("primary")
	expect(stories[1].name).toBe("from-provided-loader")
	expect(stories[2].id).toBe("secondary")

	root:Destroy()
end)
