local Charm = require("@pkg/Charm")
local Sift = require("@pkg/Sift")

local QUERY_STEP_COOLDOWN_SEC = 0.2

export type QueryOptions = {
	-- The root Instance that will have its descendants queried for matches.
	root: Instance?,

	-- Root Instances whose descendants will be queried for matches.
	roots: { Instance }?,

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

local function normalizeRoots(root: Instance?, roots: { Instance }?): { Instance }
	if roots then
		return table.clone(roots)
	elseif root then
		local single: { Instance } = { root }
		return single
	end
	return {}
end

local function isAncestorOf(ancestor: Instance, descendant: Instance): boolean
	if typeof(ancestor) == "Instance" and typeof(descendant) == "Instance" then
		return ancestor:IsAncestorOf(descendant)
	end

	local customCheck = ((ancestor :: unknown) :: {
		IsAncestorOf: ((self: Instance, other: Instance) -> boolean)?,
	}).IsAncestorOf
	if customCheck then
		return customCheck(ancestor, descendant)
	end

	return false
end

local function getScanRoots(roots: { Instance }): { Instance }
	local unique: { Instance } = {}
	local seenRoots: { [Instance]: true } = {}
	for _, root in roots do
		if not seenRoots[root] then
			seenRoots[root] = true
			table.insert(unique, root)
		end
	end

	local scanRoots: { Instance } = {}
	for _, candidate in unique do
		local isCoveredByAncestor = false
		for _, other in unique do
			if other ~= candidate and isAncestorOf(other, candidate) then
				isCoveredByAncestor = true
				break
			end
		end

		if not isCoveredByAncestor then
			table.insert(scanRoots, candidate)
		end
	end

	return scanRoots
end

local function query(options: QueryOptions): QueryResult
	local activeRoots = normalizeRoots(options.root, options.roots)
	local getRoots, setActiveRoots = Charm.signal<<{ Instance }>>(activeRoots)
	local getMatches, setMatches = Charm.signal<<{ Instance }>>({})

	local isDestroyed = false
	local isRunning = false
	local generation = 0

	local function queryDescendants(): { Instance }
		local matches: { Instance } = {}
		local seen: { [Instance]: true } = {}

		for _, root in getScanRoots(activeRoots) do
			if root:IsA(options.selector) and not seen[root] then
				local isMatch = if options.matcher then options.matcher(root) else true
				if isMatch then
					seen[root] = true
					table.insert(matches, root)
				end
			end

			for _, instance in root:QueryDescendants(options.selector) do
				if not seen[instance] then
					local isMatch = if options.matcher then options.matcher(instance) else true
					if isMatch then
						seen[instance] = true
						table.insert(matches, instance)
					end
				end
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
