local assert = require("@std/test/assert")
local test = require("@std/test")

local extractDocsFromSource = require("./extractDocsFromSource")
local types = require("./types")

local function extractFromFixtures(files: { [string]: string }): types.ExtractedDocs
	return extractDocsFromSource("src/init.luau", {
		readFile = function(filePath: string): string?
			return files[filePath]
		end,
		resolveModule = function(specifier: string, _fromPath: string): string?
			local normalized = specifier:gsub("^@self/", "src/"):gsub("^@root/", "src/")
			local direct = `{normalized}.luau`
			if files[direct] then
				return direct
			end
			local initFile = `{normalized}/init.luau`
			if files[initFile] then
				return initFile
			end
			return nil
		end,
	})
end

test.suite("extractDocsFromSource", function(suite)
	suite:case("extracts module doc, value export docs, categories, and source locations", function()
		local files: { [string]: string } = {
			["src/init.luau"] = [==[
local StorytellerContext = require("@root/react/StorytellerContext")
local types = require("@self/types")

--[=[
	Storyteller discovers and renders UI stories.

	@class Storyteller
]=]

export type RenderLifecycle = types.RenderLifecycle

return {
	-- Validation
	isStorybookModule = require("@self/isStorybookModule"),

	-- React
	StorytellerProvider = StorytellerContext.StorytellerProvider,
}
]==],
			["src/isStorybookModule.luau"] = [==[
--[=[
	Validates an Instance is a Storybook module.

	@tag Validation
	@within Storyteller
	@since 1.0.0
]=]
local function isStorybookModule(instance: Instance): boolean
	return instance:IsA("ModuleScript")
end

return isStorybookModule
]==],
			["src/react/StorytellerContext.luau"] = [==[
--- Provides a StorytellerStore to descendant hooks.
local function StorytellerProvider()
	return nil
end

return {
	StorytellerProvider = StorytellerProvider,
}
]==],
			["src/types.luau"] = [==[
--- Controls returned by `render` for updating or unmounting a Story.
export type RenderLifecycle = {
	unmount: () -> (),
}

return {}
]==],
		}

		local docs = extractFromFixtures(files)

		assert.that(docs.moduleDoc ~= nil)
		if docs.moduleDoc then
			assert.eq(docs.moduleDoc.description, "Storyteller discovers and renders UI stories.")
		end

		local isStorybook = docs.values.isStorybookModule
		assert.that(isStorybook ~= nil)
		assert.eq(isStorybook.category, "Validation")
		assert.that(isStorybook.location ~= nil)
		if isStorybook.location then
			assert.eq(isStorybook.location.file, "src/isStorybookModule.luau")
			assert.eq(isStorybook.location.line, 8)
		end
		assert.that(isStorybook.doc ~= nil)
		if isStorybook.doc then
			assert.eq(isStorybook.doc.description, "Validates an Instance is a Storybook module.")
			assert.eq(isStorybook.doc.since, "1.0.0")
		end

		local provider = docs.values.StorytellerProvider
		assert.that(provider ~= nil)
		assert.eq(provider.category, "React")
		assert.that(provider.location ~= nil)
		if provider.location then
			assert.eq(provider.location.file, "src/react/StorytellerContext.luau")
			assert.eq(provider.location.line, 2)
		end
		assert.that(provider.doc ~= nil)
		if provider.doc then
			assert.eq(provider.doc.description, "Provides a StorytellerStore to descendant hooks.")
		end

		local lifecycle = docs.types.RenderLifecycle
		assert.that(lifecycle ~= nil)
		assert.that(lifecycle.location ~= nil)
		if lifecycle.location then
			assert.eq(lifecycle.location.file, "src/types.luau")
			assert.eq(lifecycle.location.line, 2)
		end
		assert.that(lifecycle.doc ~= nil)
		if lifecycle.doc then
			assert.eq(lifecycle.doc.description, "Controls returned by `render` for updating or unmounting a Story.")
		end
	end)

	suite:case("marks functions carrying the Luau @deprecated attribute as deprecated", function()
		local files: { [string]: string } = {
			["src/init.luau"] = [[
return {
	legacyRender = require("@self/legacyRender"),
}
]],
			["src/legacyRender.luau"] = [[
--- Renders using the legacy API.
@deprecated
local function legacyRender() end

return legacyRender
]],
		}

		local docs = extractFromFixtures(files)
		local entry = docs.values.legacyRender

		assert.that(entry ~= nil)
		assert.that(entry.doc ~= nil)
		if entry.doc then
			assert.eq(entry.doc.description, "Renders using the legacy API.")
			assert.eq(entry.doc.deprecated, "")
		end
	end)

	suite:case("prefers an entry-level doc comment over the target module's comment", function()
		local files: { [string]: string } = {
			["src/init.luau"] = [[
return {
	--- Entry-level override.
	helper = require("@self/helper"),
}
]],
			["src/helper.luau"] = [[
--- Target module comment.
local function helper() end

return helper
]],
		}

		local docs = extractFromFixtures(files)
		local entry = docs.values.helper

		assert.that(entry ~= nil)
		assert.that(entry.doc ~= nil)
		if entry.doc then
			assert.eq(entry.doc.description, "Entry-level override.")
		end
	end)
end)
