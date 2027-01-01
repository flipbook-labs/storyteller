local Charm = require("@pkg/Charm")
local JestGlobals = require("@pkg/JestGlobals")

local RequestPriority = require("@root/stores/enums/RequestPriority")
local StoryModuleRecordStore = require("./StoryModuleRecordStore")
local createPlaytestModuleScript = require("@root/test-utils/createPlaytestModuleScript")
local types = require("@root/types")
local waitFor = require("@root/test-utils/waitFor")

local expect = JestGlobals.expect
local test = JestGlobals.test
local describe = JestGlobals.describe
local afterEach = JestGlobals.afterEach

type StoryRequest = StoryModuleRecordStore.StoryRequest

local recordStore: StoryModuleRecordStore.StoryModuleRecordStore
local wasCharmFrozen = Charm.flags.frozen

--[[
	Story modules in these specs find their siblings through `script.Parent`.
	Their root folders aren't in the DataModel, so once nothing references a
	root, it can be collected, and its children's Parent becomes nil. A reload
	after that fails to find the siblings. Roots made by `createRoot` stay
	referenced until the test ends.
]]
local roots: { Instance } = {}

local function createRoot(): Folder
	local root = Instance.new("Folder")
	table.insert(roots, root)
	return root
end

afterEach(function()
	recordStore.destroy()
	Charm.flags.frozen = wasCharmFrozen
	for _, root in roots do
		root:Destroy()
	end
	table.clear(roots)
end)

local function createRequest(name: string): StoryRequest
	local storyModule = Instance.new("ModuleScript")
	storyModule.Name = `{name}.story`
	storyModule.Source = `return \{ name = "{name}", summary = "{name} summary", story = function() end \}`

	return {
		storyModule = storyModule,
		storybook = {
			name = "Storybook",
			source = Instance.new("ModuleScript"),
			storyRoots = {},
		},
	}
end

local function getRecord(request: StoryRequest)
	return recordStore.getRecord(request)
end

-- Builds a batch of story modules that stamp the order they were evaluated in,
-- so queue-ordering behavior is observable without timing assumptions.
local function createOrderedRequests(count: number, storybook: types.LoadedStorybook): { StoryRequest }
	local root = createRoot()
	local counter = Instance.new("IntValue")
	counter.Name = "Counter"
	counter.Parent = root

	local requests = {}
	for index = 1, count do
		local storyModule = Instance.new("ModuleScript")
		storyModule.Name = `Ordered{index}.story`
		storyModule.Source = [[
			local counter = script.Parent.Counter
			counter.Value += 1
			script:SetAttribute("Order", counter.Value)
			script:SetAttribute("LoadCount", (script:GetAttribute("LoadCount") or 0) + 1)
			return { story = function() end }
		]]
		storyModule.Parent = root
		table.insert(requests, {
			storyModule = storyModule,
			storybook = storybook,
		})
	end
	return requests
end

test("loads a requested story module", function()
	recordStore = StoryModuleRecordStore.new()
	local request = createRequest("Button")

	recordStore.request(RequestPriority.Background, request)

	waitFor(function()
		local record = getRecord(request)
		assert(record and record.status == "Loaded", "expected a loaded record for the requested story module")
		expect(record.stories[1]).toMatchObject({
			id = "Button",
			name = "Button",
			summary = "Button summary",
			source = request.storyModule,
			storybook = request.storybook,
		})
	end)
end)

test("processes requests made while publishing records", function()
	recordStore = StoryModuleRecordStore.new()
	local first = createRequest("First")
	local second = createRequest("Second")
	local requestedSecond = false

	local dispose = Charm.listen(recordStore.getRecords, function()
		if not requestedSecond and getRecord(first) then
			requestedSecond = true
			recordStore.request(RequestPriority.Background, second)
		end
	end)

	recordStore.request(RequestPriority.Background, first)

	waitFor(function()
		local record = getRecord(second)
		assert(record and record.status == "Loaded", "expected the reentrant request to load")
		expect(record.stories[1].id).toBe("Second")
	end)
	dispose()
end)

test("loads every story from a requested module", function()
	recordStore = StoryModuleRecordStore.new()
	local request = createRequest("Buttons")
	request.storyModule.Source = [[
		return {
			name = "Buttons",
			stories = {
				Primary = function() end,
				Secondary = function() end,
			},
		}
	]]

	recordStore.request(RequestPriority.Background, request)

	waitFor(function()
		local record = getRecord(request)
		assert(record and record.status == "Loaded", "expected every story in the requested module")
		expect(record.stories).toEqual({
			expect.objectContaining({ id = "Primary", name = "Primary" }),
			expect.objectContaining({ id = "Secondary", name = "Secondary" }),
		})
	end)
end)

test("publishes the module's group name", function()
	recordStore = StoryModuleRecordStore.new()
	local request = createRequest("Widgets")
	request.storyModule.Source = [[
		return {
			name = "Widget Gallery",
			stories = {
				Primary = function() end,
				Secondary = function() end,
			},
		}
	]]

	recordStore.request(RequestPriority.Background, request)

	waitFor(function()
		local record = getRecord(request)
		assert(record and record.status == "Loaded", "expected a record for the requested story module")
		expect(record.name).toBe("Widget Gallery")
	end)
end)

test("accepts a request in a playtest, where a story module's Source is off limits", function()
	recordStore = StoryModuleRecordStore.new()
	local request = createRequest("Playtest")
	request.storyModule = createPlaytestModuleScript(request.storyModule)

	expect(function()
		recordStore.request(RequestPriority.Interactive, request)
	end).never.toThrow()
end)

test("keeps loaded story packages mutable under Charm's Studio freeze", function()
	Charm.flags.frozen = true
	recordStore = StoryModuleRecordStore.new()
	local request = createRequest("Mutable")
	local packageState = {}
	request.storybook.packages = {
		Package = {
			state = packageState,
		},
	} :: types.StoryPackages

	recordStore.request(RequestPriority.Background, request)

	waitFor(function()
		local record = getRecord(request)
		assert(record and record.status == "Loaded", "expected a loaded record for the requested story module")
		-- Records enter Charm state, which deep-freezes in Studio. Package
		-- modules like React mutate internal state while rendering, so the
		-- loaded story's object graph must stay outside that freeze.
		expect(table.isfrozen(packageState)).toBe(false)
	end)
end)

test("keeps a story's own packages and props mutable when a consumer stores it in Charm state", function()
	Charm.flags.frozen = true
	recordStore = StoryModuleRecordStore.new()
	local request = createRequest("Stored")
	request.storyModule.Source = [[
		return {
			packages = {
				Shared = { state = {} },
			},
			stories = {
				Inherited = function() end,
				Overridden = {
					story = function() end,
					packages = {
						Own = { state = {} },
					},
					props = {
						state = {},
					},
				},
			},
		}
	]]

	recordStore.request(RequestPriority.Background, request)

	waitFor(function()
		local record = getRecord(request)
		assert(record and record.status == "Loaded", "expected a loaded record for the requested story module")

		for _, story in record.stories do
			local getStory, setStory = Charm.signal<<types.LoadedStory<unknown>?>>(nil)
			setStory(story)

			local stored = getStory()
			assert(stored, "story was not stored in Charm state")
			assert(stored.packages, "loaded story has no packages")
			for _, package in stored.packages do
				expect(table.isfrozen((package :: { state: {} }).state)).toBe(false)
			end
			if stored.props then
				expect(table.isfrozen(stored.props.state)).toBe(false)
			end
		end

		local overridden = record.stories[2]
		assert(overridden.packages, "loaded story has no packages")
		expect(overridden.packages.Shared).toBeDefined()
		expect(overridden.packages.Own).toBeDefined()
		expect(overridden.props).toBeDefined()
	end)
end)

test("evaluates the storybook and story through the same loader", function()
	recordStore = StoryModuleRecordStore.new()

	local root = createRoot()
	local marker = Instance.new("ModuleScript")
	marker.Name = "Marker"
	marker.Source = "return {}"
	marker.Parent = root

	local storybookModule = Instance.new("ModuleScript")
	storybookModule.Name = "Identity.storybook"
	storybookModule.Source = [[
		return {
			storyRoots = {},
			packages = {
				Marker = require(script.Parent.Marker),
			},
		}
	]]
	storybookModule.Parent = root

	local storyModule = Instance.new("ModuleScript")
	storyModule.Name = "Identity.story"
	storyModule.Source = [[
		local marker = require(script.Parent.Marker)
		return { story = function() return marker end }
	]]
	storyModule.Parent = root

	-- The caller supplies a storybook whose packages were evaluated by some
	-- other loader, the way discovery-side loading does.
	local request: StoryRequest = {
		storyModule = storyModule,
		storybook = {
			name = "Stale",
			source = storybookModule,
			storyRoots = {},
			packages = {
				Marker = {},
			} :: types.StoryPackages,
		},
	}

	recordStore.request(RequestPriority.Background, request)

	waitFor(function()
		local record = getRecord(request)
		assert(record and record.status == "Loaded", "expected a loaded record for the requested story module")
		-- A package instance the story requires must be identity-equal to the
		-- one in its storybook's packages: libraries like React break when a
		-- story renders against a different instance than it required.
		local storyMarker = (record.stories[1].story :: () -> unknown)()
		local packages = record.stories[1].packages
		assert(packages, "expected the loaded story to carry its storybook's packages")
		expect(packages.Marker).toBe(storyMarker)
	end)
end)

