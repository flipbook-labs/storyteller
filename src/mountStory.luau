local Sift = require("@pkg/Sift")

local createRendererForStory = require("@root/createRendererForStory")
local hydrateControls = require("@root/controls/hydrateControls")
local logger = require("@root/logger")
local types = require("@root/types")

type LoadedStory<T> = types.LoadedStory<T>
type StoryControls = types.StoryControls
type StoryControlsSchema = types.StoryControlsSchema
type StoryProps = types.StoryProps
type ReservedStoryProps = types.ReservedStoryProps
type ExtraStoryProps = types.ExtraStoryProps
type StoryRenderer<T> = types.StoryRenderer<T>
type MountStoryOptions = types.MountStoryOptions
type MountedStory = types.MountedStory

--[=[
	Mounts a Story into an [Instance].

	After discovering, validating, and loading Story modules, mounting a Story
	renders it into a container and returns a `MountedStory` handle for updating
	and unmounting it. Pass initial `controls` and `extraProps` in `options` so
	the first frame renders with them directly. Pass `onError` in `options` to
	receive errors caught asynchronously by a renderer, such as React
	render-phase errors inside the story's root. Synchronous errors from
	`mountStory` and `update` still throw normally. Each call to `update`
	supplies the next `controls` and `extraProps`.

	**Usage:**

	```lua
	local Storyteller = require("@pkg/Storyteller")

	-- At least one `.storybook` module must be present
	local storybookModules = Storyteller.findStorybookModules(game)
	assert(#storybookModules > 0, "no Storybook modules found")

	local storybook
	pcall(function()
		storybook = Storyteller.loadStorybookModule(storybookModules[1])
	end)

	if storybook then
		-- At least one `.story` module must be a descendant of the Instances in
		-- a Storybook's `storyRoots` array
		local storyModules = Storyteller.findStoryModules(storybook)
		assert(#storyModules > 0, "no Story modules found")

		local stories
		pcall(function()
			stories = Storyteller.loadStories(storyModules[1], storybook)
		end)

		if stories and stories[1] then
			-- Finally, mount the story into a container of your choosing
			local mounted = Storyteller.mountStory(container, stories[1])

			print(container:GetChildren())

			mounted.unmount()

			print(container:GetChildren())
		end
	end
	```

	@tag Rendering
	@within Storyteller
]=]
local function mountStory<T>(container: Instance, story: LoadedStory<T>, options: MountStoryOptions?): MountedStory
	local onError = if options then options.onError else nil
	local renderer: StoryRenderer<T> = if onError
		then createRendererForStory(story, onError)
		else createRendererForStory(story)

	local prevProps: StoryProps?

	local function createStoryProps(controls: StoryControls?, extraProps: ExtraStoryProps?): StoryProps
		local hydratedControls = if story.controls
			then hydrateControls(story.controls, if controls then controls else {})
			else {}

		local reservedStoryProps: ReservedStoryProps = {
			container = container,
			story = story,
			controls = hydratedControls,
		}

		local props = Sift.Dictionary.join({
			--[[
				@deprecated v1.20.0 -- Use `colorMode`, which hosts supply as an extra prop.
				Stories that still read `theme` get this fixed value when the host
				does not supply one. `colorMode` has no placeholder, so a story can
				tell when the host leaves it unset.
			]]
			theme = "Dark",
		}, extraProps, story.props, reservedStoryProps) :: StoryProps

		if renderer.transformProps then
			props = renderer.transformProps(props, prevProps)
		end

		return props
	end

	local function renderOnce(controls: StoryControls?, extraProps: ExtraStoryProps?)
		local props = createStoryProps(controls, extraProps)

		if not renderer.shouldUpdate or renderer.shouldUpdate(props, prevProps) then
			renderer.mount(container, story, props)
		end

		prevProps = props
	end

	local function update(controls: StoryControls?, extraProps: ExtraStoryProps?)
		if renderer.update then
			local props = createStoryProps(controls, extraProps)
			renderer.update(props, prevProps)
			prevProps = props
		else
			renderOnce(controls, extraProps)
		end
	end

	local function unmount()
		local rendererUnmount = renderer.unmount
		if rendererUnmount then
			--[[
				A renderer's `unmount` runs the Story's teardown, such as
				unmounting a React root, and that can throw. A React root throws
				if a host swaps or reloads the Story while the root's previous
				render is still in progress.

				Catching the error and logging a warning keeps teardown failures
				from propagating out of a host's cleanup path. Clearing the
				container afterward ensures the old Story's instances do not
				stay next to the next Story's.
			]]
			local errMessage: string?
			local success = xpcall(function()
				rendererUnmount()
			end, function(err: unknown)
				errMessage = debug.traceback(tostring(err), 2)
			end)
			if not success then
				logger.warn("failed to unmount story", errMessage)
			end
		end
		container:ClearAllChildren()
	end

	renderOnce(if options then options.controls else nil, if options then options.extraProps else nil)

	return {
		update = update,
		unmount = unmount,
	}
end

return mountStory
