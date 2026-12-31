local Archivist = require("@pkg/Archivist")
local JestGlobals = require("@pkg/JestGlobals")

local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local createStory = require("@root/test-utils/createStory")
local logger = require("@root/logger")
local types = require("@root/types")

local afterEach = JestGlobals.afterEach
local beforeEach = JestGlobals.beforeEach
local expect = JestGlobals.expect
local jest = JestGlobals.jest
local test = JestGlobals.test

type StoryRenderer<T> = types.StoryRenderer<T>
type StoryControls = ControlTypes.StoryControls
type StoryControlsSchema = ControlTypes.StoryControlsSchema

local container: Instance
local story: types.LoadedStory<TextLabel>
local mockCreateRendererForStory = jest.fn()
-- Required in beforeEach, after createRendererForStory is mocked.
local mountStory: typeof(require("./mountStory"))

beforeEach(function()
	container = Instance.new("Folder")
	story = createStory({
		story = Instance.new("TextLabel"),
	})

	jest.mock((script.Parent :: Instance):FindFirstChild("createRendererForStory") :: ModuleScript, function()
		return mockCreateRendererForStory
	end)

	mountStory = require("./mountStory")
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

	mountStory(container, story)

	expect(mockMount).toHaveBeenCalledTimes(1)
end)

test("returns a function to trigger a re-render", function()
	local mockMount = jest.fn()
	mockMount.mockReturnValue = Instance.new("ScreenGui")

	mockCreateRendererForStory.mockReturnValue({
		mount = mockMount,
	})

	local mounted = mountStory(container, story)

	expect(mockMount).toHaveBeenCalledTimes(1)

	mounted.update()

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

	local mounted = mountStory(container, story)

	expect(props).toBeDefined()
	expect(prevProps).toBeNil()

	mounted.update()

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

	mountStory(container, story)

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

	local mounted = mountStory(container, story)

	expect(mockMount).toHaveBeenCalledTimes(1)

	mounted.update()

	expect(mockMount).toHaveBeenCalledTimes(2)

	mockShouldUpdate.mockReturnValue(false)
	mounted.update()

	expect(mockMount).toHaveBeenCalledTimes(2)
end)

test("destroy all children of the container when unmounting", function()
	local mockShouldUpdate = jest.fn().mockReturnValue(true)

	mockCreateRendererForStory.mockReturnValue({
		mount = function(otherContainer, otherStory)
			(otherStory.story :: Instance).Parent = otherContainer
		end,
		shouldUpdate = mockShouldUpdate,
	})

	local mounted = mountStory(container, story)

	expect(#container:GetChildren()).toBe(1)

	mounted.unmount()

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

	local mounted = mountStory(container, story)

	local props = mockShouldUpdate.mock.lastCall[1]
	expect(props).toBeDefined()
	--[[
		Jest is sending back the second arg as a Symbol representing nil, which
		doesn't match with toBeNil. There needs to be an upstream change before
		we can use the commented expect() call.
	]]
	-- expect(mockShouldUpdate.mock.lastCall[2]).toBeNil()
	expect(tostring(mockShouldUpdate.mock.lastCall[2])).toEqual("Symbol($$nil)")

	mounted.update()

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

	mountStory(container, story)

	expect(font).toBe(Enum.Font.BuilderSans)
end)

test("renders the first frame with initial controls and extraProps from options", function()
	local mockMount = jest.fn()

	story.controls = {
		label = "Default",
		isDisabled = false,
	} :: StoryControlsSchema

	mockCreateRendererForStory.mockReturnValue({
		mount = mockMount,
	})

	local initialControls: StoryControls = {
		label = "Custom",
		isDisabled = true,
	}

	mountStory<<TextLabel>>(container, story, {
		controls = initialControls,
		extraProps = {
			colorMode = "Light",
			themeName = "Kids",
		} :: types.ExtraStoryProps,
	})

	expect(mockMount).toHaveBeenCalledTimes(1)
	expect(mockMount).toHaveBeenCalledWith(
		container,
		story,
		expect.objectContaining({
			container = container,
			colorMode = "Light",
			themeName = "Kids",
			controls = {
				label = "Custom",
				isDisabled = true,
			},
		})
	)
end)

test("extra props can be supplied for things like the color mode and theme", function()
	local mockMount = jest.fn()

	mockCreateRendererForStory.mockReturnValue({
		mount = mockMount,
	})

	mountStory<<TextLabel>>(container, story, {
		extraProps = {
			colorMode = "Light",
			themeName = "Kids",
		} :: types.ExtraStoryProps,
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

	mountStory(container, story)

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

	mountStory(container, story)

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

	mountStory(container, story)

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

	local mounted = mountStory(container, story)

	mounted.update()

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

	mountStory<<TextLabel>>(container, story, {
		extraProps = {
			conflicting = "from extra props",
			extraOnly = true,
		} :: types.ExtraStoryProps,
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

	mountStory(container, story)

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

test("unmount catches throwing teardown, logs a warning, and still clears the container", function()
	mockCreateRendererForStory.mockReturnValue({
		mount = function(targetContainer, mountedStory)
			(mountedStory.story :: Instance).Parent = targetContainer
		end,
		unmount = function()
			error("teardown failed")
		end,
	})

	local warnings: { Archivist.LogRecord } = {}
	local sink = Archivist.createCallbackSink(function(record)
		if record.level == "Warn" then
			table.insert(warnings, record)
		end
	end)
	logger.addSink(sink)

	local mounted = mountStory(container, story)
	expect(#container:GetChildren()).toBe(1)

	local ok, err = pcall(function()
		expect(function()
			mounted.unmount()
		end).never.toThrow()
	end)

	logger.removeSink(sink)

	if not ok then
		error(err, 0)
	end

	expect(#container:GetChildren()).toBe(0)
	expect(#warnings).toBe(1)
	expect(warnings[1].args[1]).toBe("failed to unmount story")
	expect(tostring(warnings[1].args[2])).toMatch("teardown failed")
end)

test("forwards onError from options to createRendererForStory", function()
	local onError = function(_message: string) end

	mockCreateRendererForStory.mockReturnValue({
		mount = function() end,
	})

	mountStory<<TextLabel>>(container, story, {
		onError = onError,
	})

	expect(mockCreateRendererForStory).toHaveBeenCalledWith(story, onError)
end)

test("lets synchronous mount and update errors throw even when onError is provided", function()
	local mockOnError = jest.fn()

	mockCreateRendererForStory.mockReturnValue({
		mount = function()
			error("sync mount failure")
		end,
	})

	expect(function()
		mountStory<<TextLabel>>(container, story, {
			onError = mockOnError,
		})
	end).toThrow("sync mount failure")
	expect(mockOnError).never.toHaveBeenCalled()

	mockCreateRendererForStory.mockReturnValue({
		mount = function() end,
		update = function()
			error("sync update failure")
		end,
	})

	local mounted = mountStory<<TextLabel>>(container, story, {
		onError = mockOnError,
	})

	expect(function()
		mounted.update()
	end).toThrow("sync update failure")
	expect(mockOnError).never.toHaveBeenCalled()
end)
