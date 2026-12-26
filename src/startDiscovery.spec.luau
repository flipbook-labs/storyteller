local JestGlobals = require("@pkg/JestGlobals")

local Storyteller = require("@root")
local StorytellerStore = require("@root/stores/StorytellerStore")
local waitFor = require("@root/test-utils/waitFor")

local afterEach = JestGlobals.afterEach
local beforeEach = JestGlobals.beforeEach
local expect = JestGlobals.expect
local test = JestGlobals.test

local originalGet = StorytellerStore.get
local containers: { Instance } = {}
local sharedStore: StorytellerStore.StorytellerStore
local stopCallbacks: { () -> () } = {}

local function createFolder(name: string): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	table.insert(containers, folder)
	return folder
end

local function addStorybook(parent: Instance, name: string, source: string?): ModuleScript
	local module = Instance.new("ModuleScript")
	module.Name = `{name}.storybook`
	module.Source = source or `return \{ name = "{name}", storyRoots = \{\} \}`
	module.Parent = parent
	return module
end

beforeEach(function()
	local initialRoot = createFolder("InitialUnusedRoot")
	sharedStore = StorytellerStore.new(initialRoot)
	StorytellerStore.get = function()
		return sharedStore
	end
end)

afterEach(function()
	for _, stop in stopCallbacks do
		stop()
	end
	table.clear(stopCallbacks)

	StorytellerStore.get = originalGet
	sharedStore.destroy()

	for _, container in containers do
		container:Destroy()
	end
	table.clear(containers)
end)

test("starts scoped discovery on a single root and updates live with setDiscoveryRoots", function()
	local rootA = createFolder("RootA")
	local rootB = createFolder("RootB")
	local excludedRoot = createFolder("ExcludedRoot")

	local loadCountA = Instance.new("IntValue")
	loadCountA.Name = "LoadCount"
	loadCountA.Parent = rootA

	local storybookA = addStorybook(
		rootA,
		"StorybookA",
		[[
			script.Parent.LoadCount.Value += 1
			return {
				name = "StorybookA",
				storyRoots = {},
			}
		]]
	)
	local orphanA = Instance.new("ModuleScript")
	orphanA.Name = "OrphanA.story"
	orphanA.Parent = rootA

	local storybookB = addStorybook(rootB, "StorybookB")
	local orphanB = Instance.new("ModuleScript")
	orphanB.Name = "OrphanB.story"
	orphanB.Parent = rootB

	local excludedStorybook = addStorybook(excludedRoot, "Excluded")

	local stop = Storyteller.startDiscovery(rootA)
	table.insert(stopCallbacks, stop)

	waitFor(function()
		expect(#Storyteller.getLoadedStorybooks()).toBe(1)
	end)
	expect(Storyteller.getLoadedStorybooks()[1].source).toBe(storybookA)
	expect(Storyteller.getOrphanedStoryModules()).toEqual({ orphanA })
	expect(table.find(sharedStore.getStorybookModules(), excludedStorybook)).toBeNil()

	-- Updating roots adds rootB without re-evaluating StorybookA.
	Storyteller.setDiscoveryRoots({ rootA :: Instance, rootB :: Instance })

	waitFor(function()
		expect(#Storyteller.getLoadedStorybooks()).toBe(2)
	end)
	expect(loadCountA.Value).toBe(1)
	expect(Storyteller.getOrphanedStoryModules()).toEqual({ orphanA, orphanB })
	expect(table.find(sharedStore.getStorybookModules(), excludedStorybook)).toBeNil()

	-- Narrowing to a single root unloads removed roots and keeps rootB.
	Storyteller.setDiscoveryRoots(rootB)

	waitFor(function()
		expect(#Storyteller.getLoadedStorybooks()).toBe(1)
	end)
	expect(Storyteller.getLoadedStorybooks()[1].source).toBe(storybookB)
	expect(Storyteller.getOrphanedStoryModules()).toEqual({ orphanB })

	stop()
	stop()

	expect(Storyteller.getLoadedStorybooks()).toEqual({})

	addStorybook(rootB, "AfterStop")
	task.wait(0.3)
	expect(Storyteller.getLoadedStorybooks()).toEqual({})
end)

test("keeps discovery running until the last lease is released", function()
	local rootA = createFolder("RootA")
	addStorybook(rootA, "StorybookA")

	local stopFirst = Storyteller.startDiscovery(rootA)
	local stopSecond = Storyteller.startDiscovery()
	table.insert(stopCallbacks, stopFirst)
	table.insert(stopCallbacks, stopSecond)

	waitFor(function()
		expect(#Storyteller.getLoadedStorybooks()).toBe(1)
	end)

	stopFirst()
	expect(#Storyteller.getLoadedStorybooks()).toBe(1)

	stopSecond()
	expect(Storyteller.getLoadedStorybooks()).toEqual({})
end)

test("applies setDiscoveryRoots called before startDiscovery without scanning the previous root", function()
	local ignoredInitialRoot = sharedStore.getRoots()[1]
	local ignoredStorybook = addStorybook(ignoredInitialRoot, "IgnoredInitial")

	local targetRoot = createFolder("TargetRoot")
	local targetStorybook = addStorybook(targetRoot, "Target")

	Storyteller.setDiscoveryRoots({ targetRoot :: Instance })

	local stop = Storyteller.startDiscovery()
	table.insert(stopCallbacks, stop)

	waitFor(function()
		expect(#Storyteller.getLoadedStorybooks()).toBe(1)
	end)
	expect(Storyteller.getLoadedStorybooks()[1].source).toBe(targetStorybook)
	expect(table.find(sharedStore.getStorybookModules(), ignoredStorybook)).toBeNil()
end)
