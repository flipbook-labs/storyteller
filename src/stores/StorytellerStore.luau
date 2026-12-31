--[[
	Requiring this module must do no work. Storyteller gets required
	transitively inside ModuleLoader sandboxes when a Story module's dependency
	graph includes it (Flipbook's own stories do), and a sandboxed copy must
	stay inert: starting discovery there spawns loaders, re-evaluates React
	package graphs, and feeds foreign component instances into live trees. The
	shared instance is created on the first get() call rather than at require
	time.
]]

local Charm = require("@pkg/Charm")
local ModuleLoader = require("@pkg/ModuleLoader")
local Sift = require("@pkg/Sift")

local RequestPriority = require("@root/stores/enums/RequestPriority")
local StoryModuleRecordStore = require("@root/stores/StoryModuleRecordStore")
local debounce = require("@root/debounce")
local excludeFromCharmFreeze = require("@root/stores/excludeFromCharmFreeze")
local isOrphanedStoryModule = require("@root/isOrphanedStoryModule")
local isStoryModule = require("@root/validation/isStoryModule")
local isStorybookModule = require("@root/validation/isStorybookModule")
local loadStorybookModule = require("@root/loadStorybookModule")
local logger = require("@root/logger")
local query = require("@root/stores/query")
local types = require("@root/types")

type LoadedStorybook = types.LoadedStorybook
type UnavailableStorybook = types.UnavailableStorybook

type StoryModuleRecord = StoryModuleRecordStore.StoryModuleRecord
type StoryModuleRecords = StoryModuleRecordStore.StoryModuleRecords
type StoryRequest = StoryModuleRecordStore.StoryRequest
type CleanupFn = StoryModuleRecordStore.CleanupFn
type RequestPriority = RequestPriority.RequestPriority

export type StorytellerStore = {
	acquire: () -> CleanupFn,
	start: () -> (),
	stop: () -> (),
	destroy: () -> (),

	getRoots: () -> { Instance },
	setRoots: (roots: { Instance }) -> (),

	getLoadedStorybooks: () -> { LoadedStorybook },
	getUnavailableStorybooks: () -> { UnavailableStorybook },

	getStorybookModules: () -> { ModuleScript },
	getStoryModules: () -> { ModuleScript },
	getOrphanedStoryModules: () -> { ModuleScript },

	getStoryModuleRecord: (request: StoryRequest) -> StoryModuleRecord?,
	getStoryModuleRecords: () -> StoryModuleRecords,
	requestStoryModule: (priority: RequestPriority, storyRequest: StoryRequest) -> CleanupFn,
}

local IS_SANDBOXED = ModuleLoader.isSandboxed()

local function getUnavailableStorybookSource(unavailableStorybook: UnavailableStorybook): ModuleScript
	return unavailableStorybook.storybook.source
end

local StorytellerStore = {}

function StorytellerStore.new(roots: { Instance }): StorytellerStore
	local self = {}

	local activeRoots = table.clone(roots)
	local connections: { RBXScriptConnection } = {}
	local rootConnections: { RBXScriptConnection } = {}
	local disposeStorybookModuleObserver: () -> ()
	local disposeModulesSubscription: () -> ()
	local disposeStoryModuleObserver: () -> ()

	local isDestroyed = false
	local isRunning = false

	local pendingStorybookModules: { ModuleScript } = {}
	local queuedStorybookModules: { [ModuleScript]: boolean } = {}
	local activeStorybookGenerations: { [ModuleScript]: number } = {}
	local storybookReloadGenerations: { [ModuleScript]: number } = {}
	local nextStorybookGeneration = 0
	local isProcessingStorybookModules = false
	local storybookLoadGeneration = 0

	local getStoryModules, setStoryModules = Charm.signal<<{ ModuleScript }>>({})
	self.getStoryModules = getStoryModules

	local getStorybookModules, setStorybookModules = Charm.signal<<{ ModuleScript }>>({})
	self.getStorybookModules = getStorybookModules

	--[[
		`Charm.observe` tracks a table by its keys. Observing the module lists
		directly would track them by index, so a module added or removed
		anywhere but the end would start or stop work for whichever module
		shifted into that index. Keying by module ties that work to the module
		itself.
	]]
	local function toModuleSet(getModules: () -> { ModuleScript }): () -> { [ModuleScript]: true }
		return Charm.computed(function()
			local set: { [ModuleScript]: true } = {}
			for _, module in getModules() do
				set[module] = true
			end
			return set
		end)
	end

	local getStoryModuleSet = toModuleSet(getStoryModules)
	local getStorybookModuleSet = toModuleSet(getStorybookModules)

	local getLoadedStorybooks, setLoadedStorybooks = Charm.signal<<{ LoadedStorybook }>>({})
	self.getLoadedStorybooks = getLoadedStorybooks

	local getUnavailableStorybooks, setUnavailableStorybooks = Charm.signal<<{ UnavailableStorybook }>>({})
	self.getUnavailableStorybooks = getUnavailableStorybooks

	local recordStore = StoryModuleRecordStore.new()
	self.getStoryModuleRecord = recordStore.getRecord
	self.getStoryModuleRecords = recordStore.getRecords
	self.requestStoryModule = recordStore.request

	local getOrphanedStoryModules = Charm.computed(function(): { ModuleScript }
		local orphans = {}
		for _, storyModule in getStoryModules() do
			assert(storyModule:IsA("ModuleScript"), "Luau")

			if isOrphanedStoryModule(storyModule, getLoadedStorybooks()) then
				table.insert(orphans, storyModule)
			end
		end
		return orphans
	end)
	self.getOrphanedStoryModules = getOrphanedStoryModules

	local modulesQuery = query({
		roots = activeRoots,
		selector = "ModuleScript",
	})
	self.getRoots = modulesQuery.getRoots

	local function disconnectRootConnections()
		for _, connection in rootConnections do
			connection:Disconnect()
		end
		table.clear(rootConnections)
	end

	local setRoots: (nextRoots: { Instance }) -> ()

	local function connectRootConnections()
		disconnectRootConnections()
		if not isRunning then
			return
		end

		for _, root in activeRoots do
			table.insert(
				rootConnections,
				root.Destroying:Connect(function()
					local remaining: { Instance } = {}
					for _, currentRoot in activeRoots do
						if currentRoot ~= root then
							table.insert(remaining, currentRoot)
						end
					end
					setRoots(remaining)
				end)
			)
		end
	end

	setRoots = function(nextRoots: { Instance })
		if isDestroyed then
			return
		end

		if Sift.Array.equals(activeRoots, nextRoots) then
			return
		end

		activeRoots = table.clone(nextRoots)
		modulesQuery.setRoots(activeRoots)
		connectRootConnections()
	end
	self.setRoots = setRoots

	local function classifyModules(modules: { Instance })
		local stories: { ModuleScript } = {}
		local storybooks: { ModuleScript } = {}

		for _, module in modules do
			assert(module:IsA("ModuleScript"), "Luau")

			if isStoryModule(module) then
				table.insert(stories, module)
			elseif isStorybookModule(module) then
				table.insert(storybooks, module)
			end
		end

		Charm.batch(function()
			local previousStories = getStoryModules()
			if #stories ~= #previousStories or #Sift.List.differenceSymmetric(stories, previousStories) > 0 then
				setStoryModules(stories)
			end

			local previousStorybooks = getStorybookModules()
			if
				#storybooks ~= #previousStorybooks
				or #Sift.List.differenceSymmetric(storybooks, previousStorybooks) > 0
			then
				setStorybookModules(storybooks)
			end
		end)
	end

	local function loadStorybook(storybookModule: ModuleScript)
		local moduleGeneration = activeStorybookGenerations[storybookModule]
		if moduleGeneration == nil then
			return
		end
		local reloadGeneration = storybookReloadGenerations[storybookModule]

		local loader = ModuleLoader.createModuleLoader()

		local storybook: LoadedStorybook?
		local success, result = pcall(function()
			storybook = loadStorybookModule(storybookModule, loader)
		end)

		if
			isDestroyed
			or not isRunning
			or activeStorybookGenerations[storybookModule] ~= moduleGeneration
			or storybookReloadGenerations[storybookModule] ~= reloadGeneration
		then
			return
		end

		if success and storybook then
			local loadedStorybook = storybook
			logger.info("loaded storybook", storybookModule:GetFullName())

			if loadedStorybook.packages then
				-- The Storybook owns this map, so attach the exclusion to a clone.
				local packages = table.clone(loadedStorybook.packages)
				excludeFromCharmFreeze(packages)
				loadedStorybook.packages = packages
			end

			Charm.batch(function()
				setLoadedStorybooks(function(prev)
					local new = table.clone(prev)
					local index = Sift.List.findWhere(new, function(other)
						return other.source == storybookModule
					end)
					if index then
						new[index] = loadedStorybook
					else
						table.insert(new, loadedStorybook)
					end

					return new
				end)

				setUnavailableStorybooks(function(prev)
					local index = Sift.List.findWhere(prev, function(other)
						return getUnavailableStorybookSource(other) == storybookModule
					end)
					if not index then
						return prev
					end

					local new = table.clone(prev)
					table.remove(new, index)
					return new
				end)
			end)
		else
			logger.warn("failed to load storybook", storybookModule:GetFullName(), result)

			local unavailableStorybook: UnavailableStorybook = {
				problem = tostring(result),
				storybook = {
					name = storybookModule.Name,
					source = storybookModule,
					storyRoots = {},
				},
			}

			Charm.batch(function()
				setUnavailableStorybooks(function(prev)
					local new = table.clone(prev)
					local index = Sift.List.findWhere(new, function(other)
						return getUnavailableStorybookSource(other) == storybookModule
					end)
					if index then
						new[index] = unavailableStorybook
					else
						table.insert(new, unavailableStorybook)
					end

					return new
				end)

				setLoadedStorybooks(function(prev)
					local index = Sift.List.findWhere(prev, function(other)
						return other.source == storybookModule
					end)
					if not index then
						return prev
					end

					local new = table.clone(prev)
					table.remove(new, index)
					return new
				end)
			end)
		end
	end

	local function unloadStorybook(storybookModule: ModuleScript)
		logger.debug("unloading storybook", storybookModule:GetFullName())
		Charm.batch(function()
			setLoadedStorybooks(function(prev)
				local index = Sift.List.findWhere(prev, function(storybook)
					return storybook.source == storybookModule
				end)
				if not index then
					return prev
				end

				local new = table.clone(prev)
				table.remove(new, index)
				return new
			end)

			setUnavailableStorybooks(function(prev)
				local index = Sift.List.findWhere(prev, function(unavailableStorybook)
					return getUnavailableStorybookSource(unavailableStorybook) == storybookModule
				end)
				if not index then
					return prev
				end

				local new = table.clone(prev)
				table.remove(new, index)
				return new
			end)
		end)
	end

	local function processPendingStorybookModules()
		if isProcessingStorybookModules then
			return
		end
		isProcessingStorybookModules = true

		local generation = storybookLoadGeneration
		task.defer(function()
			while generation == storybookLoadGeneration and isRunning do
				local storybookModule = table.remove(pendingStorybookModules, 1)
				if not storybookModule then
					break
				end

				if queuedStorybookModules[storybookModule] then
					queuedStorybookModules[storybookModule] = nil
					loadStorybook(storybookModule)
					task.wait()
				end
			end

			if generation == storybookLoadGeneration then
				isProcessingStorybookModules = false
			end
		end)
	end

	local function queueStorybookModule(storybookModule: ModuleScript)
		if
			not isRunning
			or activeStorybookGenerations[storybookModule] == nil
			or queuedStorybookModules[storybookModule]
		then
			return
		end

		queuedStorybookModules[storybookModule] = true
		table.insert(pendingStorybookModules, storybookModule)
		processPendingStorybookModules()
	end

	local function reloadStorybook(storybookModule: ModuleScript)
		logger.debug("reloading storybook", storybookModule:GetFullName())
		storybookReloadGenerations[storybookModule] = (storybookReloadGenerations[storybookModule] or 0) + 1
		queueStorybookModule(storybookModule)
	end

	local function stop()
		if isDestroyed then
			return
		end
		if not isRunning then
			recordStore.clear()
			return
		end
		isRunning = false
		storybookLoadGeneration += 1
		isProcessingStorybookModules = false
		table.clear(pendingStorybookModules)
		table.clear(queuedStorybookModules)
		table.clear(activeStorybookGenerations)
		table.clear(storybookReloadGenerations)

		logger.info("stopped")

		modulesQuery.stop()
		disconnectRootConnections()

		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)

		disposeStorybookModuleObserver()
		disposeModulesSubscription()
		disposeStoryModuleObserver()
		recordStore.clear()
	end
	self.stop = stop

	local function start()
		if IS_SANDBOXED then
			return
		end
		if isDestroyed or isRunning then
			return
		end
		isRunning = true

		disposeModulesSubscription = Charm.listen(modulesQuery.get, classifyModules)

		disposeStoryModuleObserver = Charm.observe(getStoryModuleSet, function(_, storyModule: ModuleScript)
			local isActive = true
			local changedConn = storyModule.Changed:Connect(debounce(function()
				if not isActive then
					return
				end
				setStoryModules(function(prev)
					return table.clone(prev)
				end)
			end))

			return function()
				isActive = false
				changedConn:Disconnect()
			end
		end)

		disposeStorybookModuleObserver = Charm.observe(getStorybookModuleSet, function(_, storybookModule: ModuleScript)
			nextStorybookGeneration += 1
			local moduleGeneration = nextStorybookGeneration
			activeStorybookGenerations[storybookModule] = moduleGeneration
			queueStorybookModule(storybookModule)

			local changedConn = storybookModule.Changed:Connect(debounce(function()
				if activeStorybookGenerations[storybookModule] ~= moduleGeneration then
					return
				end
				reloadStorybook(storybookModule)
			end))

			return function()
				if activeStorybookGenerations[storybookModule] == moduleGeneration then
					activeStorybookGenerations[storybookModule] = nil
					storybookReloadGenerations[storybookModule] = nil
				end
				queuedStorybookModules[storybookModule] = nil
				unloadStorybook(storybookModule)
				changedConn:Disconnect()
			end
		end)

		modulesQuery.start()

		connectRootConnections()
		table.insert(connections, script.Destroying:Connect(stop))

		logger.info("started", {
			storybooks = #getStorybookModules(),
			storyModules = #getStoryModules(),
		})
	end
	self.start = start

	local consumerCount = 0
	local function acquire(): CleanupFn
		if isDestroyed then
			return function() end
		end

		consumerCount += 1
		if consumerCount == 1 then
			start()
		end

		local isReleased = false
		return function()
			if isReleased then
				return
			end
			isReleased = true
			consumerCount -= 1
			if consumerCount == 0 then
				stop()
			end
		end
	end
	self.acquire = acquire

	local function destroy()
		if isDestroyed then
			return
		end

		stop()
		isDestroyed = true
		logger.debug("destroyed")
		recordStore.destroy()
		modulesQuery.destroy()
	end
	self.destroy = destroy

	return self
end

-- Caching relies on this computed staying dependency-free: a Charm signal
-- read during new() would let it re-run and create a second store.
StorytellerStore.get = Charm.computed(function(): StorytellerStore
	--[[
		@deprecated v1.20.0 -- Scanning `game` by default is deprecated. Pass
		`roots` to `startDiscovery` instead. Storyteller 2.0 removes default
		`game` scanning.
	]]
	local defaultRoots: { Instance } = { game }
	return StorytellerStore.new(defaultRoots)
end)

return StorytellerStore
