local JestGlobals = require("@pkg/JestGlobals")
local React = require("@pkg/React")
local ReactRoblox = require("@pkg/ReactRoblox")

local ControlTypes = require("@root/controls/ControlTypes")
local createStory = require("@root/test-utils/createStory")
local mountStory = require("@root/mountStory")
local types = require("@root/types")

local beforeEach = JestGlobals.beforeEach
local describe = JestGlobals.describe
local expect = JestGlobals.expect
local jest = JestGlobals.jest
local test = JestGlobals.test

local act = ReactRoblox.act

type StoryControlsSchema = ControlTypes.StoryControlsSchema
type StoryControls = ControlTypes.StoryControls
type LoadedStory<T> = types.LoadedStory<T>
type StoryProps = types.StoryProps

local function createReactStory(element)
	return createStory({
		story = element,
		packages = {
			React = React,
			ReactRoblox = ReactRoblox,
		},
	})
end

local function ButtonStory(props: {
	controls: {
		isDisabled: boolean?,
	},
}): React.ReactNode
	return (
		React.createElement("TextButton", {
			Text = if props.controls.isDisabled then "Disabled" else "Enabled",
		}) :: unknown
	) :: React.ReactNode
end

local ButtonStoryClassComponent = (
	React.Component :: { extend: (self: unknown, name: string) -> { [string]: unknown } }
):extend("ButtonStoryClassComponent")

function ButtonStoryClassComponent:render(): React.ReactNode
	local selfProps = self.props :: { controls: { isDisabled: boolean? } }
	return (
		React.createElement("TextButton", {
			Text = if selfProps.controls.isDisabled then "Disabled" else "Enabled",
		}) :: unknown
	) :: React.ReactNode
end

local container: Folder

beforeEach(function()
	container = Instance.new("Folder")
end)

test("render a functional componnet", function()
	local story = createReactStory(ButtonStory)
	mountStory(container, story)

	act(function()
		task.wait()
	end)

	local element = container:GetChildren()[1]

	assert(element, "no element found")
	expect(typeof(element)).toBe("Instance")
	assert(element:IsA("TextButton"), "not a TextButton")
	expect(element.Text).toBe("Enabled")
end)

test("render a class component", function()
	mountStory(container, createReactStory(ButtonStoryClassComponent))

	act(function()
		task.wait()
	end)

	local element = container:GetChildren()[1]

	assert(element, "no element found")
	expect(typeof(element)).toBe("Instance")
	assert(element:IsA("TextButton"), "not a TextButton")
	expect(element.Text).toBe("Enabled")
end)

test("render an element", function()
	local story = createReactStory(React.createElement(ButtonStory, {
		controls = {
			isDisabled = true,
		},
	}))

	mountStory(container, story)

	act(function()
		task.wait()
	end)

	local button = container:FindFirstChildWhichIsA("TextButton")
	assert(button, "no TextButton found")
	expect(button.Text).toBe("Disabled")
end)

test("pass controls as props", function()
	local story = createReactStory(ButtonStory)

	story.controls = {
		isDisabled = true,
	} :: StoryControlsSchema

	mountStory(container, story)

	act(function()
		task.wait()
	end)

	local button = container:FindFirstChildWhichIsA("TextButton")
	assert(button, "no TextButton found")
	expect(button.Text).toBe("Disabled")
end)

test("update the component on arg changes", function()
	local story = createReactStory(ButtonStory)

	story.controls = {
		isDisabled = true,
	} :: StoryControlsSchema

	local lifecycle = mountStory(container, story)

	act(function()
		task.wait()
	end)

	local button = container:FindFirstChildWhichIsA("TextButton")
	assert(button, "no TextButton found")
	expect(button.Text).toBe("Disabled")

	local controls: StoryControls = {
		isDisabled = false,
	}
	lifecycle.update(controls)

	act(function()
		task.wait()
	end)

	expect(button.Text).toBe("Enabled")
end)

test("renders primitives", function()
	local story = createReactStory(React.createElement("TextLabel", {
		Text = "Hello, World",
	}))

	mountStory(container, story)

	act(function()
		task.wait()
	end)

	local label = container:FindFirstChildWhichIsA("TextLabel")
	assert(label, "no TextLabel found")
	expect(label.Text).toBe("Hello, World")
end)

