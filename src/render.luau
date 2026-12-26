local mountStory = require("@root/mountStory")
local types = require("@root/types")

type LoadedStory<T> = types.LoadedStory<T>
type ExtraStoryProps = types.ExtraStoryProps
type MountedStory = types.MountedStory

--[=[
	Mounts a Story into an [Instance]. Pass `initialExtraProps` as
	`{ extraProps = initialExtraProps }` when migrating to `mountStory`.

	@tag Rendering
	@within Storyteller
	@deprecated v1.20.0 -- Use `mountStory` instead.
]=]
@deprecated
local function render<T>(container: Instance, story: LoadedStory<T>, initialExtraProps: ExtraStoryProps?): MountedStory
	return mountStory(container, story, if initialExtraProps then { extraProps = initialExtraProps } else nil)
end

return render
