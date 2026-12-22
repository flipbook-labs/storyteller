local ModuleLoader = require("@pkg/ModuleLoader")

local ControlTypes = require("@root/controls/ControlTypes")
local StoryModuleRequestPriority = require("@root/stores/enums/StoryModuleRequestPriority")

type ModuleLoader = ModuleLoader.ModuleLoader

export type StoryModuleRequestPriority = StoryModuleRequestPriority.StoryModuleRequestPriority

export type StoryControlsSchema = ControlTypes.StoryControlsSchema
export type StoryControls = ControlTypes.StoryControls

export type StudioTheme = "Light" | "Dark"

--[[
	Hosts pass extra props that stories read directly. With `unknown` values,
	every story would need a cast to use one, and Luau's old solver, which
	Storyteller type checks with, would reject the tables of props hosts pass.
	#193 tracks removing this ignore.
]]
-- lute-lint-ignore(no_any)
export type ExtraStoryProps = {
	[string]: any,
}

export type ReservedStoryProps = {
	container: Instance,
	controls: StoryControls?,
	-- story: LoadedStory<unknown>
}

--[[
	Stories read their props directly, as in `props.controls.text`. With
	`unknown` values, every story would need a cast to use a prop, and Luau's old
	solver, which Storyteller type checks with, would reject the tables of props
	that callers pass.
	#194 tracks removing this ignore.
]]
-- lute-lint-ignore(no_any)
export type StoryProps = {
	[string]: any,
}

export type RenderLifecycle = {
	update: (controls: StoryControls?, extraProps: ExtraStoryProps?) -> (),
	unmount: () -> (),
}

export type StoryRenderer<T> = {
	mount: (container: Instance, story: LoadedStory<T>, initialProps: StoryProps) -> (),
	unmount: (() -> ())?,
	update: ((props: StoryProps, prevProps: StoryProps?) -> ())?,
	transformProps: ((props: StoryProps, prevProps: StoryProps?) -> StoryProps)?,
	shouldUpdate: ((props: StoryProps, prevProps: StoryProps?) -> boolean)?,
}

--[[
	Storyteller type checks with Luau's old solver, which rejects a table like
	`{ React = React }` where `{ [string]: unknown }` is expected. With `unknown`
	here, storybooks that annotate their packages would stop type checking.
	#195 tracks removing this ignore.
]]
-- lute-lint-ignore(no_any)
export type StoryPackages = {
	[string]: any,
}

type MapStoryFn = (story: unknown) -> (props: StoryProps) -> unknown
type MapDefinitionFn = (story: unknown) -> unknown

-- Runtime validation for `storyRoots`, `name`, and `packages` lives in src/validation/validateStorybook.luau.
-- Update it when changing those fields.
export type Storybook = {
	storyRoots: { Instance },

	name: string?,
	packages: StoryPackages?,
	mapStory: MapStoryFn?,
	mapDefinition: MapDefinitionFn?,
}

export type LoadedStorybook = {
	name: string,
	storyRoots: { Instance },
	source: ModuleScript,

	mapStory: MapStoryFn?,
	mapDefinition: MapDefinitionFn?,
	packages: StoryPackages?,
}

export type UnavailableStorybook = {
	problem: string,
	storybook: LoadedStorybook,
}

export type Story<T> = {
	story: T | (props: StoryProps) -> T,

	id: string?,
	controls: StoryControlsSchema?,
	name: string?,
	packages: StoryPackages?,
	summary: string?,
	props: ExtraStoryProps?,
}

-- A dictionary read from Story source before its values have been checked.
export type UnknownDict = {
	[string]: unknown,
}

-- Runtime validation for this shape lives in src/validation/validateStoryDefinitionSource.luau.
-- Update it when changing fields here.
export type StoryDefinitionSource = {
	story: unknown,
	id: string?,
	name: string?,
	summary: string?,
	controls: UnknownDict?,
	packages: UnknownDict?,
	props: UnknownDict?,
}

export type StoryEntry<T> = Story<T> | (props: StoryProps) -> T

export type StoryGroup<T> = {
	stories: { StoryEntry<T> } | { [string]: StoryEntry<T> },

	name: string?,
	summary: string?,
	controls: StoryControlsSchema?,
	packages: StoryPackages?,
	props: ExtraStoryProps?,
}

-- Runtime validation for this shape lives in src/validation/validateStoryModuleSource.luau.
-- Update it when changing fields here.
export type StoryGroupSource = {
	stories: { [unknown]: unknown },
	name: string?,
	summary: string?,
	controls: UnknownDict?,
	packages: UnknownDict?,
	props: UnknownDict?,
}

export type StoryModule<T> = Story<T> | StoryGroup<T>
-- Runtime validation for this union lives in src/validation/validateStoryModuleSource.luau.
-- Update it and `normalizeStoryModule` in src/loadStoryModuleData.luau when changing variants here.
export type StoryModuleSource = StoryDefinitionSource | StoryGroupSource

export type LoadedStory<T> = {
	id: string,
	name: string,
	story: T | (props: StoryProps) -> T,
	source: ModuleScript,
	storybook: LoadedStorybook,
	packages: StoryPackages?,

	summary: string?,
	controls: StoryControlsSchema?,
	props: ExtraStoryProps?,
}

export type StoryRequest = {
	storyModule: ModuleScript,
	storybook: LoadedStorybook,
	-- Queued Interactive requests load ahead of Background ones, for a module
	-- someone is waiting to see. `requestStoryModule` defaults to Background.
	priority: StoryModuleRequestPriority?,
}

export type LoadedStoryModule = {
	status: "Loaded",
	name: string,
	stories: { LoadedStory<unknown> },
	-- Set when the module, or a module it requires, fails to load after an
	-- edit. The stories are then from the last version that loaded.
	problem: string?,
}

export type UnavailableStoryModule = {
	status: "Unavailable",
	problem: string,
}

export type StoryModuleRecord = LoadedStoryModule | UnavailableStoryModule

-- Records are grouped by Storybook source, then keyed by Story module. Each
-- pairing has its own record because a loaded Story carries its Storybook and
-- can take its packages from there.
export type StoryModuleRecords = {
	[ModuleScript]: {
		[ModuleScript]: StoryModuleRecord,
	},
}

return nil
