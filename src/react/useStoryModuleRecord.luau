local ReactCharm = require("@pkg/ReactCharm")

local types = require("@root/types")
local useStorytellerStore = require("@root/react/useStorytellerStore")

local useSignalState = ReactCharm.useSignalState

type StoryModuleRecord = types.StoryModuleRecord
type StoryRequest = types.StoryRequest

--[=[
	Reads the record of a Story module from the nearest `StorytellerProvider`
	store, or the shared runtime when rendered outside a provider.

	@tag React
	@tag Story
	@within Storyteller
]=]
local function useStoryModuleRecord(request: StoryRequest): StoryModuleRecord?
	local storytellerStore = useStorytellerStore()

	return useSignalState(
		function()
			return storytellerStore.getStoryModuleRecord(request)
		end,
		{
			storytellerStore,
			request.storyModule,
			if request.storybook then request.storybook.source else nil,
		} :: { unknown }
	)
end

return useStoryModuleRecord
