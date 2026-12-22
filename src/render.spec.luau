local JestGlobals = require("@pkg/JestGlobals")

local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local createStory = require("@root/test-utils/createStory")
local types = require("@root/types")

local afterEach = JestGlobals.afterEach
local beforeEach = JestGlobals.beforeEach
local expect = JestGlobals.expect
local jest = JestGlobals.jest
local test = JestGlobals.test

type StoryRenderer<T> = types.StoryRenderer<T>
type StoryControlsSchema = ControlTypes.StoryControlsSchema

local container: Instance
local story: types.LoadedStory<TextLabel>
local mockCreateRendererForStory = jest.fn()
-- Required in beforeEach, after createRendererForStory is mocked.
local render: typeof(require("./render"))

beforeEach(function()
	container = Instance.new("Folder")
	story = createStory({
		story = Instance.new("TextLabel"),
	})

	jest.mock((script.Parent :: Instance):FindFirstChild("createRendererForStory") :: ModuleScript, function()
		return mockCreateRendererForStory
	end)

	render = require("./render")
end)

afterEach(function()
	container:Destroy()
	jest.resetAllMocks()
end)

test("call `mount` immediately", function()
	local mockMount = jest.fn()

	mockCreateRendererForStory.mockReturnValue({
		mount = mockMount,
	})

	render(container, story)

	expect(mockMount).toHaveBeenCalledTimes(1)
end)

test("returns a function to trigger a re-render", function()
	local mockMount = jest.fn()
	mockMount.mockReturnValue = Instance.new("ScreenGui")

	mockCreateRendererForStory.mockReturnValue({
		mount = mockMount,
	})

	local lifecycle = render(container, story)

	expect(mockMount).toHaveBeenCalledTimes(1)

	lifecycle.update()

	expect(mockMount).toHaveBeenCalledTimes(2)
end)

test("current props and prev props are passed to shouldUpdate", function()
	local props: types.StoryProps?, prevProps: types.StoryProps?

	mockCreateRendererForStory.mockReturnValue({
		mount = function() end,
		shouldUpdate = function(_props, _prevProps)
			props = _props
			prevProps = _prevProps
			return true
		end,
	})

	local lifecycle = render(container, story)

	expect(props).toBeDefined()
	expect(prevProps).toBeNil()

	lifecycle.update()

	expect(props).toBeDefined()
	expect(prevProps).toBeDefined()
end)

test("props are passed to shouldUpdate", function()
	local props: types.StoryProps?

	local schema: StoryControlsSchema = {
		foo = true,
	}

	story.controls = schema

	mockCreateRendererForStory.mockReturnValue({
		shouldUpdate = function(_props)
			props = _props
			return true
		end,
		mount = function() end,
	})

	render(container, story)

	expect(props).toMatchObject({
		container = container,
		controls = schema,
	})
end)

test("only rerender if shouldUpdate returns true", function()
	local mockMount = jest.fn()
	local mockShouldUpdate = jest.fn().mockReturnValue(true)

	mockCreateRendererForStory.mockReturnValue({
		shouldUpdate = mockShouldUpdate,
		mount = mockMount,
	})

	local lifecycle = render(container, story)

	expect(mockMount).toHaveBeenCalledTimes(1)

	lifecycle.update()

	expect(mockMount).toHaveBeenCalledTimes(2)

	mockShouldUpdate.mockReturnValue(false)
	lifecycle.update()

	expect(mockMount).toHaveBeenCalledTimes(2)
end)

