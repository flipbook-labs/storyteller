local ControlTypes = require("@self/controls/ControlTypes")
local StorytellerContext = require("@self/react/StorytellerContext")
local types = require("@self/types")

--[=[
	Storyteller is a library for the discovery and rendering of UI stories and
	powers our storybook plugin [Flipbook](https://github.com/flipbook-labs/flipbook).

	The API for this package focuses around the following areas:

	1. **Validation** for the [Story](/storyteller/reference/story-format/#story) format and
	   [Storybook](/storyteller/reference/story-format/#storybook) format
	2. **Discovery** of valid ModuleScripts with `.story` and `.storybook` extensions
	3. **Loading** of Stories and Storybooks into a sandbox with cacheless module requiring
	4. **Rendering** stories into a container with lifecycle callbacks for updating and unmounting

	There also exist React hooks for ease of integration into storybook apps.

	@class Storyteller
]=]

-- We export these types to satisfy `wally-package-types`, which strips default type arguments whose target type is not
-- exported from this module. Without these exports, unparameterized references like `Storyteller.StoryProps` and
-- `Storyteller.CheckControl` fail to typecheck in Wally consumers.
export type DefaultListControlItem = ControlTypes.DefaultListControlItem
export type DefaultStoryControls = types.DefaultStoryControls
export type DefaultStoryJourneys = types.DefaultStoryJourneys

export type StudioTheme = types.StudioTheme
export type ExtraStoryProps = types.ExtraStoryProps
export type StoryJourneys = types.StoryJourneys
export type StoryPackages = types.StoryPackages
export type MountStoryOptions = types.MountStoryOptions
export type MountedStory = types.MountedStory
--[[
	@deprecated v1.20.0 -- Use `MountedStory` instead.
]]
export type RenderLifecycle = types.RenderLifecycle
export type Story<T = unknown, Controls = DefaultStoryControls> = types.Story<T, Controls>
export type StoryEntry<T = unknown, Controls = DefaultStoryControls> = types.StoryEntry<T, Controls>
export type StoryGroup<T = unknown, Controls = DefaultStoryControls> = types.StoryGroup<T, Controls>
export type StoryModule<T = unknown, Controls = DefaultStoryControls> = types.StoryModule<T, Controls>
export type LoadedStory<T> = types.LoadedStory<T>
export type Storybook = types.Storybook
export type LoadedStorybook = types.LoadedStorybook
export type UnavailableStorybook = types.UnavailableStorybook
export type StoryProps<Controls = DefaultStoryControls> = types.StoryProps<Controls>
--[[
	@deprecated v1.20.0 -- Internal type slated for removal in 2.0. No public export accepts it.
]]
export type StoryRenderer<T> = types.StoryRenderer<T>
export type LoadedStoryModule = types.LoadedStoryModule
export type UnavailableStoryModule = types.UnavailableStoryModule
export type StoryRequest = types.StoryRequest
export type StoryModuleRecord = types.StoryModuleRecord
export type StoryModuleRecords = types.StoryModuleRecords
export type RequestPriority = types.RequestPriority
--[[
	@deprecated v1.21.0 -- Use `RequestPriority` instead.
]]
export type StoryModuleRequestPriority = types.RequestPriority

export type BooleanControl = ControlTypes.BooleanControl
export type CheckOptions<T = StoryControlValue> = ControlTypes.CheckOptions<T>
export type CheckControl<T = DefaultListControlItem> = ControlTypes.CheckControl<T>
export type ColorControl = ControlTypes.ColorControl
export type ColourControl = ControlTypes.ColourControl
export type ControlType = ControlTypes.ControlType
export type DateControl = ControlTypes.DateControl
export type MultiSelectOptions<T = StoryControlValue> = ControlTypes.MultiSelectOptions<T>
export type MultiSelectControl<T = DefaultListControlItem> = ControlTypes.MultiSelectControl<T>
export type NumberControl = ControlTypes.NumberControl
export type ObjectControl = ControlTypes.ObjectControl
export type RadioOptions<T = StoryControlValue> = ControlTypes.RadioOptions<T>
export type RadioControl<T = DefaultListControlItem> = ControlTypes.RadioControl<T>
export type SelectOptions<T = StoryControlValue> = ControlTypes.SelectOptions<T>
export type SelectControl<T = DefaultListControlItem> = ControlTypes.SelectControl<T>
export type SliderControl = ControlTypes.SliderControl
export type StoryControl = ControlTypes.StoryControl
export type StoryControls = ControlTypes.StoryControls
export type StoryControlsSchema = ControlTypes.StoryControlsSchema
export type StoryControlValue = ControlTypes.StoryControlValue
export type StringControl = ControlTypes.StringControl

return {
	-- Enums
	ControlType = require("@self/controls/enums/ControlType"),
	RequestPriority = require("@self/stores/enums/RequestPriority"),

	-- Validation
	isStorybookModule = require("@self/validation/isStorybookModule"),
	isStoryModule = require("@self/validation/isStoryModule"),

	-- Discovery
	findStorybookModules = require("@self/findStorybookModules"),
	findStoryModules = require("@self/findStoryModules"),
	findStoryModulesForStorybook = require("@self/findStoryModulesForStorybook"),
	findOrphanedStoryModules = require("@self/findOrphanedStoryModules"),

	-- Discovery state
	startDiscovery = require("@self/startDiscovery"),
	setDiscoveryRoots = require("@self/setDiscoveryRoots"),
	getLoadedStorybooks = require("@self/getLoadedStorybooks"),
	getUnavailableStorybooks = require("@self/getUnavailableStorybooks"),
	getOrphanedStoryModules = require("@self/getOrphanedStoryModules"),

	-- Story module records
	getStoryModuleRecord = require("@self/getStoryModuleRecord"),
	requestStoryModule = require("@self/requestStoryModule"),

	-- Module loading
	loadStories = require("@self/loadStories"),
	loadStoriesFromModule = require("@self/loadStoriesFromModule"),
	loadStoryModule = require("@self/loadStoryModule"),
	loadStorybookModule = require("@self/loadStorybookModule"),

	-- Rendering
	mountStory = require("@self/mountStory"),
	render = require("@self/render"),

	-- React
	StoryContainer = require("@self/react/StoryContainer"),
	StorytellerProvider = StorytellerContext.StorytellerProvider,
	useStory = require("@self/react/useStory"),
	useStorybooks = require("@self/react/useStorybooks"),
	useOrphanedStoryModules = require("@self/react/useOrphanedStoryModules"),

	-- Controls
	createBooleanControl = require("@self/controls/constructors/createBooleanControl"),
	createCheckControl = require("@self/controls/constructors/createCheckControl"),
	createColorControl = require("@self/controls/constructors/createColorControl"),
	createDateControl = require("@self/controls/constructors/createDateControl"),
	createMultiSelectControl = require("@self/controls/constructors/createMultiSelectControl"),
	createNumberControl = require("@self/controls/constructors/createNumberControl"),
	createObjectControl = require("@self/controls/constructors/createObjectControl"),
	createRadioControl = require("@self/controls/constructors/createRadioControl"),
	createSelectControl = require("@self/controls/constructors/createSelectControl"),
	createSliderControl = require("@self/controls/constructors/createSliderControl"),
	createStringControl = require("@self/controls/constructors/createStringControl"),
	hydrateControls = require("@self/controls/hydrateControls"),
}