test("reports a story module load problem", function()
	recordStore = StoryModuleRecordStore.new()
	local request = createRequest("Broken")
	request.storyModule.Source = "syntax error"

	recordStore.request(RequestPriority.Background, request)

	waitFor(function()
		local record = getRecord(request)
		assert(record and record.status == "Unavailable", "expected the story module to fail to load")
		expect(record.problem).toBeDefined()
	end)
end)

test("runs the Storybook module before the story module", function()
	recordStore = StoryModuleRecordStore.new()
	local request = createRequest("NeedsSetup")
	-- Modules loaded through one loader share its `_G`, so the story sees
	-- this value only if the Storybook module ran first.
	request.storybook.source.Source = '_G.storybookSetUp = "ready"\nreturn { storyRoots = {} }'
	request.storyModule.Source = "return { name = tostring(_G.storybookSetUp), story = function() end }"

	recordStore.request(RequestPriority.Background, request)

	waitFor(function()
		local record = getRecord(request)
		assert(record and record.status == "Loaded", "expected the story module to load")
		expect(record.stories[1].name).toBe("ready")
	end)
end)

test("runs a Storybook module that throws only once per load", function()
	recordStore = StoryModuleRecordStore.new()
	local request = createRequest("AfterBrokenSetup")
	-- ModuleLoader doesn't cache a module that throws, so each require of
	-- this Storybook runs it again and adds to the count.
	local storybookModule = request.storybook.source
	storybookModule.Source =
		'script:SetAttribute("runs", (script:GetAttribute("runs") or 0) + 1)\nerror("setup failed")'

	recordStore.request(RequestPriority.Background, request)

	waitFor(function()
		local record = getRecord(request)
		assert(record and record.status == "Loaded", "expected the story module to load")
	end)
	expect(storybookModule:GetAttribute("runs")).toBe(1)
end)

test("reuses the cached record across overlapping requests", function()
	recordStore = StoryModuleRecordStore.new()
	local request = createRequest("Shared")

	recordStore.request(RequestPriority.Background, request)

	local cachedRecord: typeof(getRecord(request))
	waitFor(function()
		cachedRecord = getRecord(request)
		expect(cachedRecord).toBeDefined()
	end)

	recordStore.request(RequestPriority.Interactive, request)

	-- Give a queued reload the chance to (incorrectly) publish before
	-- asserting the record identity survived the overlapping request.
	task.wait(0.1)
	expect(getRecord(request)).toBe(cachedRecord)
end)

test("does not reload sibling stories when one story source changes", function()
	local root = createRoot()
	local firstLoadCount = Instance.new("IntValue")
	firstLoadCount.Name = "FirstLoadCount"
	firstLoadCount.Parent = root
	local secondLoadCount = Instance.new("IntValue")
	secondLoadCount.Name = "SecondLoadCount"
	secondLoadCount.Parent = root

	local first = createRequest("First")
	first.storyModule.Source = [[
		script.Parent.FirstLoadCount.Value += 1
		return { name = "First", story = function() end }
	]]
	first.storyModule.Parent = root

	local second = createRequest("Second")
	second.storyModule.Source = [[
		script.Parent.SecondLoadCount.Value += 1
		return { name = "Second", story = function() end }
	]]
	second.storyModule.Parent = root
	second.storybook = first.storybook

	recordStore = StoryModuleRecordStore.new()
	recordStore.request(RequestPriority.Background, first)
	recordStore.request(RequestPriority.Background, second)

	waitFor(function()
		expect(firstLoadCount.Value).toBe(1)
		expect(secondLoadCount.Value).toBe(1)
	end)

	first.storyModule.Source = [[
		script.Parent.FirstLoadCount.Value += 1
		return { name = "First updated", story = function() end }
	]]

	waitFor(function()
		local record = getRecord(first)
		assert(record and record.status == "Loaded", "expected the changed story to reload")
		expect(record.stories[1].name).toBe("First updated")
	end)
	-- ModuleLoader reports source changes asynchronously after the store's
	-- direct Source connection has already published the replacement.
	task.wait(0.2)
	expect(firstLoadCount.Value).toBe(2)
	expect(secondLoadCount.Value).toBe(1)
end)

test("loads current source and does not reload sibling stories when a released story is edited", function()
	local root = createRoot()
	local firstLoadCount = Instance.new("IntValue")
	firstLoadCount.Name = "FirstLoadCount"
	firstLoadCount.Parent = root
	local secondLoadCount = Instance.new("IntValue")
	secondLoadCount.Name = "SecondLoadCount"
	secondLoadCount.Parent = root

	local first = createRequest("First")
	first.storyModule.Source = [[
		script.Parent.FirstLoadCount.Value += 1
		return { name = "First", story = function() end }
	]]
	first.storyModule.Parent = root

	local second = createRequest("Second")
	second.storyModule.Source = [[
		script.Parent.SecondLoadCount.Value += 1
		return { name = "Second v1", story = function() end }
	]]
	second.storyModule.Parent = root
	second.storybook = first.storybook

	recordStore = StoryModuleRecordStore.new()
	recordStore.request(RequestPriority.Background, first)
	local releaseSecond = recordStore.request(RequestPriority.Background, second)

	waitFor(function()
		local record = getRecord(second)
		assert(record and record.status == "Loaded", "expected the second story to load")
		expect(record.stories[1].name).toBe("Second v1")
		expect(firstLoadCount.Value).toBe(1)
		expect(secondLoadCount.Value).toBe(1)
	end)

	releaseSecond()
	expect(getRecord(second)).toBeUndefined()

	second.storyModule.Source = [[
		script.Parent.SecondLoadCount.Value += 1
		return { name = "Second v2", story = function() end }
	]]

	-- Give ModuleLoader's loadedModuleChanged signal time to settle so an
	-- accidental sibling reload would show up in the count.
	task.wait(0.2)
	expect(firstLoadCount.Value).toBe(1)
	expect(secondLoadCount.Value).toBe(1)

	recordStore.request(RequestPriority.Background, second)

	waitFor(function()
		local record = getRecord(second)
		assert(record and record.status == "Loaded", "expected the re-requested story to load its current source")
		expect(record.stories[1].name).toBe("Second v2")
		expect(secondLoadCount.Value).toBe(2)
	end)
	expect(firstLoadCount.Value).toBe(1)
end)

test("loads current source when a story is edited, released, and requested again", function()
	local root = createRoot()
	local firstLoadCount = Instance.new("IntValue")
	firstLoadCount.Name = "FirstLoadCount"
	firstLoadCount.Parent = root
	local secondLoadCount = Instance.new("IntValue")
	secondLoadCount.Name = "SecondLoadCount"
	secondLoadCount.Parent = root

	local first = createRequest("First")
	first.storyModule.Source = [[
		script.Parent.FirstLoadCount.Value += 1
		return { name = "First", story = function() end }
	]]
	first.storyModule.Parent = root

	local second = createRequest("Second")
	second.storyModule.Source = [[
		script.Parent.SecondLoadCount.Value += 1
		return { name = "Second v1", story = function() end }
	]]
	second.storyModule.Parent = root
	second.storybook = first.storybook

	recordStore = StoryModuleRecordStore.new()
	recordStore.request(RequestPriority.Background, first)
	local releaseSecond = recordStore.request(RequestPriority.Background, second)

	waitFor(function()
		local record = getRecord(second)
		assert(record and record.status == "Loaded", "expected the second story to load")
		expect(record.stories[1].name).toBe("Second v1")
		expect(firstLoadCount.Value).toBe(1)
		expect(secondLoadCount.Value).toBe(1)
	end)

	second.storyModule.Source = [[
		script.Parent.SecondLoadCount.Value += 1
		return { name = "Second v2", story = function() end }
	]]

	waitFor(function()
		local record = getRecord(second)
		assert(record and record.status == "Loaded", "expected the edited story to reload")
		expect(record.stories[1].name).toBe("Second v2")
		expect(secondLoadCount.Value).toBe(2)
	end)

	releaseSecond()
	expect(getRecord(second)).toBeUndefined()

	local releaseSecondAgain = recordStore.request(RequestPriority.Background, second)

	waitFor(function()
		local record = getRecord(second)
		assert(record and record.status == "Loaded", "expected the re-requested story to keep its updated source")
		expect(record.stories[1].name).toBe("Second v2")
		expect(secondLoadCount.Value).toBe(3)
	end)

	-- Release and request one more time without editing to confirm the shared
	-- loader's stale cache is not reused on a later request.
	releaseSecondAgain()
	recordStore.request(RequestPriority.Background, second)

	waitFor(function()
		local record = getRecord(second)
		assert(record and record.status == "Loaded", "expected the story to still load its updated source")
		expect(record.stories[1].name).toBe("Second v2")
		expect(secondLoadCount.Value).toBe(4)
	end)
	expect(firstLoadCount.Value).toBe(1)
end)

