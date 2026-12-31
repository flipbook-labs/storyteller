local Archivist = require("@pkg/Archivist")
local Charm = require("@pkg/Charm")
local JestGlobals = require("@pkg/JestGlobals")

local logger = require("@root/logger")
local new = require("@root/test-utils/new")
local waitFor = require("@root/test-utils/waitFor")

local RequestPriority = require("@root/stores/enums/RequestPriority")
local StorytellerStore = require("./StorytellerStore")
local types = require("@root/types")

local beforeEach = JestGlobals.beforeEach
local describe = JestGlobals.describe
local expect = JestGlobals.expect
local test = JestGlobals.test
local afterEach = JestGlobals.afterEach

type StoryRequest = types.StoryRequest

local store: StorytellerStore.StorytellerStore

afterEach(function()
	store.destroy()
end)

test("classifies one scan into stable story and storybook snapshots", function()
	local folder = Instance.new("Folder")
	local story = new("ModuleScript", { Name = "Example.story", Parent = folder })
	local storybook = new("ModuleScript", {
		Name = "Example.storybook",
		Source = "return { storyRoots = {} }",
		Parent = folder,
	})
	local scanCount = 0
	local root = (
		{
			IsA = function(_self, selector: string)
				return folder:IsA(selector)
			end,
			QueryDescendants = function(_self, selector: string)
				scanCount += 1
				expect(selector).toBe("ModuleScript")
				return folder:QueryDescendants(selector)
			end,
			Destroying = folder.Destroying,
		} :: unknown
	) :: Instance

	store = StorytellerStore.new({ root })
	store.start()

	expect(scanCount).toBe(1)
	expect(store.getStoryModules()).toEqual({ story })
	expect(store.getStorybookModules()).toEqual({ storybook })

	local stories = store.getStoryModules()
	local storybooks = store.getStorybookModules()

	waitFor(function()
		expect(scanCount >= 2).toBe(true)
	end)

	expect(store.getStoryModules()).toBe(stories)
	expect(store.getStorybookModules()).toBe(storybooks)
	folder:Destroy()
end)

test("collects all relevant ModuleScripts under the root", function()
	local storyA = new("ModuleScript")
	local storyB = new("ModuleScript")
	local storyC = new("ModuleScript")
	local storyD = new("ModuleScript")

	local storybookA = new("ModuleScript")
	local storybookB = new("ModuleScript")

	local root = new("Folder", nil, {
		Folder = new("Folder", nil, {
			Folder = new("Folder", nil, {
				Folder = new("Folder", nil, {
					["A.story"] = storyA,
				}),
				AnotherFolder = new("Folder", nil, {
					["B.story"] = storyB,
				}),
				AndOneMoreFolder = new("Folder", nil, {
					Folder = new("Folder", nil, {
						Folder = new("Folder", nil, {
							Folder = new("Folder", nil, {
								["C.story"] = storyC,
							}),
						}),
					}),
					ModuleScriptA = new("ModuleScript"),
					ModuleScriptB = new("ModuleScript"),
					ModuleScriptC = new("ModuleScript"),
				}),
				["D.story"] = storyD,
				ModuleScript = new("ModuleScript"),
			}),
			["A.storybook"] = storybookA,
			ModuleScriptA = new("ModuleScript"),
			ModuleScriptB = new("ModuleScript"),
			ModuleScriptC = new("ModuleScript"),
		}),
		["B.storybook"] = storybookB,
	})

	store = StorytellerStore.new({ root })
	store.start()

	waitFor(function()
		expect(store.getStoryModules()).toEqual(expect.arrayContaining({
			storyA,
			storyB,
			storyC,
			storyD,
		}))
		expect(store.getStorybookModules()).toEqual(expect.arrayContaining({ storybookA, storybookB }))
	end)
end)

