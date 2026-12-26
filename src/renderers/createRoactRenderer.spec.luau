local JestGlobals = require("@pkg/JestGlobals")
local Roact = require("@pkg/Roact")

local ControlTypes = require("@root/controls/ControlTypes")
local createStory = require("@root/test-utils/createStory")
local mountStory = require("@root/mountStory")
local types = require("@root/types")

local beforeEach = JestGlobals.beforeEach
local describe = JestGlobals.describe
local expect = JestGlobals.expect
local test = JestGlobals.test

type StoryControlsSchema = ControlTypes.StoryControlsSchema
type StoryControls = ControlTypes.StoryControls
type LoadedStory<T> = types.LoadedStory<T>

local function createRoactStory(element)
	return createStory({
		story = element,
		packages = {
			Roact = Roact,
		},
	})
end

local function ButtonStory(props: {
	controls: {
		isDisabled: boolean?,
	},
})
	return Roact.createElement("TextButton", {
		Text = if props.controls.isDisabled then "Disabled" else "Enabled",
	})
end

local ButtonStoryClassComponent = Roact.Component:extend("ButtonStoryClassComponent")

function ButtonStoryClassComponent:render()
	return Roact.createElement("TextButton", {
		Text = if self.props.controls.isDisabled then "Disabled" else "Enabled",
	})
end

local container: Folder

beforeEach(function()
	container = Instance.new("Folder")
end)

test("render a functional componnet", function()
	local story = createRoactStory(ButtonStory)

	mountStory(container, story)

	local element = container:GetChildren()[1]

	assert(element, "no element found")
	expect(typeof(element)).toBe("Instance")
	assert(element:IsA("TextButton"), "not a TextButton")
	expect(element.Text).toBe("Enabled")
end)

test("render a class component", function()
	mountStory(container, createRoactStory(ButtonStoryClassComponent))

	local element = container:GetChildren()[1]

	assert(element, "no element found")
	expect(typeof(element)).toBe("Instance")
	assert(element:IsA("TextButton"), "not a TextButton")
	expect(element.Text).toBe("Enabled")
end)

test("pass controls as props", function()
	local story = createRoactStory(ButtonStory)

	story.controls = {
		isDisabled = true,
	} :: StoryControlsSchema

	mountStory(container, story)

	local button = container:FindFirstChildWhichIsA("TextButton")

	assert(button, "no TextButton found")
	expect(button.Text).toBe("Disabled")
end)

test("update the component on arg changes", function()
	local story = createRoactStory(ButtonStory)

	story.controls = {
		isDisabled = true,
	} :: StoryControlsSchema

	local lifecycle = mountStory(container, story)

	local button = container:FindFirstChildWhichIsA("TextButton")

	assert(button, "no TextButton found")
	expect(button.Text).toBe("Disabled")

	local controls: StoryControls = {
		isDisabled = false,
	}
	lifecycle.update(controls)

	expect(button.Text).toBe("Enabled")
end)

test("render a pre-created Roact element", function()
	local function TextLabelStory()
		return Roact.createElement("TextLabel", {
			Text = "Hello, World",
		})
	end
	local story = createRoactStory(Roact.createElement(TextLabelStory))

	mountStory(container, story)

	local element = container:FindFirstChildOfClass("TextLabel")
	assert(element, "no element found")
	expect(element.Text).toBe("Hello, World")
end)

test("renders primitives", function()
	local story = createRoactStory(Roact.createElement("TextLabel", {
		Text = "Hello, World",
	}))

	mountStory(container, story)

	local label = container:FindFirstChildWhichIsA("TextLabel")
	assert(label, "no TextLabel found")
	expect(label.Text).toBe("Hello, World")
end)

