local types = require("@root/types")

type StoryRenderer<T> = types.StoryRenderer<T>
type LoadedStory<T> = types.LoadedStory<T>
type StoryProps = types.StoryProps

-- Storybooks supply their own copy of React, so these types describe only the
-- parts of it that this renderer uses.
type ReactRoot = {
	render: (self: ReactRoot, element: unknown) -> (),
	unmount: (self: ReactRoot) -> (),
}

type ReactPackage = {
	createElement: (component: unknown, props: unknown?, ...unknown) -> unknown,
	Component: unknown?,
}

export type Packages = {
	React: ReactPackage,
	ReactRoblox: {
		createRoot: (container: Instance) -> ReactRoot,
	},
}

type ErrorInfo = {
	componentStack: string?,
}

type ErrorBoundaryProps = {
	resetToken: number,
	children: unknown,
}

type ErrorBoundaryState = {
	hasError: boolean,
	resetToken: number,
}

type ErrorBoundaryInstance = {
	props: ErrorBoundaryProps,
	state: ErrorBoundaryState,
	setState: (self: ErrorBoundaryInstance, partialState: ErrorBoundaryState) -> (),
}

type ErrorBoundaryClass = {
	init: (self: ErrorBoundaryInstance, props: ErrorBoundaryProps) -> (),
	getDerivedStateFromProps: (
		nextProps: ErrorBoundaryProps,
		prevState: ErrorBoundaryState
	) -> ErrorBoundaryState?,
	getDerivedStateFromError: (err: unknown) -> ErrorBoundaryState,
	componentDidCatch: (self: ErrorBoundaryInstance, err: unknown, info: ErrorInfo?) -> (),
	render: (self: ErrorBoundaryInstance) -> unknown,
}

local function formatReactError(err: unknown, info: ErrorInfo?): string
	local formatted: string
	if typeof(err) == "table" then
		local errTable = err :: {
			message: unknown,
			stack: unknown,
		}
		local message = if typeof(errTable.message) == "string" and errTable.message ~= ""
			then errTable.message
			else nil
		local stack = if typeof(errTable.stack) == "string" and errTable.stack ~= "" then errTable.stack else nil

		if message and stack then
			formatted = if stack:find(message, 1, true) then stack else `{message}\n{stack}`
		elseif message then
			formatted = message
		elseif stack then
			formatted = stack
		else
			formatted = tostring(err)
		end
	elseif err ~= nil then
		formatted = tostring(err)
	else
		formatted = "Unknown error"
	end

	local componentStack = if info
			and typeof(info.componentStack) == "string"
			and info.componentStack ~= ""
		then info.componentStack
		else nil

	if componentStack then
		local trimmedComponentStack = componentStack:gsub("^\n+", "")
		if trimmedComponentStack ~= "" then
			local trimmedFormatted = formatted:gsub("\n+$", "")
			return `{trimmedFormatted}\n{trimmedComponentStack}`
		end
	end

	return formatted
end

local function createErrorBoundary(
	React: ReactPackage,
	onError: (message: string) -> (),
	getResetToken: () -> number
): unknown
	if typeof(React.Component) ~= "table" then
		return nil
	end

	local extend = (React.Component :: { extend: unknown }).extend
	if typeof(extend) ~= "function" then
		return nil
	end

	local extendComponent = extend :: (self: unknown, name: string) -> unknown
	local StoryErrorBoundary = extendComponent(React.Component, "StoryErrorBoundary") :: ErrorBoundaryClass

	StoryErrorBoundary.init = function(self: ErrorBoundaryInstance, props: ErrorBoundaryProps)
		self:setState({
			hasError = false,
			resetToken = props.resetToken,
		})
	end

	StoryErrorBoundary.getDerivedStateFromProps = function(
		nextProps: ErrorBoundaryProps,
		prevState: ErrorBoundaryState
	): ErrorBoundaryState?
		if nextProps.resetToken ~= prevState.resetToken then
			return {
				hasError = false,
				resetToken = nextProps.resetToken,
			}
		end
		return nil
	end

	StoryErrorBoundary.getDerivedStateFromError = function(_err: unknown): ErrorBoundaryState
		-- Record the active render's resetToken here so React's error-recovery
		-- re-render does not compare the new resetToken against the last
		-- committed state and clear hasError before the fallback renders.
		return {
			hasError = true,
			resetToken = getResetToken(),
		}
	end

	StoryErrorBoundary.componentDidCatch = function(_self: ErrorBoundaryInstance, err: unknown, info: ErrorInfo?)
		onError(formatReactError(err, info))
	end

	StoryErrorBoundary.render = function(self: ErrorBoundaryInstance): unknown
		if self.state.hasError then
			return nil
		end
		return self.props.children
	end

	return StoryErrorBoundary
end

local function isReactElement(maybeElement: unknown): boolean
	if typeof(maybeElement) == "table" then
		local element = maybeElement :: { [string]: unknown }
		return element["$$typeof"] ~= nil and element.props ~= nil and element.type ~= nil
	end
	return false
end

local function createReactRenderer<T>(packages: Packages, onError: ((message: string) -> ())?): StoryRenderer<T>
	local React = packages.React
	local ReactRoblox = packages.ReactRoblox

	local root: ReactRoot?
	local currentStory: LoadedStory<unknown>?
	local renderCount = 0

	-- Built once per renderer so updates reuse the same boundary instance
	-- and keep the story's component state intact across control changes.
	local errorBoundary = if onError
		then createErrorBoundary(React, onError, function()
			return renderCount
		end)
		else nil

	local function reactRender(story: types.LoadedStory<unknown>, props: StoryProps)
		local mapStory = if story.storybook then story.storybook.mapStory else nil

		local element: unknown
		if isReactElement(story.story) then
			element = story.story
		else
			element = React.createElement(story.story, props)
		end

		if mapStory then
			element = React.createElement(mapStory(story.story), props, element)
		end

		if errorBoundary then
			renderCount += 1
			element = React.createElement(errorBoundary, {
				resetToken = renderCount,
			}, element)
		end

		currentStory = story
		if root then
			root:render(element)
		end
	end

	local function mount(container: Instance, story: LoadedStory<T>, props: StoryProps)
		local mapDefinition = if story.storybook then story.storybook.mapDefinition else nil

		if mapDefinition then
			story = mapDefinition(story) :: LoadedStory<T>
		end

		root = ReactRoblox.createRoot(container)
		reactRender(story, props)
	end

	local function update(props: StoryProps)
		if currentStory then
			reactRender(currentStory, props)
		end
	end

	local function unmount()
		if root then
			root:unmount()
		end
	end

	return {
		mount = mount,
		update = update,
		unmount = unmount,
	}
end

return createReactRenderer