test("discovers hundreds of story modules without loading them", function()
	local root = Instance.new("Folder")
	local loadCount = Instance.new("IntValue")
	loadCount.Name = "LoadCount"
	loadCount.Parent = root

	for index = 1, 250 do
		local storyModule = Instance.new("ModuleScript")
		storyModule.Name = `Story{index}.story`
		storyModule.Source = [[
			script.Parent.LoadCount.Value += 1
			return {
				story = function() end,
			}
		]]
		storyModule.Parent = root
	end

	store = StorytellerStore.new({ root })
	store.start()

	waitFor(function()
		expect(#store.getStoryModules()).toBe(250)
	end)

	expect(loadCount.Value).toBe(0)
	local recordKey = next(store.getStoryModuleRecords())
	expect(recordKey).toBeUndefined()
end)

test("parses each Storybook module into a LoadedStorybook or UnavailableStorybook", function()
	local validStorybook = Instance.new("ModuleScript")
	validStorybook.Source = [[
		return {
			storyRoots = {}
		}
	]]

	local storybookThatThrows = Instance.new("ModuleScript")
	storybookThatThrows.Source = [[
		error("Something went wrong!")
	]]

	local invalidStorybook = Instance.new("ModuleScript")
	invalidStorybook.Source = [[
		return {}
	]]

	local root = new("Folder", nil, {
		["ValidStorybook.storybook"] = validStorybook :: Instance,
		["StorybookThatThrows.storybook"] = storybookThatThrows :: Instance,
		["InvalidStorybook.storybook"] = invalidStorybook :: Instance,
	})

	store = StorytellerStore.new({ root })
	store.start()

	waitFor(function()
		expect(#store.getLoadedStorybooks()).toBe(1)
		expect(#store.getUnavailableStorybooks()).toBe(2)
	end)
end)

test("warns with the Storybook's path and error when it fails to load", function()
	local storybookThatThrows = Instance.new("ModuleScript")
	storybookThatThrows.Source = [[
		error("Something went wrong!")
	]]

	local root = new("Folder", nil, {
		["StorybookThatThrows.storybook"] = storybookThatThrows :: Instance,
	})

	local warnings: { Archivist.LogRecord } = {}
	local sink = Archivist.createCallbackSink(function(record)
		if record.level == "Warn" then
			table.insert(warnings, record)
		end
	end)
	logger.addSink(sink)

	store = StorytellerStore.new({ root })
	store.start()

	waitFor(function()
		expect(#store.getUnavailableStorybooks()).toBe(1)
	end)
	logger.removeSink(sink)

	expect(#warnings).toBe(1)
	expect(warnings[1].args[2]).toBe(storybookThatThrows:GetFullName())
	expect(tostring(warnings[1].args[3])).toMatch("Something went wrong!")
end)

test("evaluates each Storybook once during initial discovery", function()
	local root = Instance.new("Folder")
	local loadCount = Instance.new("IntValue")
	loadCount.Name = "LoadCount"
	loadCount.Parent = root

	local storybookModule = Instance.new("ModuleScript")
	storybookModule.Name = "Counting.storybook"
	storybookModule.Source = [[
		script.Parent.LoadCount.Value += 1
		return {
			storyRoots = {},
		}
	]]
	storybookModule.Parent = root

	store = StorytellerStore.new({ root })
	store.start()

	waitFor(function()
		expect(#store.getLoadedStorybooks()).toBe(1)
	end)
	expect(loadCount.Value).toBe(1)
end)

test("defers initial Storybook evaluation until after start returns", function()
	local root = Instance.new("Folder")
	local loadCount = Instance.new("IntValue")
	loadCount.Name = "LoadCount"
	loadCount.Parent = root

	for index = 1, 3 do
		local storybookModule = Instance.new("ModuleScript")
		storybookModule.Name = `Counting{index}.storybook`
		storybookModule.Source = [[
			script.Parent.LoadCount.Value += 1
			return {
				storyRoots = {},
			}
		]]
		storybookModule.Parent = root
	end

	store = StorytellerStore.new({ root })
	store.start()

	expect(loadCount.Value).toBe(0)
	waitFor(function()
		expect(#store.getLoadedStorybooks()).toBe(3)
	end)
	expect(loadCount.Value).toBe(3)
end)

test("get() returns the same shared store on every call", function()
	local first = StorytellerStore.get()
	store = first

	expect(StorytellerStore.get()).toBe(first)
end)

describe("recomputing Story and Storybook modules", function()
	test("never recomputes when a non-matching ModuleScript is added or removed", function()
		local root = new("Folder")

		store = StorytellerStore.new({ root })
		store.start()

		waitFor(function()
			expect(#store.getStoryModules()).toBe(0)
			expect(#store.getStorybookModules()).toBe(0)
		end)

		-- Any time a ModuleScript gets added or removed from the DM, or its Name or
		-- Source changes, we need to recompute the Story and Storybook modules

		local prevStoryModules = store.getStoryModules()
		local prevStorybookModules = store.getStorybookModules()

		local moduleScript = new("ModuleScript")

		moduleScript.Parent = root

		-- The new ModuleScript doesn't match either query yet, so we expect no
		-- changes
		waitFor(function()
			expect(store.getStoryModules()).toBe(prevStoryModules)
			expect(#store.getStoryModules()).toBe(0)
			expect(store.getStorybookModules()).toBe(prevStorybookModules)
			expect(#store.getStorybookModules()).toBe(0)
		end)

		moduleScript.Parent = nil

		-- Same as before. Non-matching ModuleScript was removed, so no changes
		-- necessary
		waitFor(function()
			expect(store.getStoryModules()).toBe(prevStoryModules)
			expect(#store.getStoryModules()).toBe(0)
			expect(store.getStorybookModules()).toBe(prevStorybookModules)
			expect(#store.getStorybookModules()).toBe(0)
		end)
	end)

	test("recomputes when a Story module is added or removed", function()
		local root = new("Folder")

		store = StorytellerStore.new({ root })
		store.start()

		expect(#store.getStoryModules()).toBe(0)

		local prevStoryModules = store.getStoryModules()

		local moduleScript = Instance.new("ModuleScript")

		moduleScript.Parent = root
		task.wait()

		-- A new ModuleScript was added which means we need to recalculate the
		-- Story modules, but since the ModuleScript has no Story
		-- characteristics we still get back 0 modules and the same table
		local storyModules = store.getStoryModules()
		expect(#storyModules).toBe(0)
		expect(storyModules).toBe(prevStoryModules)
		prevStoryModules = storyModules

		moduleScript.Name = "Foo.story"

		-- The ModuleScript was renamed to become a Story. That's all that's
		-- needed to get picked up
		waitFor(function()
			storyModules = store.getStoryModules()
			expect(#storyModules).toBe(1)
			expect(storyModules).never.toBe(prevStoryModules)
		end)
		prevStoryModules = storyModules

		moduleScript.Parent = nil

		waitFor(function()
			storyModules = store.getStoryModules()
			expect(#storyModules).toBe(0)
			expect(storyModules).never.toBe(prevStoryModules)
		end)
	end)

	test("recomputes when a Storybook module is added or removed", function()
		local root = new("Folder")

		store = StorytellerStore.new({ root })
		store.start()

		expect(#store.getStorybookModules()).toBe(0)

		local prevStorybookModules = store.getStorybookModules()

		local moduleScript = Instance.new("ModuleScript")

		moduleScript.Parent = root
		task.wait()

		-- A new ModuleScript was added which means we need to recalculate the
		-- Storybook modules, but since the ModuleScript has no Storybook
		-- characteristics we still get back 0 modules
		local storybookModules = store.getStorybookModules()
		expect(#storybookModules).toBe(0)
		expect(storybookModules).toBe(prevStorybookModules)
		prevStorybookModules = storybookModules

		moduleScript.Name = "Foo.storybook"

		-- The ModuleScript was renamed to become a Storybook. That's all that's
		-- needed to get picked up
		waitFor(function()
			storybookModules = store.getStorybookModules()
			expect(#storybookModules).toBe(1)
			expect(storybookModules).never.toBe(prevStorybookModules)
		end)
		prevStorybookModules = storybookModules

		moduleScript.Parent = nil

		waitFor(function()
			storybookModules = store.getStorybookModules()
			expect(#storybookModules).toBe(0)
			expect(storybookModules).never.toBe(prevStorybookModules)
		end)
	end)
end)

describe("modules added or removed while the store runs", function()
	local storybookSource = [[
		return {
			storyRoots = { script.Parent },
		}
	]]

	local function addStorybook(parent: Instance, name: string): ModuleScript
		local storybookModule = Instance.new("ModuleScript")
		storybookModule.Name = `{name}.storybook`
		storybookModule.Source = storybookSource
		storybookModule.Parent = parent
		return storybookModule
	end

	local function getLoadedSources(): { ModuleScript }
		local sources: { ModuleScript } = {}
		for _, storybook in store.getLoadedStorybooks() do
			table.insert(sources, storybook.source)
		end
		return sources
	end

	-- Discovery lists modules in DataModel order, so a module added to an
	-- earlier folder lands in the middle of the list rather than at its end.
	test("loads a Storybook added in the middle of the list", function()
		local root = new("Folder")
		local first = new("Folder", { Parent = root })
		local second = new("Folder", { Parent = root })
		addStorybook(first, "First")
		local lastStorybook = addStorybook(second, "Last")

		store = StorytellerStore.new({ root })
		store.start()

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toBe(2)
		end)

		local addedStorybook = addStorybook(first, "Added")

		waitFor(function()
			local sources = getLoadedSources()
			expect(#sources).toBe(3)
			expect(table.find(sources, addedStorybook)).toBeDefined()
			expect(table.find(sources, lastStorybook)).toBeDefined()
		end)
	end)

	-- The middle of three modules is never at either end of the list, so
	-- this holds whichever order discovery lists them in.
	test("unloads the Storybook that was removed and keeps the rest", function()
		local root = new("Folder")
		local firstStorybook = addStorybook(new("Folder", { Parent = root }), "First")
		local middleStorybook = addStorybook(new("Folder", { Parent = root }), "Middle")
		local lastStorybook = addStorybook(new("Folder", { Parent = root }), "Last")

		store = StorytellerStore.new({ root })
		store.start()

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toBe(3)
		end)

		middleStorybook.Parent = nil

		waitFor(function()
			local sources = getLoadedSources()
			expect(#sources).toBe(2)
			expect(table.find(sources, firstStorybook)).toBeDefined()
			expect(table.find(sources, lastStorybook)).toBeDefined()
		end)
	end)
end)

describe("user journeys", function()
	-- This captures a common user journey where a blank ModuleScript is
	-- inserted by the user, renamed to "Foo.storybook," and then filled out
	-- the contents so it becomes a valid storybook
	test("creating a new Storybook in Studio", function()
		local root = new("Folder")

		store = StorytellerStore.new({ root })
		store.start()

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toEqual(0)
			expect(#store.getUnavailableStorybooks()).toEqual(0)
		end)

		local storybookModule = Instance.new("ModuleScript")

		storybookModule.Parent = root

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toEqual(0)
			expect(#store.getUnavailableStorybooks()).toEqual(0)
		end)

		storybookModule.Name = "Foo.storybook"

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toEqual(0)
			expect(#store.getUnavailableStorybooks()).toEqual(1)
		end)

		storybookModule.Source = [[
			return {
				storyRoots = {
					script.Parent
				}
			}
		]]

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toEqual(1)
			expect(#store.getUnavailableStorybooks()).toEqual(0)
		end)

		storybookModule.Parent = nil

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toEqual(0)
			expect(#store.getUnavailableStorybooks()).toEqual(0)
		end)
	end)
end)

describe("orphaned stories", function()
	test("finds all Story modules that aren't managed by a Storybook", function()
		local storyB = new("ModuleScript")

		local root = new("Folder", nil, {
			FolderA = new("Folder", nil, {
				["A.story"] = new("ModuleScript"),
			}),
			FolderB = new("Folder", nil, {
				["B.story"] = storyB,
			}),
			["Foo.storybook"] = new("ModuleScript", {
				Source = [[
					return {
						storyRoots = {
							script.Parent.FolderA
						}
					}
				]],
			}),
		})

		store = StorytellerStore.new({ root })
		store.start()

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toBe(1)
			expect(store.getOrphanedStoryModules()).toEqual({ storyB })
		end)
	end)

	test("returns empty list when all Story modules are managed by Storybooks", function()
		local root = new("Folder", nil, {
			FolderA = new("Folder", nil, {
				["A.story"] = new("ModuleScript"),
			}),
			FolderB = new("Folder", nil, {
				["B.story"] = new("ModuleScript"),
			}),
			["A.storybook"] = new("ModuleScript", {
				Source = [[
					return {
						storyRoots = {
							script.Parent.FolderA
						}
					}
				]],
			}),
			["B.storybook"] = new("ModuleScript", {
				Source = [[
					return {
						storyRoots = {
							script.Parent.FolderB
						}
					}
				]],
			}),
		})

		store = StorytellerStore.new({ root })
		store.start()

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toBe(2)
			expect(store.getOrphanedStoryModules()).toEqual({})
		end)
	end)

	test("returns all story modules when no storybooks are present", function()
		local root = new("Folder")

		for _ = 1, 5 do
			local storyModule = Instance.new("ModuleScript")
			storyModule.Name = "Story.story"
			storyModule.Parent = root
		end

		store = StorytellerStore.new({ root })
		store.start()

		waitFor(function()
			expect(#store.getOrphanedStoryModules()).toBe(5)
		end)
	end)

	test("keeps going after hitting a story along the way", function()
		local root = new("Folder")

		local storybookModule = Instance.new("ModuleScript")
		storybookModule.Name = "StoryA.story"
		storybookModule.Parent = root

		-- Add Folders above the root to build out a nested hierarchy
		for _ = 1, 5 do
			local folder = Instance.new("Folder")
			root.Parent = folder
			root = folder
		end

		-- Place a story in the middle to make sure StoryB will still get picked up
		local storyModuleB = Instance.new("ModuleScript")
		storyModuleB.Name = "StoryB.story"
		storyModuleB.Parent = root

		for _ = 1, 5 do
			local folder = Instance.new("Folder")
			root.Parent = folder
			root = folder
		end

		store = StorytellerStore.new({ root })
		store.start()

		waitFor(function()
			expect(store.getOrphanedStoryModules()).toEqual({ storybookModule, storyModuleB })
		end)
	end)

	test("updates when a story moves around the DataModel", function()
		local storyA = new("ModuleScript")
		local storyB = new("ModuleScript")

		local root = new("Folder", nil, {
			Folder = new("Folder", nil, {
				["A.story"] = storyA,
				["B.story"] = storyB,
			}),
			["Foo.storybook"] = new("ModuleScript", {
				Source = [[
					return {
						storyRoots = {
							script.Parent.Folder
						}
					}
				]],
			}),
		})

		store = StorytellerStore.new({ root })
		store.start()

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toBe(1)
			expect(store.getOrphanedStoryModules()).toEqual({})
		end)

		storyA.Parent = root

		waitFor(function()
			expect(store.getOrphanedStoryModules()).toEqual({ storyA })
		end)
	end)

	test("updates when a storybook is removed", function()
		local storyA = new("ModuleScript")
		local storyB = new("ModuleScript")

		local storybookModule = new("ModuleScript", {
			Source = [[
				return {
					storyRoots = {
						script.Parent
					}
				}
			]],
		})

		local root = new("Folder", nil, {
			["A.story"] = storyA,
			["B.story"] = storyB,
			["Foo.storybook"] = storybookModule,
		})

		store = StorytellerStore.new({ root })
		store.start()

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toBe(1)
			expect(store.getOrphanedStoryModules()).toEqual({})
		end)

		storybookModule.Parent = nil

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toBe(0)
			expect(store.getOrphanedStoryModules()).toEqual({ storyA, storyB })
		end)
	end)
end)

describe("requesting story modules", function()
	-- Request lifecycle behavior (sharing, priority, invalidation, cleanup)
	-- is covered by StoryModuleRecordStore.spec. These tests pin the
	-- composition between the store and the record store it delegates to.
	local function createRequest(name: string): StoryRequest
		local storyModule = Instance.new("ModuleScript")
		storyModule.Name = `{name}.story`
		storyModule.Source = `return \{ name = "{name}", story = function() end \}`

		return {
			storyModule = storyModule,
			storybook = {
				name = "Storybook",
				source = Instance.new("ModuleScript"),
				storyRoots = {},
			},
		}
	end

	test("serves requests through the record store", function()
		store = StorytellerStore.new({ new("Folder") })
		local request = createRequest("Delegated")

		store.requestStoryModule(RequestPriority.Background, request)

		waitFor(function()
			local record = store.getStoryModuleRecord(request)
			assert(record and record.status == "Loaded", "expected a loaded record for the requested story module")
			expect(record.stories[1].name).toBe("Delegated")
		end)
	end)

	test("clears records when the store is destroyed", function()
		store = StorytellerStore.new({ new("Folder") })
		local request = createRequest("Ephemeral")

		store.requestStoryModule(RequestPriority.Background, request)

		waitFor(function()
			expect(store.getStoryModuleRecord(request)).toBeDefined()
		end)

		store.destroy()

		expect(store.getStoryModuleRecord(request)).toBeUndefined()
	end)
end)

describe("frozen Charm state (Studio behavior)", function()
	local prevFrozen: boolean = Charm.flags.frozen

	beforeEach(function()
		-- Charm only freezes state below optimization level 2, so tests run
		-- with freezing off. Force it on to reproduce what Studio does.
		prevFrozen = Charm.flags.frozen
		Charm.flags.frozen = true
	end)

	afterEach(function()
		Charm.flags.frozen = prevFrozen
	end)

	test("loading storybooks does not freeze their package module exports", function()
		local storybookModule = new("ModuleScript", {
			Source = [[
				return {
					storyRoots = {},
					packages = {
						FakeUILibrary = {
							internalState = {},
						},
					},
				}
			]],
		})

		local root = new("Folder", nil, {
			["A.storybook"] = storybookModule,
		})

		store = StorytellerStore.new({ root })
		store.start()

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toBe(1)
		end)

		-- UI libraries mutate their module-level state while rendering (React
		-- reassigns ReactCurrentDispatcher.current on every render), so the
		-- exports a storybook hands us must never be frozen by the store
		local packages = store.getLoadedStorybooks()[1].packages
		assert(packages, "loaded storybook has no packages")
		expect(table.isfrozen(packages.FakeUILibrary)).toBe(false)
		expect(table.isfrozen(packages.FakeUILibrary.internalState)).toBe(false)
	end)
end)

describe("multiple roots", function()
	test("discovers storybooks and orphaned stories across multiple roots and updates live on setRoots", function()
		local rootA = new("Folder")
		local rootB = new("Folder")
		local excludedRoot = new("Folder")

		local loadCountA = Instance.new("IntValue")
		loadCountA.Name = "LoadCount"
		loadCountA.Parent = rootA

		local storybookA = new("ModuleScript", {
			Name = "A.storybook",
			Source = [[
				script.Parent.LoadCount.Value += 1
				return {
					name = "Storybook A",
					storyRoots = {},
				}
			]],
			Parent = rootA,
		})
		local orphanA = new("ModuleScript", { Name = "OrphanA.story", Parent = rootA })
		local storybookB = new("ModuleScript", {
			Name = "B.storybook",
			Source = [[
				return {
					name = "Storybook B",
					storyRoots = {},
				}
			]],
			Parent = rootB,
		})
		local orphanB = new("ModuleScript", { Name = "OrphanB.story", Parent = rootB })
		local excludedStorybook = new("ModuleScript", {
			Name = "Excluded.storybook",
			Source = [[
				return {
					name = "Excluded",
					storyRoots = {},
				}
			]],
			Parent = excludedRoot,
		}) :: ModuleScript

		store = StorytellerStore.new({ rootA })
		store.start()

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toBe(1)
		end)
		expect(store.getLoadedStorybooks()[1].source).toBe(storybookA)
		expect(store.getOrphanedStoryModules()).toEqual({ orphanA })
		expect(store.getRoots()).toEqual({ rootA })

		-- Adding a second root discovers it without re-evaluating Storybook A.
		store.setRoots({ rootA, rootB })

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toBe(2)
		end)
		expect(loadCountA.Value).toBe(1)
		expect(store.getOrphanedStoryModules()).toEqual({ orphanA, orphanB })
		expect(table.find(store.getStorybookModules(), excludedStorybook)).toBeNil()

		-- Removing rootA unloads its storybook and orphans while keeping rootB.
		store.setRoots({ rootB })

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toBe(1)
		end)
		expect(store.getLoadedStorybooks()[1].source).toBe(storybookB)
		expect(store.getOrphanedStoryModules()).toEqual({ orphanB })
		expect(store.getRoots()).toEqual({ rootB })

		rootA:Destroy()
		rootB:Destroy()
		excludedRoot:Destroy()
	end)

	test("destroying one root drops its discoveries without stopping discovery on remaining roots", function()
		local rootA = new("Folder")
		local rootB = new("Folder")

		new("ModuleScript", {
			Name = "A.storybook",
			Source = "return { storyRoots = {} }",
			Parent = rootA,
		})
		local storybookB = new("ModuleScript", {
			Name = "B.storybook",
			Source = "return { storyRoots = {} }",
			Parent = rootB,
		})

		store = StorytellerStore.new({ rootA, rootB })
		store.start()

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toBe(2)
		end)

		rootA:Destroy()

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toBe(1)
		end)
		expect(store.getLoadedStorybooks()[1].source).toBe(storybookB)
		expect(store.getRoots()).toEqual({ rootB })

		local addedInB = new("ModuleScript", {
			Name = "Added.storybook",
			Source = "return { storyRoots = {} }",
			Parent = rootB,
		}) :: ModuleScript

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toBe(2)
		end)
		expect(table.find(store.getStorybookModules(), addedInB)).toBeDefined()

		rootB:Destroy()
	end)

	test("does not reload an excluded Storybook when a debounced edit finishes after setRoots", function()
		local rootA = new("Folder")
		local rootB = new("Folder")

		local storybookA = new("ModuleScript", {
			Name = "A.storybook",
			Source = 'return { name = "A1", storyRoots = {} }',
			Parent = rootA,
		}) :: ModuleScript
		local storybookB = new("ModuleScript", {
			Name = "B.storybook",
			Source = 'return { name = "B", storyRoots = {} }',
			Parent = rootB,
		}) :: ModuleScript

		store = StorytellerStore.new({ rootA, rootB })
		store.start()

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toBe(2)
		end)

		-- Two edits within the 500 ms debounce window schedule a trailing reload.
		storybookA.Source = 'return { name = "A2", storyRoots = {} }'
		storybookA.Source = 'return { name = "A3", storyRoots = {} }'

		store.setRoots({ rootB })

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toBe(1)
		end)

		task.wait(0.65)

		expect(#store.getLoadedStorybooks()).toBe(1)
		expect(store.getLoadedStorybooks()[1].source).toBe(storybookB)
		expect(store.getUnavailableStorybooks()).toEqual({})

		rootA:Destroy()
		rootB:Destroy()
	end)
end)

describe("reloading Storybooks", function()
	test("keeps the previous Storybook loaded while an edit reloads", function()
		local root = new("Folder")
		local storybookModule = new("ModuleScript", {
			Name = "Example.storybook",
			Source = [[
				return {
					name = "Before",
					storyRoots = { script.Parent },
				}
			]],
			Parent = root,
		}) :: ModuleScript
		new("ModuleScript", {
			Name = "Example.story",
			Source = "return { story = function() end }",
			Parent = root,
		})

		store = StorytellerStore.new({ root })
		store.start()

		waitFor(function()
			local loaded = store.getLoadedStorybooks()
			expect(#loaded).toBe(1)
			expect(loaded[1].name).toBe("Before")
			expect(store.getOrphanedStoryModules()).toEqual({})
		end)

		local observedLoadedCounts: { number } = {}
		local observedOrphanCounts: { number } = {}
		local sawUpdated = false
		local disposeEffect = Charm.effect(function()
			local loaded = store.getLoadedStorybooks()
			local orphans = store.getOrphanedStoryModules()
			table.insert(observedLoadedCounts, #loaded)
			table.insert(observedOrphanCounts, #orphans)
			if #loaded == 1 and loaded[1].name == "After" then
				sawUpdated = true
			end
		end)

		local unavailableNotifications = 0
		local isListeningUnavailable = false
		local disposeUnavailableListener = Charm.listen(store.getUnavailableStorybooks, function()
			if isListeningUnavailable then
				unavailableNotifications += 1
			end
		end)
		isListeningUnavailable = true

		storybookModule.Source = [[
			return {
				name = "After",
				storyRoots = { script.Parent },
			}
		]]

		waitFor(function()
			local loaded = store.getLoadedStorybooks()
			expect(#loaded).toBe(1)
			expect(loaded[1].name).toBe("After")
		end, { timeout = 3 })

		disposeEffect()
		disposeUnavailableListener()

		expect(sawUpdated).toBe(true)
		for _, count in observedLoadedCounts do
			expect(count).toBe(1)
		end
		for _, count in observedOrphanCounts do
			expect(count).toBe(0)
		end
		expect(unavailableNotifications).toBe(0)

		root:Destroy()
	end)

	test("moves a Storybook atomically between loaded and unavailable when a reload fails and recovers", function()
		local root = new("Folder")
		local storybookModule = new("ModuleScript", {
			Name = "Flaky.storybook",
			Source = [[
				return {
					name = "Working",
					storyRoots = {},
				}
			]],
			Parent = root,
		}) :: ModuleScript

		store = StorytellerStore.new({ root })
		store.start()

		waitFor(function()
			local loaded = store.getLoadedStorybooks()
			expect(#loaded).toBe(1)
			expect(loaded[1].name).toBe("Working")
			expect(#store.getUnavailableStorybooks()).toBe(0)
		end)

		local observedStates: { string } = {}
		local disposeEffect = Charm.effect(function()
			local isLoaded = false
			for _, storybook in store.getLoadedStorybooks() do
				if storybook.source == storybookModule then
					isLoaded = true
					break
				end
			end

			local isUnavailable = false
			for _, unavailable in store.getUnavailableStorybooks() do
				if unavailable.storybook.source == storybookModule then
					isUnavailable = true
					break
				end
			end

			if isLoaded and isUnavailable then
				table.insert(observedStates, "both")
			elseif isLoaded then
				table.insert(observedStates, "loaded")
			elseif isUnavailable then
				table.insert(observedStates, "unavailable")
			else
				table.insert(observedStates, "neither")
			end
		end)

		local loadedNotifications = 0
		local isCountingLoaded = false
		local disposeLoadedListener = Charm.listen(store.getLoadedStorybooks, function()
			if isCountingLoaded then
				loadedNotifications += 1
			end
		end)

		storybookModule.Source = 'error("broken")'

		waitFor(function()
			expect(#store.getLoadedStorybooks()).toBe(0)
			local unavailable = store.getUnavailableStorybooks()
			expect(#unavailable).toBe(1)
			expect(unavailable[1].storybook.source).toBe(storybookModule)
			expect(unavailable[1].problem).toMatch("broken")
		end, { timeout = 3 })

		isCountingLoaded = true
		storybookModule.Source = 'error("still broken")'

		waitFor(function()
			local unavailable = store.getUnavailableStorybooks()
			expect(#unavailable).toBe(1)
			expect(unavailable[1].problem).toMatch("still broken")
		end, { timeout = 3 })
		expect(loadedNotifications).toBe(0)
		isCountingLoaded = false

		storybookModule.Source = [[
			return {
				name = "Recovered",
				storyRoots = {},
			}
		]]

		waitFor(function()
			local loaded = store.getLoadedStorybooks()
			expect(#loaded).toBe(1)
			expect(loaded[1].name).toBe("Recovered")
			expect(#store.getUnavailableStorybooks()).toBe(0)
		end, { timeout = 3 })

		disposeEffect()
		disposeLoadedListener()

		expect(observedStates).toEqual({
			"loaded",
			"unavailable",
			"unavailable",
			"loaded",
		})

		root:Destroy()
	end)

	test("evaluates a requested Story once when its Storybook is edited", function()
		local root = new("Folder")
		local loadCount = Instance.new("IntValue")
		loadCount.Name = "LoadCount"
		loadCount.Parent = root

		local storybookModule = new("ModuleScript", {
			Name = "Example.storybook",
			Source = [[
				return {
					name = "Before",
					storyRoots = { script.Parent },
				}
			]],
			Parent = root,
		}) :: ModuleScript

		local storyModule = new("ModuleScript", {
			Name = "Example.story",
			Source = [[
				script.Parent.LoadCount.Value += 1
				return {
					name = "Example",
					story = function() end,
				}
			]],
			Parent = root,
		}) :: ModuleScript

		store = StorytellerStore.new({ root })
		store.start()

		local initialStorybook: types.LoadedStorybook
		waitFor(function()
			local loaded = store.getLoadedStorybooks()
			expect(#loaded).toBe(1)
			expect(loaded[1].name).toBe("Before")
			initialStorybook = loaded[1]
		end)

		local initialRequest: StoryRequest = {
			storyModule = storyModule,
			storybook = initialStorybook,
		}
		local releaseInitial = store.requestStoryModule(RequestPriority.Interactive, initialRequest)

		waitFor(function()
			local record = store.getStoryModuleRecord(initialRequest)
			assert(record and record.status == "Loaded", "expected the requested Story to load")
			expect(record.stories[1].storybook.name).toBe("Before")
			expect(loadCount.Value).toBe(1)
		end)

		storybookModule.Source = [[
			return {
				name = "After",
				storyRoots = { script.Parent },
			}
		]]

		local reloadedStorybook: types.LoadedStorybook
		waitFor(function()
			local loaded = store.getLoadedStorybooks()
			expect(#loaded).toBe(1)
			expect(loaded[1].name).toBe("After")
			reloadedStorybook = loaded[1]
		end, { timeout = 3 })

		local reloadedRequest: StoryRequest = {
			storyModule = storyModule,
			storybook = reloadedStorybook,
		}
		local releaseReloaded = store.requestStoryModule(RequestPriority.Interactive, reloadedRequest)

		waitFor(function()
			local record = store.getStoryModuleRecord(reloadedRequest)
			assert(record and record.status == "Loaded", "expected the Story to reload with the edited Storybook")
			expect(record.stories[1].storybook.name).toBe("After")
		end, { timeout = 3 })

		-- Give any duplicate reload triggered by the second request time to run.
		task.wait(0.2)
		expect(loadCount.Value).toBe(2)

		releaseReloaded()
		releaseInitial()
		root:Destroy()
	end)

	test("reloads with the latest edit when a Storybook changes while a load is in flight", function()
		local root = new("Folder")
		local storybookModule = new("ModuleScript", {
			Name = "Slow.storybook",
			Source = [[
				return {
					name = "Initial",
					storyRoots = {},
				}
			]],
			Parent = root,
		}) :: ModuleScript

		store = StorytellerStore.new({ root })
		store.start()

		waitFor(function()
			local loaded = store.getLoadedStorybooks()
			expect(#loaded).toBe(1)
			expect(loaded[1].name).toBe("Initial")
		end)

		local observedNames: { string } = {}
		local disposeListener = Charm.listen(store.getLoadedStorybooks, function(loaded)
			if #loaded == 1 then
				table.insert(observedNames, loaded[1].name)
			else
				table.insert(observedNames, "")
			end
		end)

		-- The first edit starts immediately and yields longer than the 500 ms
		-- debounce window so the second edit's trailing reload fires mid-load.
		storybookModule.Source = [[
			task.wait(0.65)
			return {
				name = "Stale",
				storyRoots = {},
			}
		]]
		task.wait(0.05)
		storybookModule.Source = [[
			return {
				name = "Final",
				storyRoots = {},
			}
		]]

		waitFor(function()
			local loaded = store.getLoadedStorybooks()
			expect(#loaded).toBe(1)
			expect(loaded[1].name).toBe("Final")
		end, { timeout = 3 })

		disposeListener()

		expect(table.find(observedNames, "Final")).toBeDefined()
		expect(table.find(observedNames, "Stale")).toBeNil()
		expect(table.find(observedNames, "")).toBeNil()

		root:Destroy()
	end)
end)
