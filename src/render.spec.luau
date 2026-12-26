local JestGlobals = require("@pkg/JestGlobals")

local ControlTypes = require("@root/controls/ControlTypes")
local createStory = require("@root/test-utils/createStory")
local render = require("./render")
local types = require("@root/types")

local afterEach = JestGlobals.afterEach
local beforeEach = JestGlobals.beforeEach
local expect = JestGlobals.expect
local test = JestGlobals.test

type StoryControlsSchema = ControlTypes.StoryControlsSchema
type StoryControls = ControlTypes.StoryControls

local container: Folder

beforeEach(function()
	container = Instance.new("Folder")
end)

afterEach(function()
	container:Destroy()
end)

test("forwards to mountStory and supports update and unmount", function()
	local receivedProps: types.StoryProps?

	local story = createStory<<unknown>>({
		controls = {
			label = "Initial",
		} :: StoryControlsSchema,
		story = function(props: types.StoryProps)
			receivedProps = props
			local textLabel = Instance.new("TextLabel")
			textLabel.Text = props.controls.label
			return textLabel
		end,
	})

	local lifecycle = render<<unknown>>(container, story, {
		colorMode = "Light",
	})

	assert(receivedProps, "story was not mounted")
	expect(receivedProps.colorMode).toBe("Light")

	local textLabel = container:FindFirstChildWhichIsA("TextLabel")
	assert(textLabel, "no TextLabel found")
	expect(textLabel.Text).toBe("Initial")

	local nextControls: StoryControls = {
		label = "Updated",
	}
	lifecycle.update(nextControls)

	textLabel = container:FindFirstChildWhichIsA("TextLabel")
	assert(textLabel, "no TextLabel found after update")
	expect(textLabel.Text).toBe("Updated")

	lifecycle.unmount()

	expect(#container:GetChildren()).toBe(0)
end)

test("forwards to mountStory when initialExtraProps is omitted", function()
	local story = createStory({
		story = function()
			local label = Instance.new("TextLabel")
			label.Text = "Plain"
			return label
		end,
	})

	local lifecycle = render(container, story)

	local textLabel = container:FindFirstChildWhichIsA("TextLabel")
	assert(textLabel, "no TextLabel found")
	expect(textLabel.Text).toBe("Plain")

	lifecycle.unmount()

	expect(#container:GetChildren()).toBe(0)
end)
