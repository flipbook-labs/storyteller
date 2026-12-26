local Sift = require("@pkg/Sift")

local ControlTypes = require("@root/controls/ControlTypes")
local types = require("@root/types")

type InputStoryControlValue = ControlTypes.InputStoryControlValue
type LoadedStory<T> = types.LoadedStory<T>
type StoryControls = types.StoryControls
type StoryProps = types.StoryProps
type StoryRenderer<T> = types.StoryRenderer<T>

-- Storybooks supply their own copy of Fusion, so these types describe only the
-- parts of it that this renderer uses. Fusion v3 creates values on a scope,
-- while earlier versions create them straight from the package.
type FusionValue = {
	set: (self: FusionValue, value: unknown) -> (),
}

type FusionScope = {
	Value: (self: FusionScope, initialValue: unknown) -> FusionValue,
	doCleanup: (self: FusionScope) -> (),
}

export type Packages = {
	Fusion: {
		scoped: ((self: unknown) -> FusionScope)?,
		Value: (initialValue: unknown) -> FusionValue,
	},
}

type FusionValues = { [string]: FusionValue }

local function createFusionRenderer(packages: Packages): StoryRenderer<Instance>
	local Fusion = packages.Fusion

	local handle: Instance?
	local scope: FusionScope?
	local prevProps: StoryProps?

	local function transformProps(props: StoryProps)
		local transformed = table.clone(props)

		-- Fusion 0.2 attaches a strict `__index` metatable that throws on missing
		-- keys, so probing for Fusion v3's `scoped` must bypass `__index`.
		local scoped =
			rawget((Fusion :: unknown) :: { [string]: unknown }, "scoped") :: ((self: unknown) -> FusionScope)?
		if not scope and scoped then
			-- Fusion V3
			scope = scoped(Fusion)
		end

		local prevControls: FusionValues? = if prevProps then prevProps.controls :: FusionValues? else nil

		transformed.controls = Sift.Dictionary.map(
			props.controls :: StoryControls,
			function(arg: InputStoryControlValue, key: string): (FusionValue?, string?)
				local prevControl = if prevControls then prevControls[key] else nil

				if prevControl ~= nil then
					return prevControl, key
				else
					return if scope then scope:Value(arg) else Fusion.Value(arg), key
				end
			end
		)

		return transformed
	end

	local function mount(container: Instance, story: LoadedStory<Instance>, props: StoryProps)
		props = transformProps(props)
		prevProps = props

		local mapDefinition = if story.storybook then story.storybook.mapDefinition else nil

		if mapDefinition then
			story = mapDefinition(story) :: LoadedStory<Instance>
		end

		local mapStory = if story.storybook then story.storybook.mapStory else nil

		if mapStory then
			handle = mapStory(story.story)(props) :: Instance?
		elseif typeof(story.story) == "Instance" then
			handle = story.story
		elseif typeof(story.story) == "function" then
			handle = story.story(props)
		end

		if handle then
			handle.Parent = container
		end
	end

	local function unmount()
		if handle then
			handle:Destroy()
		end
		if scope then
			scope:doCleanup()
		end
	end

	local function update(props: StoryProps)
		-- Fusion needs to retain its Instance identity. Instead of remounting,
		-- we leave `handle` alone and mutate the controls with the newly
		-- updated values
		if prevProps then
			local prevControls = prevProps.controls :: FusionValues

			for key, value in props.controls :: StoryControls do
				local prevControl = prevControls[key]

				if prevControl ~= nil then
					prevControl:set(value)
				end
			end
		end
	end

	return {
		mount = mount,
		unmount = unmount,
		update = update,
	}
end

return createFusionRenderer
