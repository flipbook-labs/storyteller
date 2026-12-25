local React = require("@pkg/React")

local StorytellerStore = require("@root/stores/StorytellerStore")

local useContext = React.useContext
local useEffect = React.useEffect
local useMemo = React.useMemo
local useRef = React.useRef

export type StorytellerContext = {
	store: StorytellerStore.StorytellerStore,
}

export type StorytellerProviderProps = {
	store: StorytellerStore.StorytellerStore?,
	roots: { Instance }?,
	children: React.ReactNode,
}

local StorytellerContext = React.createContext<<StorytellerContext?>>(nil)
StorytellerContext.displayName = "StorytellerContext"

local function StorytellerProvider(storytellerProviderProps: StorytellerProviderProps)
	local hasScopedRoots = storytellerProviderProps.store == nil and storytellerProviderProps.roots ~= nil
	local latestRootsRef = useRef(storytellerProviderProps.roots)
	latestRootsRef.current = storytellerProviderProps.roots

	local ownedStore = useMemo(function(): StorytellerStore.StorytellerStore?
		if not hasScopedRoots then
			return nil
		end
		return StorytellerStore.new(latestRootsRef.current or {})
	end, { hasScopedRoots })

	local store = storytellerProviderProps.store or ownedStore or StorytellerStore.get()

	local context = useMemo(function(): StorytellerContext
		return {
			store = store,
		}
	end, { store })

	useEffect(function()
		if ownedStore and storytellerProviderProps.roots then
			ownedStore.setRoots(storytellerProviderProps.roots)
		end
	end, { ownedStore, storytellerProviderProps.roots } :: { unknown })

	useEffect(function()
		if not ownedStore then
			return
		end
		return function()
			ownedStore.destroy()
		end
	end, { ownedStore })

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
