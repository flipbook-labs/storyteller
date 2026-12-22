local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require("@pkg/JestGlobals")

local ControlTypes = require("@root/controls/ControlTypes")
local findStoryModulesForStorybook = require("@root/findStoryModulesForStorybook")
local loadStoryModule = require("@root/loadStoryModule")
local loadStorybookModule = require("@root/loadStorybookModule")
local render = require("@root/render")
local types = require("@root/types")

local beforeEach = JestGlobals.beforeEach
local describe = JestGlobals.describe
local expect = JestGlobals.expect
local test = JestGlobals.test

type StoryControls = ControlTypes.StoryControls

--[[
	The stories in the folder next to this spec are written the way UI Labs
	2.4.2 documents them, with one story for each story type and control it
	supports, and one for the Environment module's IsStory. A few more copy how
	open-source UI Labs projects write their stories, such as building every
	story from one shared function or switching between sections with a Choose
	control. Each story renders one TextLabel whose text shows what the story
	received, and each case below says what that text should be.

	A case with a `gap` is one Storyteller can't render the way UI Labs does
	yet, and its test is expected to fail. When support lands, that test starts
	passing and Jest fails it, which is the cue to remove the `gap`. A gap's test
	passes wherever the story fails, at load or at render, so a mistake in a gap
	story stays hidden until its test runs normally.
]]
type Case = {
	-- The TextLabel's text once the story mounts.
	text: string,
	-- Controls to update the story with, and the TextLabel's text afterward.
	update: {
		controls: StoryControls,
		text: string,
	}?,
	-- Whether the story's `cleanup` field should run when the story unmounts.
	cleansUp: boolean?,
	-- What Storyteller doesn't support yet that this story relies on.
	gap: string?,
}

local CASES: { [string]: Case } = {
	ReactKeys = {
		text = "Hello",
		update = { controls = { label = "Bye" }, text = "Bye" },
	},
	CreateReactStory = {
		text = "Hello",
		update = { controls = { label = "Bye" }, text = "Bye" },
	},
	StoryFactory = {
		text = "Hello",
		update = { controls = { label = "Bye" }, text = "Bye" },
	},
	RoactKey = {
		text = "Hello",
		update = { controls = { label = "Bye" }, text = "Bye" },
	},
	FusionReturnsChildren = {
		text = "Hello",
		update = { controls = { label = "Bye" }, text = "Bye" },
		gap = "the `fusion` key, and mounting the instances a story returns",
	},
	VideSwitch = {
		text = "Hello",
		update = { controls = { section = "Bye" }, text = "Bye" },
		gap = "the `vide` key",
	},
	ChooseWithoutIndex = {
		text = "Dark",
		update = { controls = { colorMode = "Light" }, text = "Light" },
	},
	Fusion3Scoped = {
		text = "Hello",
		update = { controls = { label = "Bye" }, text = "Bye" },
		gap = "the `fusion` key, and passing `scope` and `target`",
	},
	Fusion2 = {
		text = "Hello",
		update = { controls = { label = "Bye" }, text = "Bye" },
		gap = "the `fusion` key",
	},
	VideKey = {
		text = "Hello",
		update = { controls = { label = "Bye" }, text = "Bye" },
		gap = "the `vide` key",
	},
	IrisKey = {
		text = "Hello",
		update = { controls = { label = "Bye" }, text = "Bye" },
		gap = "the `iris` key, and passing controls as Iris states",
	},
	GenericRender = {
		text = "Hello",
		update = { controls = { label = "Bye" }, text = "Bye" },
		gap = "generic stories, which use `render` instead of `story`",
	},
	FunctionStory = {
		text = "Hello",
	},
	PrimitiveControls = {
		text = "Hello 3 true",
		update = { controls = { count = 4 }, text = "Hello 4 true" },
	},
	ChooseControl = {
		text = "Large",
		update = { controls = { size = "Small" }, text = "Small" },
	},
	EnumListControl = {
		text = "24",
		update = { controls = { textSize = "Small" }, text = "12" },
		gap = "passing the chosen key's value instead of the key",
	},
	SliderControl = {
		text = "3",
		update = { controls = { volume = 7 }, text = "7" },
	},
	Color3Control = {
		text = "1, 0, 0 / 0, 0, 1",
		update = {
			controls = {
				background = Color3.new(0, 1, 0),
				foreground = Color3.new(1, 1, 0),
			},
			text = "0, 1, 0 / 1, 1, 0",
		},
	},
	RGBAControl = {
		text = "1, 0, 0 @ 0.5",
		gap = "passing RGBA controls as a color and a transparency",
	},
	ObjectControl = {
		text = "Workspace",
		update = {
			controls = { target = ReplicatedStorage },
			text = "ReplicatedStorage",
		},
	},
	ControlGroup = {
		text = "Hello",
		gap = "control groups, which Storyteller flattens",
	},
	OrderedControls = {
		text = "Hello World",
	},
	EnvironmentIsStory = {
		text = "story",
		gap = "injecting the table UI Labs' Environment module reads",
	},
	CleanupField = {
		text = "Hello",
		cleansUp = true,
		gap = "calling a story's `cleanup` field on unmount",
	},
}

