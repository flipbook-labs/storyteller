local ModuleLoader = require("@pkg/ModuleLoader")
local Sift = require("@pkg/Sift")

local constants = require("@root/constants")
local describeLoadError = require("@root/describeLoadError")
local excludeFromCharmFreeze = require("@root/stores/excludeFromCharmFreeze")
local loadStorybookModule = require("@root/loadStorybookModule")
local migrateControlsSchema = require("@root/controls/migrateControlsSchema")
local migrateLegacyPackages = require("@root/migrateLegacyPackages")
local types = require("@root/types")
local validateStoryDefinitionSource = require("@root/validation/validateStoryDefinitionSource")
local validateStoryModuleSource = require("@root/validation/validateStoryModuleSource")

type LoadedStory<T> = types.LoadedStory<T>
type LoadedStorybook = types.LoadedStorybook
type ModuleLoader = ModuleLoader.ModuleLoader
type StoryControlsSchema = types.StoryControlsSchema
type StoryDefinitionSource = types.StoryDefinitionSource
type StoryGroupSource = types.StoryGroupSource
type StoryProps = types.StoryProps
type UnknownDict = types.UnknownDict

export type LoadedStoryModuleData<T> = {
	name: string,
	stories: { LoadedStory<T> },
}

-- A Story entry after validation and defaults inheritance.
type NormalizedStory = {
	id: string,
	name: string,
	story: unknown,
	summary: string?,
	controls: UnknownDict?,
	packages: UnknownDict?,
	props: UnknownDict?,
	journeys: UnknownDict?,
	--[[
		Every field the Story source defines, copied onto the loaded Story so
		Storybook middleware such as `mapDefinition` can read custom fields.
		This passthrough is not a supported contract and may be removed, so
		don't build features on it. Fields Storyteller supports belong in the
		typed fields above.
	]]
	legacyPassthroughFields: UnknownDict,
}

type NormalizedStoryModule = {
	name: string,
	stories: { NormalizedStory },
}

local function mergeOrNil(defaults: UnknownDict?, overrides: UnknownDict?): UnknownDict?
	if defaults == nil and overrides == nil then
		return nil
	end
	return Sift.Dictionary.merge(defaults, overrides) :: UnknownDict
end

--[[
	Parses one entry of a Story group's `stories`. Entries that are not tables are
	shorthand for `{ story = entry }`.

	`fallbackDescription` identifies the entry when it has no usable id or name,
	such as `at index 2` for an array entry.
]]
local function parseStoryEntry(
	entry: unknown,
	storyModule: ModuleScript,
	fallbackDescription: string
): StoryDefinitionSource
	local definition: unknown = if typeof(entry) == "table" then entry else { story = entry }
	local problem = validateStoryDefinitionSource(definition)
	if problem then
		local fields = definition :: UnknownDict
		local label = fields.id or fields.name
		local description = if typeof(label) == "string" then `"{label}"` else fallbackDescription
		error(
			`Story {description} is malformed. Check the source of {storyModule:GetFullName()} and make sure its `
				.. `properties are correct. Error: {problem}`,
			0
		)
	end
	-- The schema check above guarantees this shape.
	return definition :: StoryDefinitionSource
end

local function inheritDefaults(
	entry: StoryDefinitionSource,
	defaults: StoryGroupSource?,
	id: string,
	name: string
): NormalizedStory
	local source = Sift.Dictionary.merge(defaults, entry, { stories = Sift.None }) :: UnknownDict
	return {
		id = id,
		name = name,
		story = entry.story,
		summary = entry.summary or (defaults and defaults.summary),
		controls = mergeOrNil(defaults and defaults.controls, entry.controls),
		-- Legacy fields such as `react` migrate into `packages`. That migration is
		-- supported and does not depend on `legacyPassthroughFields`.
		packages = mergeOrNil(defaults and defaults.packages, entry.packages) or migrateLegacyPackages(source),
		props = mergeOrNil(defaults and defaults.props, entry.props),
		journeys = mergeOrNil(defaults and defaults.journeys, entry.journeys),
		-- Legacy package fields stay out of the passthrough, because they point
		-- at library tables that Charm would freeze outside `packages`.
		legacyPassthroughFields = Sift.Dictionary.removeKeys(source, table.unpack(constants.LEGACY_PACKAGE_FIELDS)),
	}
end