test("lifecycle", function()
	expect(#container:GetChildren()).toBe(0)

	local story = createReactStory(ButtonStory)

	story.controls = {
		isDisabled = false,
	} :: StoryControlsSchema

	local lifecycle = mountStory(container, story)

	act(function()
		task.wait()
	end)

	expect(#container:GetChildren()).toBe(1)

	local element = container:FindFirstChildWhichIsA("TextButton")
	assert(element, "no TextButton found")
	expect(element.Text).toBe("Enabled")

	local controls: StoryControls = {
		isDisabled = true,
	}
	lifecycle.update(controls)

	act(function()
		task.wait()
	end)

	expect(#container:GetChildren()).toBe(1)

	local prevElement = element
	element = container:FindFirstChildWhichIsA("TextButton")
	assert(element, "no TextButton found")
	expect(element).toBe(prevElement)
	expect(element.Text).toBe("Disabled")

	lifecycle.unmount()

	act(function()
		task.wait()
	end)

	expect(#container:GetChildren()).toBe(0)
end)

test("unmounting runs effect cleanups", function()
	local cleanedUp = false

	local function StoryWithEffect()
		React.useEffect(function()
			return function()
				cleanedUp = true
			end
		end, {})

		return React.createElement("TextLabel", {
			Text = "Effectful",
		})
	end

	local lifecycle = mountStory(container, createReactStory(StoryWithEffect))

	act(function()
		task.wait()
	end)

	expect(cleanedUp).toBe(false)

	lifecycle.unmount()

	act(function()
		task.wait()
	end)

	-- Stories rely on their effect cleanups running when the story is
	-- closed, so unmounting must go through React rather than only
	-- clearing the container
	expect(cleanedUp).toBe(true)
end)

describe("middleware", function()
	test("supply context provider to all stories", function()
		local ThemeContext = React.createContext(nil)

		local function StoryThatNeedsContext()
			local theme = React.useContext(ThemeContext)

			return React.createElement("TextLabel", {
				Text = if theme == "Dark" then "Dark" else "Light",
			})
		end

		local story = createReactStory(StoryThatNeedsContext)

		story.storybook.mapStory = function(element)
			local component = element :: React.FC<StoryProps?>
			return function(props)
				local child = (React.createElement(component, props) :: unknown) :: React.ReactNode
				return React.createElement(ThemeContext.Provider, {
					value = "Dark",
				}, child)
			end
		end

		mountStory(container, story)

		act(function()
			task.wait()
		end)

		local element = container:FindFirstChildWhichIsA("TextLabel")
		assert(element, "no TextLabel found")
		expect(element.Text).toBe("Dark")
	end)

	test("mapStory continues to wrap the story on updates", function()
		local ThemeContext = React.createContext(nil)

		local function StoryThatNeedsContext(props: {
			controls: {
				isDisabled: boolean?,
			},
		})
			local theme = React.useContext(ThemeContext)
			local state = if props.controls.isDisabled then "Disabled" else "Enabled"

			return React.createElement("TextLabel", {
				Text = `{theme} {state}`,
			})
		end

		local story = createReactStory(StoryThatNeedsContext)

		story.controls = {
			isDisabled = false,
		} :: StoryControlsSchema

		story.storybook.mapStory = function(element)
			local component = element :: React.FC<StoryProps?>
			return function(props)
				local child = (React.createElement(component, props) :: unknown) :: React.ReactNode
				return React.createElement(ThemeContext.Provider, {
					value = "Dark",
				}, child)
			end
		end

		local lifecycle = mountStory(container, story)

		act(function()
			task.wait()
		end)

		local element = container:FindFirstChildWhichIsA("TextLabel")
		assert(element, "no TextLabel found")
		expect(element.Text).toBe("Dark Enabled")

		local nextControls: StoryControls = {
			isDisabled = true,
		}
		lifecycle.update(nextControls)

		act(function()
			task.wait()
		end)

		element = container:FindFirstChildWhichIsA("TextLabel")
		assert(element, "no TextLabel found")
		expect(element.Text).toBe("Dark Disabled")
	end)

	test("mapDefinition is applied exactly once, at mount", function()
		local applications = 0

		local story = createReactStory(ButtonStory)

		story.controls = {
			isDisabled = false,
		} :: StoryControlsSchema

		story.storybook.mapDefinition = function(storyDefinition)
			applications += 1
			return table.clone(storyDefinition :: LoadedStory<unknown>)
		end

		local lifecycle = mountStory(container, story)

		act(function()
			task.wait()
		end)

		expect(applications).toBe(1)

		local controls: StoryControls = {
			isDisabled = true,
		}
		lifecycle.update(controls)

		act(function()
			task.wait()
		end)

		expect(applications).toBe(1)

		local button = container:FindFirstChildWhichIsA("TextButton")
		assert(button, "no TextButton found")
		expect(button.Text).toBe("Disabled")
	end)

	test("mapDefinition can replace the story's component", function()
		local story = createReactStory(ButtonStory)

		story.storybook.mapDefinition = function(storyDefinition)
			local mapped = table.clone(storyDefinition :: LoadedStory<unknown>)
			mapped.story = function()
				return React.createElement("TextLabel", {
					Text = "Replaced",
				})
			end
			return mapped
		end

		mountStory(container, story)

		act(function()
			task.wait()
		end)

		local label = container:FindFirstChildWhichIsA("TextLabel")
		assert(label, "no TextLabel found")
		expect(label.Text).toBe("Replaced")
	end)
end)

test("updating a pre-created element story does not error", function()
	local story = createReactStory(React.createElement("TextLabel", {
		Text = "Hello, World",
	}))

	local lifecycle = mountStory(container, story)

	act(function()
		task.wait()
	end)

	expect(#container:GetChildren()).toBe(1)

	lifecycle.update()

	act(function()
		task.wait()
	end)

	expect(#container:GetChildren()).toBe(1)

	local label = container:FindFirstChildWhichIsA("TextLabel")
	assert(label, "no TextLabel found")
	expect(label.Text).toBe("Hello, World")
end)

describe("error boundary", function()
	test("catches render errors and forwards them to onError", function()
		local mockOnError = jest.fn()

		local function ThrowingStory(): React.ReactNode
			error("Boom during render")
		end

		local story = createReactStory(ThrowingStory)
		local lifecycle = mountStory(container, story, {
			onError = mockOnError,
		})

		act(function()
			task.wait()
		end)

		expect(mockOnError).toHaveBeenCalledTimes(1)
		expect(mockOnError.mock.calls[1][1]).toMatch("Boom during render")
		expect(#container:GetChildren()).toBe(0)

		lifecycle.unmount()
	end)

	test("catches render errors thrown inside mapStory", function()
		local mockOnError = jest.fn()
		local story = createReactStory(ButtonStory)

		story.storybook.mapStory = function(_element)
			return function(_props): unknown
				error("MapStory render failed")
			end
		end

		local lifecycle = mountStory(container, story, {
			onError = mockOnError,
		})

		act(function()
			task.wait()
		end)

		expect(mockOnError).toHaveBeenCalledTimes(1)
		expect(mockOnError.mock.calls[1][1]).toMatch("MapStory render failed")
		expect(#container:GetChildren()).toBe(0)

		lifecycle.unmount()
	end)

	test("catches render errors on update and recovers when controls change", function()
		local mockOnError = jest.fn()

		local function ToggleableThrowingStory(props: {
			controls: {
				shouldThrow: boolean?,
			},
		}): React.ReactNode
			if props.controls.shouldThrow then
				error("Failed on update")
			end

			return (React.createElement("TextLabel", {
				Text = "Healthy",
			}) :: unknown) :: React.ReactNode
		end

		local story = createReactStory(ToggleableThrowingStory)
		story.controls = {
			shouldThrow = false,
		} :: StoryControlsSchema

		local lifecycle = mountStory(container, story, {
			onError = mockOnError,
		})

		act(function()
			task.wait()
		end)

		local label = container:FindFirstChildWhichIsA("TextLabel")
		assert(label, "no TextLabel found")
		expect(label.Text).toBe("Healthy")
		expect(mockOnError).never.toHaveBeenCalled()

		local failingControls: StoryControls = {
			shouldThrow = true,
		}
		lifecycle.update(failingControls)

		act(function()
			task.wait()
		end)

		expect(mockOnError).toHaveBeenCalledTimes(1)
		expect(mockOnError.mock.calls[1][1]).toMatch("Failed on update")
		expect(#container:GetChildren()).toBe(0)

		local recoveredControls: StoryControls = {
			shouldThrow = false,
		}
		lifecycle.update(recoveredControls)

		act(function()
			task.wait()
		end)

		local recoveredLabel = container:FindFirstChildWhichIsA("TextLabel")
		assert(recoveredLabel, "recovered TextLabel not found")
		expect(recoveredLabel.Text).toBe("Healthy")
		expect(mockOnError).toHaveBeenCalledTimes(1)

		lifecycle.unmount()
	end)

	test("recovers from an initial render error when controls update", function()
		local mockOnError = jest.fn()

		local function ToggleableThrowingStory(props: {
			controls: {
				shouldThrow: boolean?,
			},
		}): React.ReactNode
			if props.controls.shouldThrow then
				error("Failed on mount")
			end

			return (React.createElement("TextLabel", {
				Text = "Recovered",
			}) :: unknown) :: React.ReactNode
		end

		local story = createReactStory(ToggleableThrowingStory)
		story.controls = {
			shouldThrow = true,
		} :: StoryControlsSchema

		local lifecycle = mountStory(container, story, {
			onError = mockOnError,
		})

		act(function()
			task.wait()
		end)

		expect(mockOnError).toHaveBeenCalledTimes(1)
		expect(mockOnError.mock.calls[1][1]).toMatch("Failed on mount")
		expect(#container:GetChildren()).toBe(0)

		local recoveredControls: StoryControls = {
			shouldThrow = false,
		}
		lifecycle.update(recoveredControls)

		act(function()
			task.wait()
		end)

		local recoveredLabel = container:FindFirstChildWhichIsA("TextLabel")
		assert(recoveredLabel, "recovered TextLabel not found")
		expect(recoveredLabel.Text).toBe("Recovered")
		expect(mockOnError).toHaveBeenCalledTimes(1)

		lifecycle.unmount()
	end)

	test("preserves component state and instance identity across healthy updates", function()
		local mockOnError = jest.fn()
		local mountCount = 0
		local unmountCount = 0
		local setCount: ((value: number) -> ())?

		local function StatefulStory(props: {
			controls: {
				label: string?,
			},
		}): React.ReactNode
			local count, updateCount = React.useState(0)
			setCount = updateCount

			React.useEffect(function()
				mountCount += 1
				return function()
					unmountCount += 1
				end
			end, {})

			return (
				React.createElement("TextLabel", {
					Text = `{count}:{props.controls.label}`,
				}) :: unknown
			) :: React.ReactNode
		end

		local story = createReactStory(StatefulStory)
		story.controls = {
			label = "First",
		} :: StoryControlsSchema

		local lifecycle = mountStory(container, story, {
			onError = mockOnError,
		})

		act(function()
			task.wait()
		end)

		local initialLabel = container:FindFirstChildWhichIsA("TextLabel")
		assert(initialLabel, "no TextLabel found")
		expect(initialLabel.Text).toBe("0:First")
		expect(mountCount).toBe(1)
		expect(unmountCount).toBe(0)

		assert(setCount, "setCount was not assigned")
		act(function()
			setCount(42)
		end)

		expect(initialLabel.Text).toBe("42:First")

		local nextControls: StoryControls = {
			label = "Second",
		}
		lifecycle.update(nextControls)

		act(function()
			task.wait()
		end)

		local updatedLabel = container:FindFirstChildWhichIsA("TextLabel")
		assert(updatedLabel, "no TextLabel found after update")
		expect(updatedLabel).toBe(initialLabel)
		expect(updatedLabel.Text).toBe("42:Second")
		expect(mountCount).toBe(1)
		expect(unmountCount).toBe(0)
		expect(mockOnError).never.toHaveBeenCalled()

		lifecycle.unmount()

		act(function()
			task.wait()
		end)

		expect(unmountCount).toBe(1)
	end)

	test("renders without an error boundary when React.Component is absent", function()
		local mockOnError = jest.fn()
		local story = createStory<<unknown>>({
			story = ButtonStory,
			packages = {
				React = {
					createElement = React.createElement,
				},
				ReactRoblox = ReactRoblox,
			},
		})

		local lifecycle = mountStory<<unknown>>(container, story, {
			onError = mockOnError,
		})

		act(function()
			task.wait()
		end)

		local button = container:FindFirstChildWhichIsA("TextButton")
		assert(button, "no TextButton found")
		expect(button.Text).toBe("Enabled")
		expect(mockOnError).never.toHaveBeenCalled()

		lifecycle.unmount()
	end)
end)