local CLEANUP_ATTRIBUTE = "UILabsFixtureCleanup"

local storybook = loadStorybookModule((script.Parent :: Instance):FindFirstChild("UILabs.storybook") :: ModuleScript)

local storyModulesByName: { [string]: ModuleScript } = {}
for _, storyModule in findStoryModulesForStorybook(storybook) do
	storyModulesByName[storyModule.Name:gsub("%.story$", "")] = storyModule
end

-- React renders inside `act`. The other libraries can render on a later frame,
-- so this waits two frames for them.
local function waitForRender(story: types.LoadedStory<unknown>)
	if story.packages and story.packages.ReactRoblox then
		local reactRoblox = story.packages.ReactRoblox :: { act: (callback: () -> ()) -> () }
		reactRoblox.act(function()
			task.wait()
		end)
	else
		task.wait()
		task.wait()
	end
end

local function getRenderedText(container: Instance): string
	local label = container:FindFirstChildWhichIsA("TextLabel", true)
	assert(label, "the story didn't render a TextLabel")
	return label.Text
end

local function runCase(storyModule: ModuleScript, case: Case)
	local story = loadStoryModule(storyModule, storybook)
	local container = Instance.new("Folder")
	local lifecycle = render(container, story)

	-- The story unmounts even when an expectation fails, so a story that keeps
	-- rendering every frame stops before the next test.
	local success, err = pcall(function()
		waitForRender(story)
		expect(getRenderedText(container)).toBe(case.text)

		if case.update then
			lifecycle.update(case.update.controls)
			waitForRender(story)
			expect(getRenderedText(container)).toBe(case.update.text)
		end
	end)

	lifecycle.unmount()

	if not success then
		error(err, 0)
	end

	if case.cleansUp then
		expect(ReplicatedStorage:GetAttribute(CLEANUP_ATTRIBUTE)).toBe(true)
	end
end

beforeEach(function()
	ReplicatedStorage:SetAttribute(CLEANUP_ATTRIBUTE, nil)
end)

test("every story has a case, and every case has a story", function()
	local storyNames = {}
	for name in storyModulesByName do
		table.insert(storyNames, name)
	end

	local caseNames = {}
	for name in CASES do
		table.insert(caseNames, name)
	end

	table.sort(storyNames)
	table.sort(caseNames)

	expect(storyNames).toEqual(caseNames)
end)

describe("UI Labs stories", function()
	local names = {}
	for name in CASES do
		table.insert(names, name)
	end
	table.sort(names)

	for _, name in names do
		local case = CASES[name]
		local storyModule = storyModulesByName[name]

		if case.gap then
			test.failing(`{name} (not supported yet: {case.gap})`, function()
				runCase(storyModule, case)
			end)
		else
			test(`{name} renders the way UI Labs renders it`, function()
				runCase(storyModule, case)
			end)
		end
	end
end)