test("reloads sibling stories when a shared dependency changes", function()
	local root = createRoot()
	local dependency = Instance.new("ModuleScript")
	dependency.Name = "Dependency"
	dependency.Source = "return 1"
	dependency.Parent = root

	local first = createRequest("First")
	first.storyModule.Source = [[
		local version = require(script.Parent.Dependency)
		return { name = "First " .. version, story = function() end }
	]]
	first.storyModule.Parent = root

	local second = createRequest("Second")
	second.storyModule.Source = [[
		local version = require(script.Parent.Dependency)
		return { name = "Second " .. version, story = function() end }
	]]
	second.storyModule.Parent = root
	second.storybook = first.storybook

	recordStore = StoryModuleRecordStore.new()
	recordStore.request(RequestPriority.Background, first)
	recordStore.request(RequestPriority.Background, second)

	waitFor(function()
		local firstRecord = getRecord(first)
		local secondRecord = getRecord(second)
		assert(firstRecord and firstRecord.status == "Loaded", "expected the first story to load")
		assert(secondRecord and secondRecord.status == "Loaded", "expected the second story to load")
		expect(firstRecord.stories[1].name).toBe("First 1")
		expect(secondRecord.stories[1].name).toBe("Second 1")
	end)

	dependency.Source = "return 2"

	waitFor(function()
		local firstRecord = getRecord(first)
		local secondRecord = getRecord(second)
		assert(firstRecord and firstRecord.status == "Loaded", "expected the first story to reload")
		assert(secondRecord and secondRecord.status == "Loaded", "expected the second story to reload")
		expect(firstRecord.stories[1].name).toBe("First 2")
		expect(secondRecord.stories[1].name).toBe("Second 2")
	end)
end)

test("loads current shared dependency when a released story is requested again", function()
	local root = createRoot()
	local dependency = Instance.new("ModuleScript")
	dependency.Name = "Dependency"
	dependency.Source = "return 1"
	dependency.Parent = root

	local first = createRequest("First")
	first.storyModule.Source = [[
		local version = require(script.Parent.Dependency)
		return { name = "First " .. version, story = function() end }
	]]
	first.storyModule.Parent = root

	local second = createRequest("Second")
	second.storyModule.Source = [[
		local version = require(script.Parent.Dependency)
		return { name = "Second " .. version, story = function() end }
	]]
	second.storyModule.Parent = root
	second.storybook = first.storybook

	recordStore = StoryModuleRecordStore.new()
	recordStore.request(RequestPriority.Background, first)
	local releaseSecond = recordStore.request(RequestPriority.Background, second)

	waitFor(function()
		local firstRecord = getRecord(first)
		local secondRecord = getRecord(second)
		assert(firstRecord and firstRecord.status == "Loaded", "expected the first story to load")
		assert(secondRecord and secondRecord.status == "Loaded", "expected the second story to load")
		expect(firstRecord.stories[1].name).toBe("First 1")
		expect(secondRecord.stories[1].name).toBe("Second 1")
	end)

	releaseSecond()
	dependency.Source = "return 2"

	waitFor(function()
		local firstRecord = getRecord(first)
		assert(firstRecord and firstRecord.status == "Loaded", "expected the active sibling story to reload")
		expect(firstRecord.stories[1].name).toBe("First 2")
	end)

	recordStore.request(RequestPriority.Background, second)

	waitFor(function()
		local secondRecord = getRecord(second)
		assert(secondRecord and secondRecord.status == "Loaded", "expected the re-requested story to reload")
		expect(secondRecord.stories[1].name).toBe("Second 2")
	end)
end)

test("drops the record once every request is released", function()
	recordStore = StoryModuleRecordStore.new()
	local request = createRequest("Disposable")

	local releaseFirst = recordStore.request(RequestPriority.Background, request)
	local releaseSecond = recordStore.request(RequestPriority.Background, request)

	waitFor(function()
		expect(getRecord(request)).toBeDefined()
	end)

	releaseFirst()
	expect(getRecord(request)).toBeDefined()

	releaseSecond()
	expect(getRecord(request)).toBeUndefined()
end)

test("releasing the same request twice does not steal another consumer's hold", function()
	recordStore = StoryModuleRecordStore.new()
	local request = createRequest("HeldTwice")

	local releaseFirst = recordStore.request(RequestPriority.Background, request)
	recordStore.request(RequestPriority.Background, request)

	waitFor(function()
		expect(getRecord(request)).toBeDefined()
	end)

	releaseFirst()
	releaseFirst()

	expect(getRecord(request)).toBeDefined()
end)

test("groups records by Storybook when multiple Storybooks cover the same module", function()
	recordStore = StoryModuleRecordStore.new()
	local first = createRequest("Shared")
	local second: StoryRequest = {
		storyModule = first.storyModule,
		storybook = {
			name = "Second Storybook",
			source = Instance.new("ModuleScript"),
			storyRoots = {},
		},
	}

	recordStore.request(RequestPriority.Background, first)
	recordStore.request(RequestPriority.Background, second)

	waitFor(function()
		local records = recordStore.getRecords()
		expect(records[first.storybook.source][first.storyModule]).toBeDefined()
		expect(records[second.storybook.source][second.storyModule]).toBeDefined()
	end)
end)

test("releasing one Storybook's request keeps the other Storybook's record", function()
	recordStore = StoryModuleRecordStore.new()
	local first = createRequest("Shared")
	local second: StoryRequest = {
		storyModule = first.storyModule,
		storybook = {
			name = "Second Storybook",
			source = Instance.new("ModuleScript"),
			storyRoots = {},
		},
	}

	local releaseFirst = recordStore.request(RequestPriority.Background, first)
	local releaseSecond = recordStore.request(RequestPriority.Background, second)

	waitFor(function()
		expect(getRecord(first)).toBeDefined()
		expect(getRecord(second)).toBeDefined()
	end)
	local secondRecord = getRecord(second)

	releaseFirst()
	expect(getRecord(first)).toBeUndefined()
	expect(getRecord(second)).toBe(secondRecord)

	local record = getRecord(second)
	assert(record and record.status == "Loaded", "expected the second Storybook's record to survive")
	expect(record.stories[1]).toMatchObject({
		id = "Shared",
		storybook = second.storybook,
	})

	releaseSecond()
	expect(getRecord(second)).toBeUndefined()
end)

test("services an interactive request before queued background requests", function()
	recordStore = StoryModuleRecordStore.new()
	local storybook: types.LoadedStorybook = {
		name = "Storybook",
		source = Instance.new("ModuleScript"),
		storyRoots = {},
	}
	local requests = createOrderedRequests(5, storybook)
	local selected = requests[5]

	for _, request in requests do
		recordStore.request(RequestPriority.Background, request)
	end
	recordStore.request(RequestPriority.Interactive, selected)

	waitFor(function()
		for _, request in requests do
			expect(getRecord(request)).toBeDefined()
		end
	end)

	expect(selected.storyModule:GetAttribute("Order")).toBe(1)
	expect(selected.storyModule:GetAttribute("LoadCount")).toBe(1)
end)

test("upgrades a queued background request when re-requested interactively", function()
	recordStore = StoryModuleRecordStore.new()
	local storybook: types.LoadedStorybook = {
		name = "Storybook",
		source = Instance.new("ModuleScript"),
		storyRoots = {},
	}
	local requests = createOrderedRequests(5, storybook)
	local upgraded = requests[4]

	for _, request in requests do
		recordStore.request(RequestPriority.Background, request)
	end
	recordStore.request(RequestPriority.Interactive, upgraded)

	waitFor(function()
		for _, request in requests do
			expect(getRecord(request)).toBeDefined()
		end
	end)

	-- The upgrade moves the entry to the interactive queue without a second load.
	expect(upgraded.storyModule:GetAttribute("Order")).toBe(1)
	expect(upgraded.storyModule:GetAttribute("LoadCount")).toBe(1)
end)

test("reloads with the replacement storybook when the request's storybook changes", function()
	recordStore = StoryModuleRecordStore.new()
	local request = createRequest("Refreshed")

	recordStore.request(RequestPriority.Background, request)

	waitFor(function()
		expect(getRecord(request)).toBeDefined()
	end)

	local replacementStorybook: types.LoadedStorybook = {
		name = "Replacement",
		source = request.storybook.source,
		storyRoots = {},
	}

	recordStore.request(RequestPriority.Background, {
		storyModule = request.storyModule,
		storybook = replacementStorybook,
	})

	waitFor(function()
		local record = getRecord(request)
		assert(record and record.status == "Loaded", "expected the record to reload with the replacement storybook")
		expect(record.stories[1].storybook).toBe(replacementStorybook)
	end)
end)

test("does not reload again when a replacement storybook arrives after a source edit", function()
	local root = createRoot()
	local loadCount = Instance.new("IntValue")
	loadCount.Name = "LoadCount"
	loadCount.Parent = root

	local storybookModule = Instance.new("ModuleScript")
	storybookModule.Name = "Live.storybook"
	storybookModule.Source = 'return { name = "Before", storyRoots = { script.Parent } }'
	storybookModule.Parent = root

	local storyModule = Instance.new("ModuleScript")
	storyModule.Name = "Live.story"
	storyModule.Source = [[
		script.Parent.LoadCount.Value += 1
		return { name = "Live", story = function() end }
	]]
	storyModule.Parent = root

	local initialRequest: StoryRequest = {
		storyModule = storyModule,
		storybook = {
			name = "Before",
			source = storybookModule,
			storyRoots = { root },
		},
	}

	recordStore = StoryModuleRecordStore.new()
	recordStore.request(RequestPriority.Interactive, initialRequest)

	waitFor(function()
		local record = getRecord(initialRequest)
		assert(record and record.status == "Loaded", "expected the story to load")
		expect(record.stories[1].storybook.name).toBe("Before")
		expect(loadCount.Value).toBe(1)
	end)

	storybookModule.Source = 'return { name = "After", storyRoots = { script.Parent } }'

	waitFor(function()
		local record = getRecord(initialRequest)
		assert(record and record.status == "Loaded", "expected the story to reload from the edited storybook")
		expect(record.stories[1].storybook.name).toBe("After")
	end)

	recordStore.request(RequestPriority.Interactive, {
		storyModule = storyModule,
		storybook = {
			name = "After",
			source = storybookModule,
			storyRoots = { root },
		},
	})

	task.wait(0.2)
	expect(loadCount.Value).toBe(2)
end)