local function normalizeStoryModule(requiredStory: unknown, storyModule: ModuleScript): NormalizedStoryModule
	local moduleName = storyModule.Name:gsub(constants.STORY_NAME_PATTERN, "")

	-- Hoarcekat Stories are a bare function that mounts into the container and
	-- returns a cleanup callback. They manage their own rendering, so they get
	-- empty packages instead of inheriting the Storybook's.
	if typeof(requiredStory) == "function" then
		local callback = requiredStory :: (container: Instance, props: StoryProps) -> unknown
		return {
			name = moduleName,
			stories = {
				{
					id = "default",
					name = moduleName,
					story = function(props: StoryProps)
						return callback(props.container :: Instance, props)
					end,
					packages = {},
					legacyPassthroughFields = {},
				},
			},
		}
	end

	local problem = validateStoryModuleSource(requiredStory)
	if problem then
		error(
			`Story is malformed. Check the source of {storyModule:GetFullName()} and make sure its properties are `
				.. `correct. Error: {problem}`,
			0
		)
	end

	-- The schema check above guarantees a table matching one of the Story
	-- module shapes, and the checks below decide which one.
	local fields = requiredStory :: UnknownDict
	if fields.story ~= nil and fields.stories ~= nil then
		error("Story is malformed. A Story module cannot define both `story` and `stories`", 0)
	end

	if fields.stories == nil then
		local definition = requiredStory :: StoryDefinitionSource
		local id = definition.id or definition.name or "default"
		return {
			name = moduleName,
			stories = { inheritDefaults(definition, nil, id, definition.name or moduleName) },
		}
	end

	local group = requiredStory :: StoryGroupSource
	local normalized: { NormalizedStory } = {}

	if Sift.Array.is(group.stories) then
		local seenNames: { [string]: boolean } = {}
		for index, entry in group.stories do
			local fallback = tostring(index)
			local definition = parseStoryEntry(entry, storyModule, `at index {index}`)
			if definition.id == nil and definition.name ~= nil then
				if seenNames[definition.name] then
					error(
						`Story is malformed. Two Stories named "{definition.name}" collide. Rename one Story or give them distinct `
							.. "`id` values. Source: "
							.. storyModule:GetFullName(),
						0
					)
				end
				seenNames[definition.name] = true
			end
			local id = definition.id or definition.name or fallback
			table.insert(normalized, inheritDefaults(definition, group, id, definition.name or fallback))
		end
	else
		local keys: { string } = {}
		for key in group.stories do
			if typeof(key) ~= "string" then
				error("Story is malformed. `stories` must be an array or a dictionary with string keys", 0)
			end
			table.insert(keys, key)
		end

		table.sort(keys, function(a: string, b: string)
			local lowerA, lowerB = a:lower(), b:lower()
			return if lowerA == lowerB then a < b else lowerA < lowerB
		end)
		for _, key in keys do
			local definition = parseStoryEntry(group.stories[key], storyModule, `"{key}"`)
			table.insert(normalized, inheritDefaults(definition, group, definition.id or key, definition.name or key))
		end
	end

	if #normalized == 0 then
		error("Story is malformed. `stories` must contain at least one story", 0)
	end

	local seenIds: { [string]: boolean } = {}
	for _, story in normalized do
		if seenIds[story.id] then
			error(`Story is malformed. Story id "{story.id}" is duplicated in {storyModule:GetFullName()}`, 0)
		end
		seenIds[story.id] = true
	end

	return {
		name = group.name or moduleName,
		stories = normalized,
	}
end

--[[
	Loads the Storybook module, then the story module, through the same
	loader. Modules loaded through one loader share its `_G`, so the story
	sees whatever the Storybook set up there. When the Storybook fails to
	load, its error is dropped, and the stories get `storybook` as the caller
	passed it.

	A caller that has already loaded the Storybook through `providedLoader`
	passes `storybookLoaded`, and `storybook` is then used as it is.
	ModuleLoader doesn't cache a module that throws, so loading a broken
	Storybook again here would run it a second time.
]]
local function loadStoryModuleData<T>(
	storyModule: ModuleScript,
	storybook: LoadedStorybook,
	providedLoader: ModuleLoader?,
	storybookLoaded: boolean?
): LoadedStoryModuleData<T>
	local loader = providedLoader or ModuleLoader.createModuleLoader()

	local loadedStorybook = storybook
	if not storybookLoaded then
		pcall(function()
			loadedStorybook = loadStorybookModule(storybook.source, loader)
		end)
	end

	local requiredStory: unknown
	local success, err = pcall(function()
		requiredStory = loader.require(storyModule)
	end)
	if not success then
		error(`Failed to load story {storyModule:GetFullName()}. Error: {describeLoadError(loader, err)}`)
	end

	local storyModuleData = normalizeStoryModule(requiredStory, storyModule)
	local loadedStories: { LoadedStory<T> } = {}

	for _, normalizedStory in storyModuleData.stories do
		local controls = normalizedStory.controls :: StoryControlsSchema?
		if controls then
			controls = migrateControlsSchema(controls)
		end

		local packages = normalizedStory.packages or loadedStorybook.packages
		if packages then
			--[[
				Hosts keep loaded stories in Charm state, which deep-freezes
				everything it can reach in Studio, but skips tables that have a
				metatable. The story's packages are foreign module exports that
				must stay mutable, so freezing has to stop here
				(flipbook-labs/storyteller#100).

				The clone matters: `packages` can be the storybook's table, which
				other stories share, so we must not attach a metatable in place.
			]]
			packages = table.clone(packages)
			excludeFromCharmFreeze(packages)
		end

		local loadedStory: LoadedStory<T> = {
			id = normalizedStory.id,
			name = normalizedStory.name,
			storybook = loadedStorybook,
			source = storyModule,
			story = normalizedStory.story :: T | (props: StoryProps) -> T,
			packages = packages,
			summary = normalizedStory.summary,
			controls = controls,
			props = normalizedStory.props,
			journeys = normalizedStory.journeys,
		}
		table.insert(
			loadedStories,
			Sift.Dictionary.merge(normalizedStory.legacyPassthroughFields, loadedStory) :: LoadedStory<T>
		)
	end

	return {
		name = storyModuleData.name,
		stories = loadedStories,
	}
end

return loadStoryModuleData
