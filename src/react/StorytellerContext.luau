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

	@deprecated v1.20.0 -- Use `Storyteller.startDiscovery` and `Storyteller.setDiscoveryRoots` instead.
	@tag React
	@within Storyteller
]=]
@deprecated
local function StorytellerProvider(storytellerProviderProps: StorytellerProviderProps): React.ReactNode
	local store = storytellerProviderProps.store or StorytellerStore.get()

	local context = useMemo(function(): StorytellerContext
		return {
			store = store,
		}
	end, { store } :: { unknown })

	useEffect(function()
		return store.acquire()
	end, { store } :: { unknown })

	--[[
		`React.createElement` expects `ReactProviderType<any>`, which rejects
		typed providers under Luau's new solver because their table fields are
		invariant. Casting `Provider` to a two-argument function component keeps
		`{ value = context }` type-checked. The final cast widens the returned
		`ReactElement` to `React.ReactNode`.
	]]
	local provider = (StorytellerContext.Provider :: unknown) :: (
		props: { value: StorytellerContext },
		context: unknown
	) -> React.ReactNode

	return (
		React.createElement(provider, {
			value = context,
		}, storytellerProviderProps.children) :: unknown
	) :: React.ReactNode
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