test("destroy all children of the container when rerendering if shouldUpdate is true", function()
	local mockShouldUpdate = jest.fn().mockReturnValue(true)

	mockCreateRendererForStory.mockReturnValue({
		mount = function(otherContainer, otherStory)
			(otherStory.story :: Instance).Parent = otherContainer
		end,
		shouldUpdate = mockShouldUpdate,
	})

	local lifecycle = render(container, story)

	expect(#container:GetChildren()).toBe(1)

	lifecycle.unmount()

	expect(#container:GetChildren()).toBe(0)
end)

test("prevProps is nil on the first render", function()
	local mockShouldUpdate = jest.fn().mockImplementation(function()
		return true
	end)

	mockCreateRendererForStory.mockReturnValue({
		shouldUpdate = mockShouldUpdate,
		mount = function()
			return Instance.new("Folder")
		end,
	})

	local lifecycle = render(container, story)

	local props = mockShouldUpdate.mock.lastCall[1]
	expect(props).toBeDefined()
	--[[
		Jest is sending back the second arg as a Symbol representing nil, which
		doesn't match with toBeNil. There needs to be an upstream change before
		we can use the commented expect() call.
	]]
	-- expect(mockShouldUpdate.mock.lastCall[2]).toBeNil()
	expect(tostring(mockShouldUpdate.mock.lastCall[2])).toEqual("Symbol($$nil)")

	lifecycle.update()

	expect(mockShouldUpdate.mock.lastCall[1]).toBeDefined()
	expect(mockShouldUpdate.mock.lastCall[2]).toEqual(props)
end)

test("array controls are collapsed to the first item", function()
	local schema: StoryControlsSchema = {
		font = {
			type = ControlType.Select,
			items = {
				Enum.Font.BuilderSans,
				Enum.Font.RobotoMono,
				Enum.Font.Merriweather,
			},
		},
	}
	story.controls = schema

	local font: Enum.Font?

	mockCreateRendererForStory.mockReturnValue({
		mount = function(_otherContainer, _otherStory, initialProps)
			font = if initialProps.controls then initialProps.controls.font else nil
		end,
	})

	render(container, story)

	expect(font).toBe(Enum.Font.BuilderSans)
end)

test("extra props can be supplied for things like the color mode and theme", function()
	local mockMount = jest.fn()

	mockCreateRendererForStory.mockReturnValue({
		mount = mockMount,
	})

	render<<TextLabel>>(container, story, {
		colorMode = "Light",
		themeName = "Kids",
	})

	expect(mockMount).toHaveBeenCalledWith(
		expect.anything(),
		expect.anything(),
		expect.objectContaining({
			container = container,
			colorMode = "Light",
			themeName = "Kids",
		})
	)
end)

test("leaves colorMode unset and passes the deprecated Dark theme when the host supplies neither", function()
	local props: types.StoryProps?

	mockCreateRendererForStory.mockReturnValue({
		mount = function(_otherContainer, _otherStory, initialProps)
			props = initialProps
		end,
	})

	render(container, story)

	assert(props, "story was not mounted")
	expect(props.colorMode).toBeNil()
	expect(props.themeName).toBeNil()
	expect(props.theme).toBe("Dark")
end)

test("always passes reserved props", function()
	local mockMount = jest.fn()

	mockCreateRendererForStory.mockReturnValue({
		mount = mockMount,
	})

	render(container, story)

	expect(mockMount).toHaveBeenCalledWith(
		expect.anything(),
		expect.anything(),
		expect.objectContaining({
			container = container,
			story = story,
			controls = expect.any("table"),
		})
	)
end)

test("transformProps is applied before mount", function()
	local mockMount = jest.fn()
	local transformArgs = {}

	mockCreateRendererForStory.mockReturnValue({
		mount = mockMount,
		transformProps = function(props, prevProps)
			table.insert(transformArgs, { props = props, prevProps = prevProps })

			local transformed = table.clone(props)
			transformed.wasTransformed = true
			return transformed
		end,
	})

	render(container, story)

	expect(#transformArgs).toBe(1)
	expect(transformArgs[1].prevProps).toBeNil()
	expect(mockMount).toHaveBeenCalledWith(
		expect.anything(),
		expect.anything(),
		expect.objectContaining({
			wasTransformed = true,
		})
	)
end)

test("transformProps receives the previous props on update", function()
	local mockUpdate = jest.fn()
	local transformArgs = {}

	mockCreateRendererForStory.mockReturnValue({
		mount = function() end,
		update = mockUpdate,
		transformProps = function(props, prevProps)
			table.insert(transformArgs, { props = props, prevProps = prevProps })

			local transformed = table.clone(props)
			transformed.wasTransformed = true
			return transformed
		end,
	})

	local lifecycle = render(container, story)

	lifecycle.update()

	expect(#transformArgs).toBe(2)
	-- The previous props passed on update are the *transformed* props from
	-- the initial render, so renderers can carry state (like Fusion Values)
	-- across renders
	expect(transformArgs[2].prevProps).toMatchObject({
		wasTransformed = true,
	})
	expect(mockUpdate).toHaveBeenCalledWith(
		expect.objectContaining({
			wasTransformed = true,
		}),
		expect.anything()
	)
end)

test("story props override extra props", function()
	local mockMount = jest.fn()

	mockCreateRendererForStory.mockReturnValue({
		mount = mockMount,
	})

	story.props = {
		conflicting = "from story",
		storyOnly = true,
	}

	render<<TextLabel>>(container, story, {
		conflicting = "from extra props",
		extraOnly = true,
	})

	expect(mockMount).toHaveBeenCalledWith(
		expect.anything(),
		expect.anything(),
		expect.objectContaining({
			conflicting = "from story",
			storyOnly = true,
			extraOnly = true,
		})
	)
end)

test("reserved props cannot be overridden by story props", function()
	local mockMount = jest.fn()

	mockCreateRendererForStory.mockReturnValue({
		mount = mockMount,
	})

	story.props = {
		container = "spoofed container",
		story = "spoofed story",
		controls = "spoofed controls",
	}

	render(container, story)

	expect(mockMount).toHaveBeenCalledWith(
		expect.anything(),
		expect.anything(),
		expect.objectContaining({
			container = container,
			story = story,
			controls = expect.any("table"),
		})
	)
end)
