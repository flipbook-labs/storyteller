local React = require("@pkg/React")

local StorytellerStore = require("@root/stores/StorytellerStore")

local useContext = React.useContext
local useEffect = React.useEffect
local useMemo = React.useMemo

export type StorytellerContext = {
	store: StorytellerStore.StorytellerStore,
}

export type StorytellerProviderProps = {
	store: StorytellerStore.StorytellerStore?,
	children: React.ReactNode,
}

local StorytellerContext = React.createContext<<StorytellerContext?>>(nil)
StorytellerContext.displayName = "StorytellerContext"

--[=[
	Starts Storyteller discovery for a React tree.

	@deprecated v2.0.0 Use `Storyteller.startDiscovery` and `Storyteller.setDiscoveryRoots` instead.
	@tag React
	@within Storyteller
]=]
@deprecated
local function StorytellerProvider(storytellerProviderProps: StorytellerProviderProps)
	local store = storytellerProviderProps.store or StorytellerStore.get()

	local context = useMemo(function(): StorytellerContext
		return {
			store = store,
		}
	end, { store })

	useEffect(function()
		return store.acquire()
	end, { store })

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
