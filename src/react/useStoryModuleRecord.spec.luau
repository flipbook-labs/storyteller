local JestGlobals = require("@pkg/JestGlobals")
local React = require("@pkg/React")
local ReactRoblox = require("@pkg/ReactRoblox")

local Storyteller = require("@root")
local types = require("@root/types")
local waitFor = require("@root/test-utils/waitFor")

local act = ReactRoblox.act
local afterEach = JestGlobals.afterEach
local beforeEach = JestGlobals.beforeEach
local expect = JestGlobals.expect
local test = JestGlobals.test

type LoadedStorybook = types.LoadedStorybook
type StoryModuleRecord = types.StoryModuleRecord

local container: Folder
local root: ReactRoblox.RootType

beforeEach(function()
	container = Instance.new("Folder")
	root = ReactRoblox.createRoot(container)
end)

afterEach(function()
	act(function()
		root:unmount()
	end)
	container:Destroy()
end)

test("reads the story module record from a scoped StorytellerProvider", function()
	local storiesFolder = Instance.new("Folder")
	storiesFolder.Parent = container

	local storybookModule = Instance.new("ModuleScript")
	storybookModule.Name = "Example.storybook"
	storybookModule.Source = "return { storyRoots = { script.Parent } }"
	storybookModule.Parent = storiesFolder

	local storyModule = Instance.new("ModuleScript")
	storyModule.Name = "Button.story"
	storyModule.Source = "return { story = function() end }"
	storyModule.Parent = storiesFolder

	local storybook: LoadedStorybook = {
		name = "Example",
		source = storybookModule,
		storyRoots = { storiesFolder :: Instance },
	}

	local observedRecord: StoryModuleRecord? = nil
	local function Reader()
		Storyteller.useStory(storyModule, storybook)
		observedRecord = Storyteller.useStoryModuleRecord({
			storyModule = storyModule,
			storybook = storybook,
		})
		return nil
	end

	act(function()
		root:render(React.createElement(Storyteller.StorytellerProvider, {
			roots = { storiesFolder :: Instance },
		}, React.createElement(Reader)))
	end)

	waitFor(function()
		act(function()
			task.wait()
		end)
		expect(observedRecord).toBeDefined()
		assert(observedRecord, "expected a story module record")
		expect(observedRecord.status).toBe("Loaded")
	end)

	-- Shared runtime has no record because discovery ran in the provider's scoped store.
	expect(Storyteller.getStoryModuleRecord({
		storyModule = storyModule,
		storybook = storybook,
	})).toBeNil()
end)
