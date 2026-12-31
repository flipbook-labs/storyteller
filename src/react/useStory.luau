local types = require("@root/types")
local useStories = require("@root/react/useStories")

--[=[
	This hook triggers a rerender when the Story module or any of its required
	modules change. For example, updating the `story` property or updating a
	React component’s source will trigger useStory to rerender with the new
	content.

	:::info
	In the future version hooks may be migrated to a new package to remove the React dependency from Storyteller.
	:::

	Usage:

	```lua
	local React = require("@pkg/React")
	local Storyteller = require("@pkg/Storyteller")

	local useEffect = React.useEffect
	local useRef = React.useRef
	local e = React.createElement

	local function StoryView(props: {
		storyModule: ModuleScript,
		storybook: Storyteller.LoadedStorybook,
		storyId: string?,
	})
		local ref = useRef<<Frame?>>(nil)

		local story = Storyteller.useStory(props.storyModule, props.storybook, props.storyId)

		useEffect(function()
			local mounted
			if story and ref.current then
				mounted = Storyteller.mountStory(ref.current, story)
			end

			return function()
				if mounted then
					mounted.unmount()
				end
			end
		end, { story })

		return e("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ref = ref,
		})
	end

	return StoryView
	```

	@deprecated v1.20.0 -- Use `requestStoryModule` and `getStoryModuleRecord` with `ReactCharm.useSignalState` instead.
	@tag React
	@tag Story
	@within Storyteller
]=]
@deprecated
local function useStory(
	module: ModuleScript,
	storybook: types.LoadedStorybook,
	storyId: string?
): (types.LoadedStory<unknown>?, string?)
	local stories, err = useStories(module, storybook)
	if not stories then
		return nil, err
	end

	if storyId then
		for _, story in stories do
			if story.id == storyId then
				return story, err
			end
		end
		return nil, `Story "{storyId}" was not found in {module:GetFullName()}`
	end

	return stories[1], err
end

return useStory
