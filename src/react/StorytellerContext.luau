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

	-- react-lua types `createElement` against `ReactProviderType<any>`, which
	-- Luau's new solver rejects for typed providers because generics are invariant.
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
