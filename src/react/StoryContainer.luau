local React = require("@pkg/React")

local mountStory = require("@root/mountStory")
local types = require("@root/types")
local usePrevious = require("@root/react/usePrevious")

local useCallback = React.useCallback
local useEffect = React.useEffect
local useRef = React.useRef

type LoadedStory<T> = types.LoadedStory<T>
type MountedStory = types.MountedStory
type StoryControls = types.StoryControls
type ExtraStoryProps = types.ExtraStoryProps

--[=[
	Renders a Story inside a React `Frame` and manages its mount, update, and
	unmount lifecycle.

	@deprecated v1.20.0 -- Use `mountStory` instead.
	@tag React
	@within Storyteller
]=]
@deprecated
local function StoryContainer(props: {
	story: LoadedStory<unknown>,
	controls: StoryControls?,
	extraProps: ExtraStoryProps?,
	onError: ((message: string) -> ())?,
}): React.ReactNode
	local ref = useRef<<Frame?>>(nil)
	local mounted = useRef<<MountedStory?>>(nil)
	local onErrorRef = useRef<<((message: string) -> ())?>>(props.onError)
	onErrorRef.current = props.onError
	local prevStory = usePrevious(props.story)
	local prevExtraProps = usePrevious(props.extraProps)
	local prevControls = usePrevious(props.controls)

	local handleError = useCallback(function(message: string)
		if onErrorRef.current then
			onErrorRef.current(message)
		end
	end, {})

	local mount = useCallback(
		function()
			if mounted.current then
				return
			end

			local container = ref.current
			if not container then
				return
			end

			local errMessage: string?
			local success = xpcall(function()
				mounted.current = mountStory(container, props.story, {
					controls = props.controls,
					extraProps = props.extraProps,
					onError = handleError,
				})
			end, function(err: unknown)
				errMessage = debug.traceback(tostring(err), 2)
			end)

			if not success and props.onError then
				props.onError(errMessage or "Unknown error")
			end
		end,
		{
			props.story,
			props.controls,
			props.extraProps,
			props.onError,
			handleError,
		} :: { unknown }
	)

	local update = useCallback(function()
		local currentMounted = mounted.current
		if not currentMounted then
			return
		end

		local errMessage: string?
		local success = xpcall(function()
			currentMounted.update(props.controls, props.extraProps)
		end, function(err: unknown)
			errMessage = debug.traceback(tostring(err), 2)
		end)

		if not success and props.onError then
			props.onError(errMessage or "Unknown error")
		end
	end, { props.controls, props.extraProps, props.onError } :: { unknown })

	local unmount = useCallback(function()
		if not mounted.current then
			return
		end

		local previousMounted = mounted.current
		mounted.current = nil

		previousMounted.unmount()
	end, {})

	-- Main mounting and unmounting logic
	useEffect(
		function()
			local isFirstRender = prevStory == nil
			local didStoryChange = prevStory and props.story ~= prevStory

			if isFirstRender and ref.current then
				mount()
				return
			end

			if didStoryChange then
				unmount()

				if ref.current and props.story then
					mount()
				end
			end
		end,
		{
			mount,
			unmount,
			props.story,
			prevStory,
		} :: { unknown }
	)

	-- Unmount when the StoryContainer does
	useEffect(function()
		return unmount
	end, {})

	-- Update when extraProps change
	useEffect(
		function()
			local didStoryChange = prevStory and props.story == prevStory
			local didControlsChange = prevControls and props.controls ~= prevControls
			local didExtraPropsChange = prevExtraProps and props.extraProps ~= prevExtraProps

			if mounted.current and (didStoryChange or didControlsChange or didExtraPropsChange) then
				update()
			end
		end,
		{
			update,
			props.story,
			prevStory,
			props.extraProps,
			prevExtraProps,
			props.onError,
		} :: { unknown }
	)

	-- `React.createElement` returns a `ReactElement` whose concrete props table
	-- does not widen to `React.ReactNode`'s broader props field under Luau's
	-- new solver, so we narrow through `unknown` to return a `React.ReactNode`.
	return (
		React.createElement("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ref = ref,
		}) :: unknown
	) :: React.ReactNode
end

return StoryContainer