test("removes the record when the story module is destroyed", function()
	recordStore = StoryModuleRecordStore.new()
	local request = createRequest("Doomed")

	recordStore.request(RequestPriority.Background, request)

	waitFor(function()
		expect(getRecord(request)).toBeDefined()
	end)

	request.storyModule:Destroy()

	waitFor(function()
		expect(getRecord(request)).toBeUndefined()
	end)
end)

test("removes records when the storybook module is destroyed", function()
	recordStore = StoryModuleRecordStore.new()
	local first = createRequest("First")
	local second = createRequest("Second")
	second.storybook = first.storybook

	recordStore.request(RequestPriority.Background, first)
	recordStore.request(RequestPriority.Background, second)

	waitFor(function()
		expect(getRecord(first)).toBeDefined()
		expect(getRecord(second)).toBeDefined()
	end)

	first.storybook.source:Destroy()

	waitFor(function()
		local firstKey = next(recordStore.getRecords())
		expect(firstKey).toBeUndefined()
	end)
end)

test("clear drops every record and outstanding request", function()
	recordStore = StoryModuleRecordStore.new()
	local request = createRequest("Cleared")

	recordStore.request(RequestPriority.Background, request)

	waitFor(function()
		expect(getRecord(request)).toBeDefined()
	end)

	recordStore.clear()

	local recordKey = next(recordStore.getRecords())
	expect(recordKey).toBeUndefined()

	-- The store must accept fresh requests after a clear.
	recordStore.request(RequestPriority.Background, request)
	waitFor(function()
		expect(getRecord(request)).toBeDefined()
	end)
end)

test("releasing a request from before clear preserves its replacement record", function()
	recordStore = StoryModuleRecordStore.new()
	local request = createRequest("Replaced")
	local releaseOld = recordStore.request(RequestPriority.Background, request)

	waitFor(function()
		expect(getRecord(request)).toBeDefined()
	end)

	recordStore.clear()
	local releaseNew = recordStore.request(RequestPriority.Background, request)
	local replacementRecord: StoryModuleRecordStore.StoryModuleRecord?
	waitFor(function()
		replacementRecord = getRecord(request)
		assert(replacementRecord and replacementRecord.status == "Loaded", "expected the replacement story to load")
		expect(replacementRecord.stories[1].name).toBe("Replaced")
	end)

	releaseOld()
	expect(getRecord(request)).toBe(replacementRecord)

	releaseNew()
	expect(getRecord(request)).toBeUndefined()
end)

test("requests after destroy are no-ops", function()
	recordStore = StoryModuleRecordStore.new()
	recordStore.destroy()

	local request = createRequest("TooLate")
	local release = recordStore.request(RequestPriority.Background, request)
	release()

	task.wait()
	local recordKey = next(recordStore.getRecords())
	expect(recordKey).toBeUndefined()
end)

--[[
	Editing a module in Studio changes its Source on every keystroke. These
	specs make a burst of edits closer together than the store's 0.3-second
	quiet period (RELOAD_QUIET_PERIOD_SECONDS), the way typing does, and count
	how often the story module is evaluated.

	The store only waits for modules open in the script editor, and nothing is
	open outside Studio, so these specs create a store that treats every module
	as open.
]]
local TYPING_INTERVAL_SECONDS = 0.1

local function createTypingRecordStore()
	return StoryModuleRecordStore.new({
		isOpenInScriptEditor = function()
			return true
		end,
	})
end

test("reloads once when a replacement storybook arrives during the quiet period", function()
	local root = createRoot()
	local loadCount = Instance.new("IntValue")
	loadCount.Name = "LoadCount"
	loadCount.Parent = root

	local request = createRequest("ReplacedWhileTyping")
	request.storyModule.Parent = root
	local function setVersion(version: number)
		request.storyModule.Source = "script.Parent.LoadCount.Value += 1\n"
			.. `return \{ name = "Version {version}", story = function() end \}`
	end
	setVersion(0)

	recordStore = createTypingRecordStore()
	recordStore.request(RequestPriority.Interactive, request)

	waitFor(function()
		expect(loadCount.Value).toBe(1)
	end)

	local replacementStorybook: types.LoadedStorybook = {
		name = "Replacement",
		source = request.storybook.source,
		storyRoots = {},
	}

	-- The short wait lets the edit start its quiet-period timer before the
	-- replacement arrives.
	setVersion(1)
	task.wait(0.05)
	recordStore.request(RequestPriority.Interactive, {
		storyModule = request.storyModule,
		storybook = replacementStorybook,
	})

	waitFor(function()
		local record = getRecord(request)
		assert(record and record.status == "Loaded", "expected the story to reload")
		expect(record.stories[1].name).toBe("Version 1")
		expect(record.stories[1].storybook).toBe(replacementStorybook)
	end)

	-- Waiting past the quiet period lets a reload from the edit's timer show
	-- up in the count.
	task.wait(0.5)
	expect(loadCount.Value).toBe(2)
end)

test("reloads a story once after a burst of edits to its source", function()
	local root = createRoot()
	local loadCount = Instance.new("IntValue")
	loadCount.Name = "LoadCount"
	loadCount.Parent = root

	local request = createRequest("Typed")
	request.storyModule.Parent = root
	local function setVersion(version: number)
		request.storyModule.Source = "script.Parent.LoadCount.Value += 1\n"
			.. `return \{ name = "Version {version}", story = function() end \}`
	end
	setVersion(0)

	recordStore = createTypingRecordStore()
	recordStore.request(RequestPriority.Interactive, request)

	waitFor(function()
		expect(loadCount.Value).toBe(1)
	end)

	for version = 1, 3 do
		setVersion(version)
		task.wait(TYPING_INTERVAL_SECONDS)
	end

	waitFor(function()
		local record = getRecord(request)
		assert(record and record.status == "Loaded", "expected the edited story to reload")
		expect(record.stories[1].name).toBe("Version 3")
	end, { timeout = 5 })

	-- If each edit still reloaded the Story, some of those reloads would land
	-- after the record shows the final version. Waiting past the quiet period
	-- lets them show up in the count.
	task.wait(0.5)
	expect(loadCount.Value).toBe(2)
end)

test("reloads a story once after a burst of edits to a module it requires", function()
	local root = createRoot()
	local loadCount = Instance.new("IntValue")
	loadCount.Name = "LoadCount"
	loadCount.Parent = root

	local dependency = Instance.new("ModuleScript")
	dependency.Name = "Dependency"
	dependency.Parent = root
	local function setDependencyVersion(version: number)
		dependency.Source = `return {version}`
	end
	setDependencyVersion(0)

	local request = createRequest("UsesDependency")
	request.storyModule.Parent = root
	request.storyModule.Source = [[
		script.Parent.LoadCount.Value += 1
		local version = require(script.Parent.Dependency)
		return { name = "UsesDependency", story = function() return version end }
	]]

	recordStore = createTypingRecordStore()
	recordStore.request(RequestPriority.Interactive, request)

	waitFor(function()
		expect(loadCount.Value).toBe(1)
	end)

	for version = 1, 3 do
		setDependencyVersion(version)
		task.wait(TYPING_INTERVAL_SECONDS)
	end

	waitFor(function()
		local record = getRecord(request)
		assert(record and record.status == "Loaded", "expected the story to reload with its dependency")
		expect((record.stories[1].story :: () -> number)()).toBe(3)
	end, { timeout = 5 })

	task.wait(0.5)
	expect(loadCount.Value).toBe(2)
end)