test("lifecycle", function()
	expect(#container:GetChildren()).toBe(0)

	local story = createRoactStory(ButtonStory)

	story.controls = {
		isDisabled = false,
	} :: StoryControlsSchema

	local lifecycle = mountStory(container, story)

	expect(#container:GetChildren()).toBe(1)

	local element = container:FindFirstChildWhichIsA("TextButton")
	assert(element, "no TextButton found")
	expect(element.Text).toBe("Enabled")

	local controls: StoryControls = {
		isDisabled = true,
	}
	lifecycle.update(controls)

	expect(#container:GetChildren()).toBe(1)

	local prevElement = element
	element = container:FindFirstChildWhichIsA("TextButton")
	assert(element, "no TextButton found")
	expect(element).toBe(prevElement)
	expect(element.Text).toBe("Disabled")

	lifecycle.unmount()

	expect(#container:GetChildren()).toBe(0)
end)

test("unmounting runs willUnmount", function()
	local unmounted = false

	local StoryWithWillUnmount = Roact.Component:extend("StoryWithWillUnmount")

	function StoryWithWillUnmount:render()
		return Roact.createElement("TextLabel", {
			Text = "Effectful",
		})
	end

	function StoryWithWillUnmount:willUnmount()
		unmounted = true
	end

	local lifecycle = mountStory(container, createRoactStory(StoryWithWillUnmount))

	expect(unmounted).toBe(false)

	lifecycle.unmount()

	-- Stories rely on their lifecycle methods running when the story is
	-- closed, so unmounting must go through Roact rather than only
	-- clearing the container
	expect(unmounted).toBe(true)
end)

describe("middleware", function()
	test("supply context provider to all stories", function()
		local ThemeContext = Roact.createContext(nil)

		local function StoryThatNeedsContext()
			return Roact.createElement(ThemeContext.Consumer, {
				render = function(theme)
					return Roact.createElement("TextLabel", {
						Text = if theme == "Dark" then "Dark" else "Light",
					})
				end,
			})
		end

		local story = createRoactStory(StoryThatNeedsContext)

		story.storybook.mapStory = function(element)
			return function(props: types.StoryProps): unknown
				return Roact.createElement(ThemeContext.Provider, {
					value = "Dark",
				}, Roact.createElement(element, props))
			end
		end

		mountStory(container, story)

		local element = container:FindFirstChildWhichIsA("TextLabel")
		assert(element, "no TextLabel found")
		expect(element.Text).toBe("Dark")
	end)

	test("mapStory continues to wrap the story on updates", function()
		local ThemeContext = Roact.createContext(nil)

		local function StoryThatNeedsContext(props: {
			controls: {
				isDisabled: boolean?,
			},
		})
			local state = if props.controls.isDisabled then "Disabled" else "Enabled"

			return Roact.createElement(ThemeContext.Consumer, {
				render = function(theme)
					return Roact.createElement("TextLabel", {
						Text = `{theme} {state}`,
					})
				end,
			})
		end

		local story = createRoactStory(StoryThatNeedsContext)

		story.controls = {
			isDisabled = false,
		} :: StoryControlsSchema

		story.storybook.mapStory = function(element)
			return function(props: types.StoryProps): unknown
				return Roact.createElement(ThemeContext.Provider, {
					value = "Dark",
				}, Roact.createElement(element, props))
			end
		end

		local lifecycle = mountStory(container, story)

		local element = container:FindFirstChildWhichIsA("TextLabel")
		assert(element, "no TextLabel found")
		expect(element.Text).toBe("Dark Enabled")

		local nextControls: StoryControls = {
			isDisabled = true,
		}
		lifecycle.update(nextControls)

		element = container:FindFirstChildWhichIsA("TextLabel")
		assert(element, "no TextLabel found")
		expect(element.Text).toBe("Dark Disabled")
	end)

	test("mapDefinition is applied exactly once, at mount", function()
		local applications = 0

		local story = createRoactStory(ButtonStory)

		story.controls = {
			isDisabled = false,
		} :: StoryControlsSchema

		story.storybook.mapDefinition = function(storyDefinition)
			applications += 1
			return table.clone(storyDefinition :: LoadedStory<unknown>)
		end

		local lifecycle = mountStory(container, story)

		expect(applications).toBe(1)

		local controls: StoryControls = {
			isDisabled = true,
		}
		lifecycle.update(controls)

		expect(applications).toBe(1)

		local button = container:FindFirstChildWhichIsA("TextButton")
		assert(button, "no TextButton found")
		expect(button.Text).toBe("Disabled")
	end)

	test("mapDefinition can replace the story's component", function()
		local story = createRoactStory(ButtonStory)

		story.storybook.mapDefinition = function(storyDefinition)
			local mapped = table.clone(storyDefinition :: LoadedStory<unknown>)
			mapped.story = function()
				return Roact.createElement("TextLabel", {
					Text = "Replaced",
				})
			end
			return mapped
		end

		mountStory(container, story)

		local label = container:FindFirstChildWhichIsA("TextLabel")
		assert(label, "no TextLabel found")
		expect(label.Text).toBe("Replaced")
	end)
end)
