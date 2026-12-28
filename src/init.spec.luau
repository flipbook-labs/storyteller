local JestGlobals = require("@pkg/JestGlobals")
local ModuleLoader = require("@pkg/ModuleLoader")

local Storyteller = require("@self")

local expect = JestGlobals.expect
local test = JestGlobals.test

test("Storyteller can be required", function()
	local required: unknown
	expect(function()
		required = require("@self")
	end).never.toThrow()

	expect(required).toBeDefined()
end)

test("exposes Storyteller discovery state", function()
	expect(Storyteller.getLoadedStorybooks()).toEqual({})
	expect(Storyteller.getUnavailableStorybooks()).toEqual({})
	expect(Storyteller.getOrphanedStoryModules()).toEqual({})
end)

test("Storyteller can be required in a ModuleLoader context", function()
	local loader = ModuleLoader.createModuleLoader()

	local required: unknown
	expect(function()
		required = loader.require(script.Parent :: ModuleScript)
	end).never.toThrow()

	expect(required).toBeDefined()
end)

test("exports generic list controls and authoring types that preserve options", function()
	local formatSize = function(item: string): string
		return item:upper()
	end
	local sortSizes = function(a: string, b: string): boolean
		return a < b
	end

	local selectControl: Storyteller.SelectControl<string> = Storyteller.createSelectControl({ "Small", "Large" }, {
		default = "Small",
		tostring = formatSize,
		sort = sortSizes,
	})
	local radioControl: Storyteller.RadioControl<number> = Storyteller.createRadioControl({ 1, 2 }, {
		default = 1,
	})
	local multiSelectControl: Storyteller.MultiSelectControl<string> = Storyteller.createMultiSelectControl(
		{ "Primary", "Icon" },
		{
			default = { "Primary" },
		}
	)
	local checkControl: Storyteller.CheckControl<Enum.Font> = Storyteller.createCheckControl(
		{ Enum.Font.BuilderSans, Enum.Font.Code },
		{
			default = { Enum.Font.BuilderSans },
		}
	)
	local unparameterizedCheck: Storyteller.CheckControl = checkControl

	expect(selectControl.default).toBe("Small")
	expect(selectControl.tostring).toBe(formatSize)
	expect(selectControl.sort).toBe(sortSizes)
	expect(radioControl.default).toBe(1)
	expect(multiSelectControl.default).toEqual({ "Primary" })
	expect(unparameterizedCheck.default).toEqual({ Enum.Font.BuilderSans })

	local schema: Storyteller.StoryControlsSchema = {
		select = selectControl,
		radio = radioControl,
		multiSelect = multiSelectControl,
		check = checkControl,
	}
	expect(schema.select).toBe(selectControl)

	type ButtonControls = {
		label: string,
		count: number,
	}

	local extraProps: Storyteller.ExtraStoryProps = {
		colorMode = "Dark",
	}
	local journeys: Storyteller.StoryJourneys = {
		smoke = function() end,
	}
	local renderedSummary = ""
	local singleStory: Storyteller.Story<unknown, ButtonControls> = {
		controls = {
			label = "Hello",
			count = 1,
		},
		props = extraProps,
		journeys = journeys,
		story = function(target: Instance, props: Storyteller.StoryProps<ButtonControls>)
			local theme: Storyteller.StudioTheme = props.colorMode or props.themeName or "Light"
			renderedSummary =
				`{target.Name}:{props.container.Name}:{props.controls.label:upper()}:{props.controls.count + 1}:{theme}`
			return function() end
		end,
	}

	local noCleanupStory: Storyteller.Story = {
		story = function(target: Instance, _props: Storyteller.StoryProps): ()
			target.Name = "Mounted"
		end,
	}

	local target = Instance.new("Folder")
	target.Name = "Target"
	local container = Instance.new("Frame")
	container.Name = "Container"
	local storyFn =
		singleStory.story :: (target: Instance, props: Storyteller.StoryProps<ButtonControls>) -> (() -> ())?
	local cleanup = storyFn(target, {
		container = container,
		controls = {
			label = "Hello",
			count = 1,
		},
		colorMode = "Dark",
	})
	if cleanup then
		cleanup()
	end
	target:Destroy()
	container:Destroy()

	local defaultStory: Storyteller.Story = {
		controls = {
			label = "Hello",
			select = selectControl,
		},
		journeys = {
			smoke = function() end,
		},
		story = function(props)
			return `{props.container.Name}:{props.controls.label}`
		end,
	}
	local storyGroup: Storyteller.StoryGroup = {
		journeys = journeys,
		stories = {
			defaultStory,
			noCleanupStory,
		} :: { Storyteller.StoryEntry },
	}
	local storyModule: Storyteller.StoryModule = storyGroup

	expect(renderedSummary).toBe("Target:Container:HELLO:2:Dark")
	expect(singleStory.props).toBe(extraProps)
	expect(singleStory.journeys).toBe(journeys)
	expect((storyModule :: Storyteller.StoryGroup).stories).toEqual({ defaultStory, noCleanupStory })
end)

test("exports the RequestPriority enum and deprecated StoryModuleRequestPriority alias", function()
	expect(Storyteller.RequestPriority.Background).toBe("Background")
	expect(Storyteller.RequestPriority.Interactive).toBe("Interactive")
	expect(table.isfrozen(Storyteller.RequestPriority)).toBe(true)

	local priority: Storyteller.RequestPriority = Storyteller.RequestPriority.Interactive
	local legacyPriority: Storyteller.StoryModuleRequestPriority = priority
	expect(legacyPriority).toBe("Interactive")
end)

test("exports host discovery, loading, and mounting APIs", function()
	local initialControls: Storyteller.StoryControls = {
		label = "Initial",
	}
	local options: Storyteller.MountStoryOptions = {
		controls = initialControls,
		extraProps = {
			colorMode = "Light",
		},
	}

	local root = Instance.new("Folder")
	local storyModule = Instance.new("ModuleScript")
	storyModule.Name = "Sample.story"
	storyModule.Source = [[
		return {
			controls = {
				label = "Default",
			},
			story = function(props)
				local label = Instance.new("TextLabel")
				label.Text = `{props.controls.label}:{props.colorMode}`
				return label
			end,
		}
	]]
	storyModule.Parent = root

	local storybook: Storyteller.LoadedStorybook = {
		name = "Sample",
		source = Instance.new("ModuleScript"),
		storyRoots = { root },
	}

	local storyModules = Storyteller.findStoryModules(storybook)
	expect(storyModules).toEqual({ storyModule })

	local stories = Storyteller.loadStories(storyModules[1], storybook)
	expect(#stories).toBe(1)

	local container = Instance.new("Folder")
	local mounted: Storyteller.MountedStory = Storyteller.mountStory(container, stories[1], options)
	local legacyTyped: Storyteller.RenderLifecycle = mounted

	local textLabel = container:FindFirstChildWhichIsA("TextLabel")
	assert(textLabel, "story did not render a TextLabel")
	expect(textLabel.Text).toBe("Initial:Light")

	legacyTyped.unmount()
	expect(#container:GetChildren()).toBe(0)

	container:Destroy()
	root:Destroy()
end)