describe("a module that stops loading after it loaded once", function()
	local function loadWorkingStory(name: string)
		local root = createRoot()
		local request = createRequest(name)
		request.storyModule.Parent = root
		request.storyModule.Source = `return \{ name = "Working", story = function() end \}`

		recordStore = StoryModuleRecordStore.new()
		recordStore.request(RequestPriority.Interactive, request)

		local workingRecord: types.LoadedStoryModule
		waitFor(function()
			local record = getRecord(request)
			assert(record and record.status == "Loaded", "expected the working story to load")
			workingRecord = record
		end)

		return request, workingRecord, root
	end

	test("keeps the last working stories and reports a syntax error", function()
		local request, workingRecord = loadWorkingStory("SyntaxError")

		request.storyModule.Source = `return \{ name = "Working", story = function() end`

		waitFor(function()
			local record = getRecord(request)
			assert(record and record.status == "Loaded", "expected the last working stories to stay loaded")
			expect(record.problem).toEqual(expect.any("string"))
			expect(record.stories[1].name).toBe("Working")
			expect(record.stories).toBe(workingRecord.stories)
		end, { timeout = 5 })
	end)

	test("keeps the last working stories when the module throws while it runs", function()
		local request, workingRecord = loadWorkingStory("Throws")

		request.storyModule.Source = "local value = nil\nreturn { name = value.name, story = function() end }"

		waitFor(function()
			local record = getRecord(request)
			assert(record and record.status == "Loaded", "expected the last working stories to stay loaded")
			local problem = record.problem
			assert(problem, "expected the record to report the error")
			-- The problem starts with the error's message, without a "Failed to
			-- load story" prefix.
			expect(problem).toMatch("^[^\n]*Throws%.story[^\n]*:2: attempt to index nil with 'name'\n")
			expect(problem).never.toMatch("Failed to load story")
			expect(record.stories).toBe(workingRecord.stories)
		end, { timeout = 5 })
	end)

	test("clears the problem once the module loads again", function()
		local request = loadWorkingStory("Recovers")

		request.storyModule.Source = `return \{ name = "Working", story = function() end`

		waitFor(function()
			local record = getRecord(request)
			assert(record and record.status == "Loaded", "expected the last working stories to stay loaded")
			expect(record.problem).toEqual(expect.any("string"))
		end, { timeout = 5 })

		request.storyModule.Source = `return \{ name = "Fixed", story = function() end \}`

		waitFor(function()
			local record = getRecord(request)
			assert(record and record.status == "Loaded", "expected the fixed story to load")
			expect(record.stories[1].name).toBe("Fixed")
			expect(record.problem).toBeUndefined()
		end, { timeout = 5 })
	end)

	test("reloads once a broken dependency is fixed", function()
		local root = createRoot()
		local dependency = Instance.new("ModuleScript")
		dependency.Name = "Dependency"
		dependency.Source = "return 1"
		dependency.Parent = root

		local request = createRequest("BrokenDependency")
		request.storyModule.Parent = root
		request.storyModule.Source = [[
			local version = require(script.Parent.Dependency)
			return { name = "Version " .. version, story = function() end }
		]]

		recordStore = StoryModuleRecordStore.new()
		recordStore.request(RequestPriority.Interactive, request)

		waitFor(function()
			local record = getRecord(request)
			assert(record and record.status == "Loaded", "expected the story to load")
			expect(record.stories[1].name).toBe("Version 1")
		end)

		dependency.Source = "return ("

		waitFor(function()
			local record = getRecord(request)
			assert(record and record.status == "Loaded", "expected the last working stories to stay loaded")
			expect(record.problem).toEqual(expect.any("string"))
			expect(record.stories[1].name).toBe("Version 1")
		end, { timeout = 5 })

		dependency.Source = "return 2"

		waitFor(function()
			local record = getRecord(request)
			assert(record and record.status == "Loaded", "expected the story to reload with the fixed dependency")
			expect(record.stories[1].name).toBe("Version 2")
			expect(record.problem).toBeUndefined()
		end, { timeout = 5 })
	end)

	test("reloads once a broken dependency is fixed after an edit has loaded", function()
		local root = createRoot()
		local dependency = Instance.new("ModuleScript")
		dependency.Name = "Dependency"
		dependency.Source = "return 1"
		dependency.Parent = root

		local request = createRequest("BrokenDependencyAfterEdit")
		request.storyModule.Parent = root
		request.storyModule.Source = [[
			local version = require(script.Parent.Dependency)
			return { name = "Version " .. version, story = function() end }
		]]

		recordStore = StoryModuleRecordStore.new()
		recordStore.request(RequestPriority.Interactive, request)

		waitFor(function()
			local record = getRecord(request)
			assert(record and record.status == "Loaded", "expected the story to load")
			expect(record.stories[1].name).toBe("Version 1")
		end)

		request.storyModule.Source = [[
			local version = require(script.Parent.Dependency)
			return { name = "Edited " .. version, story = function() end }
		]]

		waitFor(function()
			local record = getRecord(request)
			assert(record and record.status == "Loaded", "expected the edited story to load")
			expect(record.stories[1].name).toBe("Edited 1")
		end, { timeout = 5 })

		dependency.Source = "return ("

		waitFor(function()
			local record = getRecord(request)
			assert(record and record.status == "Loaded", "expected the last working stories to stay loaded")
			expect(record.problem).toEqual(expect.any("string"))
			expect(record.stories[1].name).toBe("Edited 1")
		end, { timeout = 5 })

		dependency.Source = "return 2"

		waitFor(function()
			local record = getRecord(request)
			assert(record and record.status == "Loaded", "expected the story to reload with the fixed dependency")
			expect(record.stories[1].name).toBe("Edited 2")
			expect(record.problem).toBeUndefined()
		end, { timeout = 5 })
	end)
end)

--[[
	A module that isn't open in the script editor changes when a tool such as
	Rojo syncs a saved file. These specs check that the reload starts right
	away, well inside the quiet period.
]]
local NOT_WAITING_TIMEOUT_SECONDS = 0.2

test("reloads right away when a story module that isn't open in the script editor changes", function()
	local request = createRequest("Synced")

	recordStore = StoryModuleRecordStore.new({
		isOpenInScriptEditor = function()
			return false
		end,
	})
	recordStore.request(RequestPriority.Interactive, request)

	waitFor(function()
		local record = getRecord(request)
		assert(record and record.status == "Loaded", "expected the story to load")
	end)

	request.storyModule.Source = `return \{ name = "Saved", story = function() end \}`

	waitFor(function()
		local record = getRecord(request)
		assert(record and record.status == "Loaded", "expected the saved story to load")
		expect(record.stories[1].name).toBe("Saved")
	end, { timeout = NOT_WAITING_TIMEOUT_SECONDS })
end)

test("reloads right away when a dependency that isn't open changes, even while the story is open", function()
	local root = createRoot()
	local dependency = Instance.new("ModuleScript")
	dependency.Name = "Dependency"
	dependency.Source = "return 1"
	dependency.Parent = root

	local request = createRequest("OpenStory")
	request.storyModule.Parent = root
	request.storyModule.Source = [[
		local version = require(script.Parent.Dependency)
		return { name = "Version " .. version, story = function() end }
	]]

	recordStore = StoryModuleRecordStore.new({
		isOpenInScriptEditor = function(module)
			return module == request.storyModule
		end,
	})
	recordStore.request(RequestPriority.Interactive, request)

	waitFor(function()
		local record = getRecord(request)
		assert(record and record.status == "Loaded", "expected the story to load")
		expect(record.stories[1].name).toBe("Version 1")
	end)

	dependency.Source = "return 2"

	waitFor(function()
		local record = getRecord(request)
		assert(record and record.status == "Loaded", "expected the story to reload with the saved dependency")
		expect(record.stories[1].name).toBe("Version 2")
	end, { timeout = NOT_WAITING_TIMEOUT_SECONDS })
end)

