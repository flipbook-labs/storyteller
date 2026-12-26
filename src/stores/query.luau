local Charm = require("@pkg/Charm")
local Sift = require("@pkg/Sift")

local getScanRoots = require("@root/stores/getScanRoots")

local QUERY_STEP_COOLDOWN_SEC = 0.2

export type QueryOptions = {
	-- Root Instances whose subtrees (including each root itself) are queried for matches.
	roots: { Instance },

	-- Selector pattern that will be used to query for matches.
	-- Read more: https://create.roblox.com/docs/reference/engine/classes/Instance#QueryDescendants
	selector: string,

	-- This function is used for crafting specialized queries that the engine's
	-- selector pattern can't satisfy.
	matcher: ((instance: Instance) -> boolean)?,
}

export type QueryResult = {
	-- Returns a snapshot of the current matched Instances
	get: () -> { Instance },

	getRoots: () -> { Instance },
	setRoots: (roots: { Instance }) -> (),

	-- Destroys the query, disconnecting open connections and cleaning itself up.
	destroy: () -> (),

	start: () -> (),
	stop: () -> (),
}

local function query(options: QueryOptions): QueryResult
	local activeRoots = table.clone(options.roots)
	local getRoots, setActiveRoots = Charm.signal<<{ Instance }>>(activeRoots)
	local getMatches, setMatches = Charm.signal<<{ Instance }>>({})

	local isDestroyed = false
	local isRunning = false
	local generation = 0

	local function queryDescendants(): { Instance }
		local matches: { Instance } = {}
		local seen: { [Instance]: true } = {}

		local function addMatch(instance: Instance)
			if seen[instance] then
				return
			end
			if options.matcher and not options.matcher(instance) then
				return
			end
			seen[instance] = true
			table.insert(matches, instance)
		end

		for _, root in getScanRoots(activeRoots) do
			if root:IsA(options.selector) then
				addMatch(root)
			end

			for _, instance in root:QueryDescendants(options.selector) do
				addMatch(instance)
			end
		end

		return matches
	end

	local function setRoots(nextRoots: { Instance })
		if isDestroyed then
			return
		end
		if Sift.Array.equals(activeRoots, nextRoots) then
			return
		end

		activeRoots = table.clone(nextRoots)
		setActiveRoots(activeRoots)

		if isRunning then
			setMatches(queryDescendants())
		end
	end

	local function start()
		if isDestroyed or isRunning then
			return
		end
		isRunning = true
		generation += 1
		local activeGeneration = generation

		local function stepAsync()
			if isDestroyed or not isRunning or activeGeneration ~= generation then
				return
			end

			-- Membership can stay unchanged while names change their classification.
			setMatches(queryDescendants())
			task.delay(QUERY_STEP_COOLDOWN_SEC, stepAsync)
		end

		task.spawn(stepAsync)
	end

	local function stop()
		if isDestroyed or not isRunning then
			return
		end
		isRunning = false
	end

	local function destroy()
		stop()
		isDestroyed = true
	end

	return {
		get = getMatches,
		getRoots = getRoots,
		setRoots = setRoots,
		destroy = destroy,

		start = start,
		stop = stop,
	}
end

return query
