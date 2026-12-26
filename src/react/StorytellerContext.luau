local React = require("@pkg/React")

local StorytellerStore = require("@root/stores/StorytellerStore")

local useContext = React.useContext
local useEffect = React.useEffect
local useMemo = React.useMemo

local DEFAULT_ROOTS: { Instance } = { game }

export type StorytellerContext = {
	store: StorytellerStore.StorytellerStore,
}

export type StorytellerProviderProps = {
	store: StorytellerStore.StorytellerStore?,
	-- @deprecated v2.0.0 Omitting `roots` falls back to scanning all of `game`,
	-- which is deprecated and will be removed in Storyteller 2.0.
	roots: (Instance | { Instance })?,
	children: React.ReactNode,
}

local StorytellerContext = React.createContext<<StorytellerContext?>>(nil)
StorytellerContext.displayName = "StorytellerContext"

--[=[
	Starts Storyteller discovery for the React tree and top-level getters.

	Pass `roots` (an `Instance` or array of `Instance`s) to scope discovery to
	specific DataModel containers. Omitting `roots` falls back to scanning all
	of `game`, which is deprecated and will be removed in Storyteller 2.0.

	@tag React
	@within Storyteller
]=]
local function StorytellerProvider(storytellerProviderProps: StorytellerProviderProps)
	local store = storytellerProviderProps.store or StorytellerStore.get()
	local hasScopedRoots = storytellerProviderProps.store == nil and storytellerProviderProps.roots ~= nil

	local context = useMemo(function(): StorytellerContext
		return {
			store = store,
		}
	end, { store })

	-- Apply `roots` before `acquire()` starts discovery so mounting a scoped
	-- provider never triggers an initial `game` scan.
	useEffect(function()
		if hasScopedRoots and storytellerProviderProps.roots ~= nil then
			store.setRoots(storytellerProviderProps.roots)
		end
	end, { store, hasScopedRoots, storytellerProviderProps.roots } :: { unknown })

	useEffect(function()
		return store.acquire()
	end, { store })

	-- Runs after `acquire()` cleanup on unmount so restoring `DEFAULT_ROOTS`
	-- happens while the store is stopped rather than scanning `game`.
	useEffect(function()
		if not hasScopedRoots then
			return
		end

		return function()
			store.setRoots(DEFAULT_ROOTS)
		end
	end, { store, hasScopedRoots } :: { unknown })

	return React.createElement(StorytellerContext.Provider, {
		value = context,
	}, storytellerProviderProps.children)
end

local function useStorytellerContext(): StorytellerContext
	local context = useContext(StorytellerContext)
	if context then
		return context
	end
	return {
		store = StorytellerStore.get(),
	}
end

return {
	StorytellerProvider = StorytellerProvider,
	useStorytellerContext = useStorytellerContext,
}