describe("shared dependency reloads", function()
	type SharedDep = {
		version: number,
	}

	local function createSharedStory(parent: Instance, name: string, storybook: types.LoadedStorybook): StoryRequest
		local storyModule = Instance.new("ModuleScript")
		storyModule.Name = `{name}.story`
		storyModule.Source = [[
			local dependency = require(script.Parent.Dependency)
			return {
				name = "]] .. name .. [[",
				story = function()
					return dependency
				end,
			}
		]]
		storyModule.Parent = parent

		return {
			storyModule = storyModule,
			storybook = storybook,
		}
	end

	local function readStoryDependency(request: StoryRequest): SharedDep
		local record = getRecord(request)
		assert(record and record.status == "Loaded", `expected {request.storyModule.Name} to load`)
		local storyFn = record.stories[1].story :: () -> SharedDep
		return storyFn()
	end

	test("evaluates a shared dependency once across reloading stories and shares the reloaded instance", function()
		local root = createRoot()
		local dependencyLoadCount = Instance.new("IntValue")
		dependencyLoadCount.Name = "DependencyLoadCount"
		dependencyLoadCount.Parent = root

		local dependency = Instance.new("ModuleScript")
		dependency.Name = "Dependency"
		dependency.Parent = root
		local function setDependencyVersion(version: number)
			dependency.Source = "script.Parent.DependencyLoadCount.Value += 1\n" .. `return \{ version = {version} \}`
		end
		setDependencyVersion(1)

		local storybook: types.LoadedStorybook = {
			name = "Storybook",
			source = Instance.new("ModuleScript"),
			storyRoots = {},
		}
		local first = createSharedStory(root, "First", storybook)
		local second = createSharedStory(root, "Second", storybook)
		local third = createSharedStory(root, "Third", storybook)

		recordStore = StoryModuleRecordStore.new()
		recordStore.request(RequestPriority.Background, first)
		recordStore.request(RequestPriority.Background, second)
		recordStore.request(RequestPriority.Background, third)

		local initialRef: SharedDep
		waitFor(function()
			local firstDep = readStoryDependency(first)
			local secondDep = readStoryDependency(second)
			local thirdDep = readStoryDependency(third)
			expect(firstDep.version).toBe(1)
			expect(secondDep).toBe(firstDep)
			expect(thirdDep).toBe(firstDep)
			initialRef = firstDep
		end)
		expect(dependencyLoadCount.Value).toBe(1)

		setDependencyVersion(2)

		local firstEditRef: SharedDep
		waitFor(function()
			local firstDep = readStoryDependency(first)
			local secondDep = readStoryDependency(second)
			local thirdDep = readStoryDependency(third)
			expect(firstDep.version).toBe(2)
			expect(secondDep.version).toBe(2)
			expect(thirdDep.version).toBe(2)
			expect(secondDep).toBe(firstDep)
			expect(thirdDep).toBe(firstDep)
			expect(firstDep).never.toBe(initialRef)
			firstEditRef = firstDep
		end)
		task.wait(0.2)
		expect(dependencyLoadCount.Value).toBe(2)

		setDependencyVersion(3)

		waitFor(function()
			local firstDep = readStoryDependency(first)
			local secondDep = readStoryDependency(second)
			local thirdDep = readStoryDependency(third)
			expect(firstDep.version).toBe(3)
			expect(secondDep.version).toBe(3)
			expect(thirdDep.version).toBe(3)
			expect(secondDep).toBe(firstDep)
			expect(thirdDep).toBe(firstDep)
			expect(firstDep).never.toBe(firstEditRef)
		end)
		task.wait(0.2)
		expect(dependencyLoadCount.Value).toBe(3)
	end)

	test(
		"keeps sibling caches untouched on a single story edit, then shares one loader on a later dependency edit",
		function()
			local root = createRoot()
			local dependencyLoadCount = Instance.new("IntValue")
			dependencyLoadCount.Name = "DependencyLoadCount"
			dependencyLoadCount.Parent = root

			local siblingDependencyLoadCount = Instance.new("IntValue")
			siblingDependencyLoadCount.Name = "SiblingDependencyLoadCount"
			siblingDependencyLoadCount.Parent = root

			local firstLoadCount = Instance.new("IntValue")
			firstLoadCount.Name = "FirstLoadCount"
			firstLoadCount.Parent = root

			local secondLoadCount = Instance.new("IntValue")
			secondLoadCount.Name = "SecondLoadCount"
			secondLoadCount.Parent = root

			local dependency = Instance.new("ModuleScript")
			dependency.Name = "Dependency"
			dependency.Parent = root
			local function setDependencyVersion(version: number)
				dependency.Source = "script.Parent.DependencyLoadCount.Value += 1\n"
					.. `return \{ version = {version} \}`
			end
			setDependencyVersion(1)

			local siblingDependency = Instance.new("ModuleScript")
			siblingDependency.Name = "SiblingDependency"
			siblingDependency.Source = "script.Parent.SiblingDependencyLoadCount.Value += 1\nreturn {}"
			siblingDependency.Parent = root

			local storybook: types.LoadedStorybook = {
				name = "Storybook",
				source = Instance.new("ModuleScript"),
				storyRoots = {},
			}

			local firstStory = Instance.new("ModuleScript")
			firstStory.Name = "First.story"
			firstStory.Source = [[
				script.Parent.FirstLoadCount.Value += 1
				local dependency = require(script.Parent.Dependency)
				return {
					name = "First",
					story = function()
						return dependency
					end,
				}
			]]
			firstStory.Parent = root

			local secondStory = Instance.new("ModuleScript")
			secondStory.Name = "Second.story"
			secondStory.Source = [[
				script.Parent.SecondLoadCount.Value += 1
				local dependency = require(script.Parent.Dependency)
				require(script.Parent.SiblingDependency)
				return {
					name = "Second",
					story = function()
						return dependency
					end,
				}
			]]
			secondStory.Parent = root

			local first: StoryRequest = {
				storyModule = firstStory,
				storybook = storybook,
			}
			local second: StoryRequest = {
				storyModule = secondStory,
				storybook = storybook,
			}

			recordStore = StoryModuleRecordStore.new()
			recordStore.request(RequestPriority.Background, first)
			recordStore.request(RequestPriority.Background, second)

			local initialRef: SharedDep
			waitFor(function()
				local firstDep = readStoryDependency(first)
				local secondDep = readStoryDependency(second)
				expect(firstDep.version).toBe(1)
				expect(secondDep).toBe(firstDep)
				initialRef = firstDep
			end)
			expect(dependencyLoadCount.Value).toBe(1)
			expect(siblingDependencyLoadCount.Value).toBe(1)
			expect(firstLoadCount.Value).toBe(1)
			expect(secondLoadCount.Value).toBe(1)

			firstStory.Source = [[
				script.Parent.FirstLoadCount.Value += 1
				local dependency = require(script.Parent.Dependency)
				return {
					name = "First edited",
					story = function()
						return dependency
					end,
				}
			]]

			waitFor(function()
				local record = getRecord(first)
				assert(record and record.status == "Loaded", "expected the edited story to reload")
				expect(record.stories[1].name).toBe("First edited")
			end)
			task.wait(0.2)
			expect(firstLoadCount.Value).toBe(2)
			expect(secondLoadCount.Value).toBe(1)
			expect(siblingDependencyLoadCount.Value).toBe(1)
			expect(dependencyLoadCount.Value).toBe(2)
			expect(readStoryDependency(second)).toBe(initialRef)

			setDependencyVersion(2)

			waitFor(function()
				local firstRecord = getRecord(first)
				assert(firstRecord and firstRecord.status == "Loaded", "expected the edited story to reload")
				expect(firstRecord.stories[1].name).toBe("First edited")

				local firstDep = readStoryDependency(first)
				local secondDep = readStoryDependency(second)
				expect(firstDep.version).toBe(2)
				expect(secondDep.version).toBe(2)
				expect(secondDep).toBe(firstDep)
			end)
			task.wait(0.2)
			expect(dependencyLoadCount.Value).toBe(3)
			expect(firstLoadCount.Value).toBe(3)
			expect(secondLoadCount.Value).toBe(2)
		end
	)

	test("recovers all stories sharing a dependency after a syntax error is fixed", function()
		local root = createRoot()
		local dependencyLoadCount = Instance.new("IntValue")
		dependencyLoadCount.Name = "DependencyLoadCount"
		dependencyLoadCount.Parent = root

		local dependency = Instance.new("ModuleScript")
		dependency.Name = "Dependency"
		dependency.Source = "script.Parent.DependencyLoadCount.Value += 1\nreturn { version = 1 }"
		dependency.Parent = root

		local storybook: types.LoadedStorybook = {
			name = "Storybook",
			source = Instance.new("ModuleScript"),
			storyRoots = {},
		}
		local first = createSharedStory(root, "First", storybook)
		local second = createSharedStory(root, "Second", storybook)

		recordStore = StoryModuleRecordStore.new()
		recordStore.request(RequestPriority.Interactive, first)
		recordStore.request(RequestPriority.Interactive, second)

		waitFor(function()
			expect(readStoryDependency(first).version).toBe(1)
			expect(readStoryDependency(second).version).toBe(1)
		end)
		expect(dependencyLoadCount.Value).toBe(1)

		dependency.Source = "return ("

		waitFor(function()
			local firstRecord = getRecord(first)
			local secondRecord = getRecord(second)
			assert(firstRecord and firstRecord.status == "Loaded", "expected first story to stay loaded")
			assert(secondRecord and secondRecord.status == "Loaded", "expected second story to stay loaded")
			expect(firstRecord.problem).toEqual(expect.any("string"))
			expect(secondRecord.problem).toEqual(expect.any("string"))
			expect(secondRecord.problem).never.toMatch("Requested module was required recursively")
			expect(readStoryDependency(first).version).toBe(1)
			expect(readStoryDependency(second).version).toBe(1)
		end, { timeout = 5 })

		dependency.Source = "script.Parent.DependencyLoadCount.Value += 1\nreturn { version = 2 }"

		waitFor(function()
			local firstRecord = getRecord(first)
			local secondRecord = getRecord(second)
			assert(firstRecord and firstRecord.status == "Loaded", "expected first story to recover")
			assert(secondRecord and secondRecord.status == "Loaded", "expected second story to recover")
			expect(firstRecord.problem).toBeUndefined()
			expect(secondRecord.problem).toBeUndefined()

			local firstDep = readStoryDependency(first)
			local secondDep = readStoryDependency(second)
			expect(firstDep.version).toBe(2)
			expect(secondDep.version).toBe(2)
			expect(secondDep).toBe(firstDep)
		end, { timeout = 5 })
		task.wait(0.2)
		expect(dependencyLoadCount.Value).toBe(2)
	end)

	test("evaluates a shared dependency once across multiple stories after a typing burst", function()
		local root = createRoot()
		local dependencyLoadCount = Instance.new("IntValue")
		dependencyLoadCount.Name = "DependencyLoadCount"
		dependencyLoadCount.Parent = root

		local dependency = Instance.new("ModuleScript")
		dependency.Name = "Dependency"
		dependency.Parent = root
		local function setDependencyVersion(version: number)
			dependency.Source = "script.Parent.DependencyLoadCount.Value += 1\n" .. `return \{ version = {version} \}`
		end
		setDependencyVersion(0)

		local storybook: types.LoadedStorybook = {
			name = "Storybook",
			source = Instance.new("ModuleScript"),
			storyRoots = {},
		}
		local first = createSharedStory(root, "First", storybook)
		local second = createSharedStory(root, "Second", storybook)

		recordStore = createTypingRecordStore()
		recordStore.request(RequestPriority.Interactive, first)
		recordStore.request(RequestPriority.Interactive, second)

		waitFor(function()
			expect(readStoryDependency(first).version).toBe(0)
			expect(readStoryDependency(second).version).toBe(0)
		end)
		expect(dependencyLoadCount.Value).toBe(1)

		for version = 1, 3 do
			setDependencyVersion(version)
			task.wait(TYPING_INTERVAL_SECONDS)
		end

		waitFor(function()
			local firstDep = readStoryDependency(first)
			local secondDep = readStoryDependency(second)
			expect(firstDep.version).toBe(3)
			expect(secondDep.version).toBe(3)
			expect(secondDep).toBe(firstDep)
		end, { timeout = 5 })

		task.wait(0.5)
		expect(dependencyLoadCount.Value).toBe(2)
	end)

	test("reloads when a dependency is fixed after an initial story load fails", function()
		local root = createRoot()
		local config = Instance.new("ModuleScript")
		config.Name = "Config"
		config.Source = "return { isValid = false }"
		config.Parent = root

		local storybook: types.LoadedStorybook = {
			name = "Storybook",
			source = Instance.new("ModuleScript"),
			storyRoots = {},
		}

		local storyModule = Instance.new("ModuleScript")
		storyModule.Name = "Configured.story"
		storyModule.Source = [[
			local config = require(script.Parent.Config)
			assert(config.isValid, "invalid config")
			return {
				name = "Configured",
				story = function() end,
			}
		]]
		storyModule.Parent = root

		local request: StoryRequest = {
			storyModule = storyModule,
			storybook = storybook,
		}

		recordStore = StoryModuleRecordStore.new()
		recordStore.request(RequestPriority.Interactive, request)

		waitFor(function()
			local record = getRecord(request)
			assert(record and record.status == "Unavailable", "expected the initial load to fail")
			expect(record.problem).toMatch("invalid config")
		end)

		config.Source = "return { isValid = true }"

		waitFor(function()
			local record = getRecord(request)
			assert(record and record.status == "Loaded", "expected fixing the dependency to reload the story")
			expect(record.stories[1].name).toBe("Configured")
		end, { timeout = 5 })
	end)

	test("reports the syntax error instead of recursive require after a sibling story succeeded", function()
		local root = createRoot()
		local healthyDep = Instance.new("ModuleScript")
		healthyDep.Name = "HealthyDependency"
		healthyDep.Source = "return { version = 1 }"
		healthyDep.Parent = root

		local brokenDep = Instance.new("ModuleScript")
		brokenDep.Name = "BrokenDependency"
		brokenDep.Source = "return ("
		brokenDep.Parent = root

		local storybook: types.LoadedStorybook = {
			name = "Storybook",
			source = Instance.new("ModuleScript"),
			storyRoots = {},
		}

		local healthyStory = Instance.new("ModuleScript")
		healthyStory.Name = "Healthy.story"
		healthyStory.Source = [[
			local dep = require(script.Parent.HealthyDependency)
			return {
				name = "Healthy " .. dep.version,
				story = function() end,
			}
		]]
		healthyStory.Parent = root

		local function createBrokenDepStory(name: string): StoryRequest
			local storyModule = Instance.new("ModuleScript")
			storyModule.Name = `{name}.story`
			storyModule.Source = [[
				require(script.Parent.BrokenDependency)
				return {
					name = "Broken",
					story = function() end,
				}
			]]
			storyModule.Parent = root
			return {
				storyModule = storyModule,
				storybook = storybook,
			}
		end

		local healthy: StoryRequest = {
			storyModule = healthyStory,
			storybook = storybook,
		}
		local first = createBrokenDepStory("First")
		local second = createBrokenDepStory("Second")

		recordStore = StoryModuleRecordStore.new()
		recordStore.request(RequestPriority.Interactive, healthy)

		waitFor(function()
			local record = getRecord(healthy)
			assert(record and record.status == "Loaded", "expected the healthy sibling to load first")
			expect(record.stories[1].name).toBe("Healthy 1")
		end)

		recordStore.request(RequestPriority.Interactive, first)
		recordStore.request(RequestPriority.Interactive, second)

		waitFor(function()
			local firstRecord = getRecord(first)
			local secondRecord = getRecord(second)
			assert(firstRecord and firstRecord.status == "Unavailable", "expected first story to fail")
			assert(secondRecord and secondRecord.status == "Unavailable", "expected second story to fail")
			expect(firstRecord.problem).never.toMatch("Requested module was required recursively")
			expect(secondRecord.problem).never.toMatch("Requested module was required recursively")
		end)

		healthyDep.Source = "return { version = 2 }"

		waitFor(function()
			local record = getRecord(healthy)
			assert(record and record.status == "Loaded", "expected the healthy sibling to keep reloading")
			expect(record.stories[1].name).toBe("Healthy 2")
		end, { timeout = 5 })
	end)

	test("keeps healthy siblings sharing one dependency cache when another story throws between them", function()
		local root = createRoot()
		local dependencyLoadCount = Instance.new("IntValue")
		dependencyLoadCount.Name = "DependencyLoadCount"
		dependencyLoadCount.Parent = root

		local dependency = Instance.new("ModuleScript")
		dependency.Name = "Dependency"
		dependency.Parent = root
		local function setDependencyVersion(version: number)
			dependency.Source = "script.Parent.DependencyLoadCount.Value += 1\n" .. `return \{ version = {version} \}`
		end
		setDependencyVersion(1)

		local storybook: types.LoadedStorybook = {
			name = "Storybook",
			source = Instance.new("ModuleScript"),
			storyRoots = {},
		}

		local first = createSharedStory(root, "First", storybook)

		local brokenModule = Instance.new("ModuleScript")
		brokenModule.Name = "Broken.story"
		brokenModule.Source = 'error("broken story")'
		brokenModule.Parent = root
		local broken: StoryRequest = {
			storyModule = brokenModule,
			storybook = storybook,
		}

		local third = createSharedStory(root, "Third", storybook)

		recordStore = StoryModuleRecordStore.new()
		recordStore.request(RequestPriority.Background, first)
		recordStore.request(RequestPriority.Background, broken)
		recordStore.request(RequestPriority.Background, third)

		waitFor(function()
			local firstDep = readStoryDependency(first)
			local thirdDep = readStoryDependency(third)
			local brokenRecord = getRecord(broken)
			assert(brokenRecord and brokenRecord.status == "Unavailable", "expected the broken story to fail")
			expect(firstDep.version).toBe(1)
			expect(thirdDep).toBe(firstDep)
		end)
		expect(dependencyLoadCount.Value).toBe(1)

		setDependencyVersion(2)

		waitFor(function()
			local firstDep = readStoryDependency(first)
			local thirdDep = readStoryDependency(third)
			expect(firstDep.version).toBe(2)
			expect(thirdDep.version).toBe(2)
			expect(thirdDep).toBe(firstDep)
		end, { timeout = 5 })
		task.wait(0.2)
		expect(dependencyLoadCount.Value).toBe(2)
	end)
end)

describe("yielding story modules", function()
	local function createYieldingStory(root: Folder, storybook: types.LoadedStorybook, name: string, storyName: string)
		local started = Instance.new("IntValue")
		started.Name = `{name}Started`
		started.Parent = root

		local finished = Instance.new("IntValue")
		finished.Name = `{name}Finished`
		finished.Parent = root

		local gate = Instance.new("BindableEvent")
		gate.Name = `{name}Gate`
		gate.Parent = root

		local storyModule = Instance.new("ModuleScript")
		storyModule.Name = `{name}.story`
		storyModule.Source = `script.Parent.{started.Name}.Value += 1\n`
			.. `script.Parent.{gate.Name}.Event:Wait()\n`
			.. `script.Parent.{finished.Name}.Value += 1\n`
			.. `return \{ name = "{storyName}", story = function() end \}`
		storyModule.Parent = root

		local request: StoryRequest = {
			storyModule = storyModule,
			storybook = storybook,
		}

		return {
			request = request,
			started = started,
			finished = finished,
			gate = gate,
		}
	end

	test("loads an interactive request in the same Storybook while another story module is yielding", function()
		local root = createRoot()
		local fast = createRequest("Fast")
		fast.storyModule.Parent = root
		local slow = createYieldingStory(root, fast.storybook, "Slow", "Slow")

		recordStore = StoryModuleRecordStore.new()
		recordStore.request(RequestPriority.Background, slow.request)

		waitFor(function()
			expect(slow.started.Value).toBe(1)
		end)

		recordStore.request(RequestPriority.Interactive, fast)

		waitFor(function()
			local record = getRecord(fast)
			assert(record and record.status == "Loaded", "expected the interactive story to load while Slow is yielded")
			expect(record.stories[1].name).toBe("Fast")
		end)
		expect(getRecord(slow.request)).toBeUndefined()

		slow.gate:Fire()

		waitFor(function()
			local record = getRecord(slow.request)
			assert(record and record.status == "Loaded", "expected the yielding story to publish after resuming")
			expect(record.stories[1].name).toBe("Slow")
		end)
	end)

	test("loads a background request queued behind a yielding story module", function()
		local root = createRoot()
		local queued = createRequest("Queued")
		queued.storyModule.Parent = root
		local slow = createYieldingStory(root, queued.storybook, "Slow", "Slow")

		recordStore = StoryModuleRecordStore.new()
		recordStore.request(RequestPriority.Background, slow.request)
		recordStore.request(RequestPriority.Background, queued)

		waitFor(function()
			local record = getRecord(queued)
			assert(record and record.status == "Loaded", "expected the queued background story to load")
			expect(record.stories[1].name).toBe("Queued")
		end)
		expect(slow.started.Value).toBe(1)
		expect(getRecord(slow.request)).toBeUndefined()

		slow.gate:Fire()

		waitFor(function()
			local record = getRecord(slow.request)
			assert(record and record.status == "Loaded", "expected the yielding story to publish after resuming")
			expect(record.stories[1].name).toBe("Slow")
		end)
	end)

	test("drops the result when a yielding story module is released before it resumes", function()
		local root = createRoot()
		local sentinel = createRequest("Sentinel")
		sentinel.storyModule.Parent = root
		local slow = createYieldingStory(root, sentinel.storybook, "Slow", "Slow")

		recordStore = StoryModuleRecordStore.new()
		local releaseSlow = recordStore.request(RequestPriority.Background, slow.request)

		waitFor(function()
			expect(slow.started.Value).toBe(1)
		end)

		releaseSlow()
		slow.gate:Fire()

		waitFor(function()
			expect(slow.finished.Value).toBe(1)
		end)

		recordStore.request(RequestPriority.Interactive, sentinel)
		waitFor(function()
			local record = getRecord(sentinel)
			assert(record and record.status == "Loaded", "expected the store to keep servicing requests")
			expect(record.stories[1].name).toBe("Sentinel")
		end)
		expect(getRecord(slow.request)).toBeUndefined()
	end)

	test("drops a superseded yielding reload without clobbering the newer loader", function()
		local root = createRoot()
		local dependency = Instance.new("ModuleScript")
		dependency.Name = "Dependency"
		dependency.Source = "return 1"
		dependency.Parent = root

		local slow = createYieldingStory(root, createRequest("Host").storybook, "Superseded", "Stale")
		slow.request.storyModule.Source = `return \{ name = "Initial", story = function() end \}`

		recordStore = StoryModuleRecordStore.new()
		recordStore.request(RequestPriority.Interactive, slow.request)

		waitFor(function()
			local record = getRecord(slow.request)
			assert(record and record.status == "Loaded", "expected the initial version to load")
			expect(record.stories[1].name).toBe("Initial")
		end)

		slow.request.storyModule.Source = `script.Parent.{slow.started.Name}.Value += 1\n`
			.. `script.Parent.{slow.gate.Name}.Event:Wait()\n`
			.. `script.Parent.{slow.finished.Name}.Value += 1\n`
			.. `return \{ name = "Stale", story = function() end \}`

		waitFor(function()
			expect(slow.started.Value).toBe(1)
		end)

		slow.request.storyModule.Source = [[
			local version = require(script.Parent.Dependency)
			return { name = "Current " .. version, story = function() end }
		]]

		waitFor(function()
			local record = getRecord(slow.request)
			assert(record and record.status == "Loaded", "expected the superseding edit to load")
			expect(record.stories[1].name).toBe("Current 1")
		end)

		slow.gate:Fire()
		waitFor(function()
			expect(slow.finished.Value).toBe(1)
		end)

		local currentRecord = getRecord(slow.request)
		assert(currentRecord and currentRecord.status == "Loaded", "expected the superseding record to stay loaded")
		expect(currentRecord.stories[1].name).toBe("Current 1")

		-- Editing the dependency verifies the stale reload did not overwrite
		-- `currentLoader` when it resumed.
		dependency.Source = "return 2"
		waitFor(function()
			local record = getRecord(slow.request)
			assert(record and record.status == "Loaded", "expected the dependency edit to reload the current version")
			expect(record.stories[1].name).toBe("Current 2")
		end)
	end)

	test("re-requests a released yielding story cleanly while a sibling keeps the Storybook loader alive", function()
		local root = createRoot()
		local sibling = createRequest("Sibling")
		sibling.storyModule.Parent = root

		local shouldWait = Instance.new("BoolValue")
		shouldWait.Name = "ShouldWait"
		shouldWait.Value = true
		shouldWait.Parent = root

		local started = Instance.new("IntValue")
		started.Name = "Started"
		started.Parent = root

		local finished = Instance.new("IntValue")
		finished.Name = "Finished"
		finished.Parent = root

		local gate = Instance.new("BindableEvent")
		gate.Name = "Gate"
		gate.Parent = root

		local storyModule = Instance.new("ModuleScript")
		storyModule.Name = "ReRequested.story"
		storyModule.Source = [[
			if script.Parent.ShouldWait.Value then
				script.Parent.Started.Value += 1
				script.Parent.Gate.Event:Wait()
				script.Parent.Finished.Value += 1
				return { name = "Stale", story = function() end }
			end
			return { name = "Fresh", story = function() end }
		]]
		storyModule.Parent = root

		local slowRequest: StoryRequest = {
			storyModule = storyModule,
			storybook = sibling.storybook,
		}

		recordStore = StoryModuleRecordStore.new()
		recordStore.request(RequestPriority.Background, sibling)
		local releaseSlow = recordStore.request(RequestPriority.Background, slowRequest)

		waitFor(function()
			expect(getRecord(sibling)).toBeDefined()
			expect(started.Value).toBe(1)
		end)

		releaseSlow()
		shouldWait.Value = false
		recordStore.request(RequestPriority.Interactive, slowRequest)

		waitFor(function()
			local record = getRecord(slowRequest)
			assert(record and record.status == "Loaded", "expected the re-requested story to load")
			expect(record.stories[1].name).toBe("Fresh")
		end)

		gate:Fire()
		waitFor(function()
			expect(finished.Value).toBe(1)
		end)

		local record = getRecord(slowRequest)
		assert(record and record.status == "Loaded", "expected the fresh record to remain loaded")
		expect(record.stories[1].name).toBe("Fresh")
	end)

	test(
		"uses a fresh loader when a released yielding story finishes before its replacement leaves the queue",
		function()
			local root = createRoot()
			local sibling = createRequest("Sibling")
			sibling.storyModule.Parent = root

			local shouldWait = Instance.new("BoolValue")
			shouldWait.Name = "ShouldWait"
			shouldWait.Value = true
			shouldWait.Parent = root

			local started = Instance.new("IntValue")
			started.Name = "Started"
			started.Parent = root

			local finished = Instance.new("IntValue")
			finished.Name = "Finished"
			finished.Parent = root

			local gate = Instance.new("BindableEvent")
			gate.Name = "Gate"
			gate.Parent = root

			local storyModule = Instance.new("ModuleScript")
			storyModule.Name = "QueuedReplacement.story"
			storyModule.Source = [[
			if script.Parent.ShouldWait.Value then
				script.Parent.Started.Value += 1
				script.Parent.Gate.Event:Wait()
				script.Parent.Finished.Value += 1
				return { name = "Stale", story = function() end }
			end
			return { name = "Fresh", story = function() end }
		]]
			storyModule.Parent = root

			local slowRequest: StoryRequest = {
				storyModule = storyModule,
				storybook = sibling.storybook,
			}

			recordStore = StoryModuleRecordStore.new()
			recordStore.request(RequestPriority.Background, sibling)
			local releaseSlow = recordStore.request(RequestPriority.Background, slowRequest)

			waitFor(function()
				expect(getRecord(sibling)).toBeDefined()
				expect(started.Value).toBe(1)
			end)

			releaseSlow()
			shouldWait.Value = false
			recordStore.request(RequestPriority.Interactive, slowRequest)
			-- Resume the released attempt before task.defer drains the replacement
			-- from the queue so it finishes caching "Stale" on the shared loader first.
			gate:Fire()

			waitFor(function()
				expect(finished.Value).toBe(1)
				local record = getRecord(slowRequest)
				assert(record and record.status == "Loaded", "expected the replacement request to load")
				expect(record.stories[1].name).toBe("Fresh")
			end)
		end
	)

	test("loads two sibling stories that require the same yielding dependency", function()
		local root = createRoot()
		local started = Instance.new("IntValue")
		started.Name = "SharedDepStarted"
		started.Parent = root

		local gate = Instance.new("BindableEvent")
		gate.Name = "SharedDepGate"
		gate.Parent = root

		local dependency = Instance.new("ModuleScript")
		dependency.Name = "YieldingDependency"
		dependency.Source = [[
			script.Parent.SharedDepStarted.Value += 1
			script.Parent.SharedDepGate.Event:Wait()
			return "Ready"
		]]
		dependency.Parent = root

		local first = createRequest("First")
		first.storyModule.Source = [[
			local label = require(script.Parent.YieldingDependency)
			return { name = "First " .. label, story = function() end }
		]]
		first.storyModule.Parent = root

		local second = createRequest("Second")
		second.storyModule.Source = [[
			local label = require(script.Parent.YieldingDependency)
			return { name = "Second " .. label, story = function() end }
		]]
		second.storyModule.Parent = root
		second.storybook = first.storybook

		recordStore = StoryModuleRecordStore.new()
		recordStore.request(RequestPriority.Background, first)
		recordStore.request(RequestPriority.Background, second)

		waitFor(function()
			expect(started.Value).toBe(2)
		end)

		gate:Fire()

		waitFor(function()
			local firstRecord = getRecord(first)
			local secondRecord = getRecord(second)
			assert(firstRecord and firstRecord.status == "Loaded", "expected the first story to load")
			assert(secondRecord and secondRecord.status == "Loaded", "expected the second story to load")
			expect(firstRecord.stories[1].name).toBe("First Ready")
			expect(secondRecord.stories[1].name).toBe("Second Ready")
		end)

		dependency.Source = 'return "Updated"'

		waitFor(function()
			local firstRecord = getRecord(first)
			local secondRecord = getRecord(second)
			assert(firstRecord and firstRecord.status == "Loaded", "expected the first story to reload")
			assert(secondRecord and secondRecord.status == "Loaded", "expected the second story to reload")
			expect(firstRecord.stories[1].name).toBe("First Updated")
			expect(secondRecord.stories[1].name).toBe("Second Updated")
		end)
	end)

	test("drops the result when the store is destroyed while a story module is yielding", function()
		local root = createRoot()
		local slow = createYieldingStory(root, createRequest("Host").storybook, "Destroyed", "Destroyed")

		recordStore = StoryModuleRecordStore.new()
		recordStore.request(RequestPriority.Background, slow.request)

		waitFor(function()
			expect(slow.started.Value).toBe(1)
		end)

		recordStore.destroy()
		slow.gate:Fire()

		waitFor(function()
			expect(slow.finished.Value).toBe(1)
		end)

		local recordKey = next(recordStore.getRecords())
		expect(recordKey).toBeUndefined()
	end)
end)
