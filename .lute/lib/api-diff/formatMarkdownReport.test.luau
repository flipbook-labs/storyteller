local assert = require("@std/test/assert")
local test = require("@std/test")

local enums = require("./enums")
local formatMarkdownReport = require("./formatMarkdownReport")
local serializeJson = require("./serializeJson")
local types = require("./types")

local BumpKind = enums.BumpKind
local ChangeKind = enums.ChangeKind
local ExportKind = enums.ExportKind
local Severity = enums.Severity

local function makeReport(changes: { types.ApiChange }, noLongerResolved: { types.ExportRef }?): types.ApiDiffReport
	local hasBreakingChanges = false
	local hasBreakingTypeChanges = false
	for _, change in changes do
		if change.severity == Severity.Breaking then
			if change.exportKind == ExportKind.Type then
				hasBreakingTypeChanges = true
			else
				hasBreakingChanges = true
			end
		end
	end
	return {
		schemaVersion = 1,
		baselineRef = "v1.17.0",
		currentRef = "abc1234",
		entryModule = "src/init.luau",
		recommendedBump = if hasBreakingChanges then BumpKind.Major else BumpKind.Minor,
		hasBreakingChanges = hasBreakingChanges,
		hasBreakingTypeChanges = hasBreakingTypeChanges,
		changes = changes,
		noLongerResolved = noLongerResolved or {},
		warnings = {},
	}
end

local loadChange: types.ApiChange = {
	exportKind = ExportKind.Value,
	changeKind = ChangeKind.Modified,
	severity = Severity.Breaking,
	path = "load(id)",
	message = "Changed type",
	before = "string | number",
	after = "Id<string>",
}

local newExport: types.ApiChange = {
	exportKind = ExportKind.Type,
	changeKind = ChangeKind.Added,
	severity = Severity.Additive,
	path = "Id",
	message = 'Added exported type "Id"',
	after = "T | number",
	declaration = "export type Id<T> = T | number",
}

test.suite("formatMarkdownReport and serializeJson", function(suite)
	suite:case("puts changes that read the same in one row and escapes pipes", function()
		local unloadChange = table.clone(loadChange)
		unloadChange.path = "unload(id)"

		local markdown = formatMarkdownReport(makeReport({ loadChange, unloadChange }))

		assert.strContains(markdown, "2 breaking changes")
		assert.strContains(
			markdown,
			"| `load(id)`<br>`unload(id)` | Changed type | `string \\| number` | `Id<string>` |"
		)
	end)

	suite:case("escapes types in a message so GitHub doesn't read them as HTML", function()
		local change = table.clone(loadChange)
		change.message = "Removed union member(s): Id<string>"

		local markdown = formatMarkdownReport(makeReport({ change }))

		assert.strContains(markdown, "Removed union member(s): Id&lt;string>")
	end)

	suite:case("shows new exports as Luau, closed only when something breaks", function()
		local additive = formatMarkdownReport(makeReport({ newExport }))
		local breaking = formatMarkdownReport(makeReport({ newExport, loadChange }))

		assert.strContains(additive, "<details open>\n<summary>✨ <b>1 new export</b></summary>")
		assert.strContains(additive, "```luau\nexport type Id<T> = T | number\n```")
		assert.strContains(breaking, "<details>\n<summary>✨ <b>1 new export</b></summary>")
	end)

	suite:case("shows a removed export under breaking changes", function()
		local markdown = formatMarkdownReport(makeReport({
			{
				exportKind = ExportKind.Value,
				changeKind = ChangeKind.Removed,
				severity = Severity.Breaking,
				path = "load",
				message = 'Removed value export "load"',
				before = "() -> ()",
				declaration = "load: () -> ()",
			},
		}))

		assert.strContains(markdown, "**1 removed export**\n\n```luau\nload: () -> ()\n```")
	end)

	suite:case(
		"surfaces exports that can't be checked anymore uncollapsed near the bottom without admonitions",
		function()
			local markdown = formatMarkdownReport(makeReport({ loadChange }, {
				{
					exportKind = ExportKind.Value,
					name = "render",
				},
			}))

			assert.eq(markdown:find("> [!CAUTION]", 1, true), nil)
			assert.eq(markdown:find("> [!WARNING]", 1, true), nil)
			assert.eq(markdown:find("🙈", 1, true), nil)
			assert.strContains(markdown, "### 🔍 Exports that can't be checked anymore")
			assert.strContains(markdown, "`render` resolved in `v1.17.0` but couldn't be resolved in `abc1234`")

			local breakingAt = markdown:find("### 💥 Breaking changes", 1, true)
			local uncheckedAt = markdown:find("### 🔍 Exports that can't be checked anymore", 1, true)
			assert.that(breakingAt ~= nil and uncheckedAt ~= nil and uncheckedAt > breakingAt)
		end
	)

	suite:case("surfaces breaking type changes without prescriptive bump admonitions", function()
		local report: types.ApiDiffReport = {
			schemaVersion = 1,
			baselineRef = "v1.17.0",
			currentRef = "HEAD",
			entryModule = "src/init.luau",
			recommendedBump = BumpKind.Minor,
			hasBreakingChanges = false,
			hasBreakingTypeChanges = true,
			changes = {
				{
					exportKind = ExportKind.Type,
					changeKind = ChangeKind.Modified,
					severity = Severity.Breaking,
					path = "Story.controls",
					message = "Property became required",
					before = "StoryControlsSchema?",
					after = "StoryControlsSchema",
				},
				{
					exportKind = ExportKind.Type,
					changeKind = ChangeKind.Removed,
					severity = Severity.Breaking,
					path = "LegacyStory",
					message = 'Removed exported type "LegacyStory"',
					before = "{ name: string }",
					declaration = "export type LegacyStory = { name: string }",
				},
				{
					exportKind = ExportKind.Value,
					changeKind = ChangeKind.Added,
					severity = Severity.Additive,
					path = "loadStories",
					message = "Added value export",
					after = "(module: ModuleScript) -> ()",
				},
			},
			noLongerResolved = {},
			warnings = {
				{
					exportName = "dynamicExport",
					message = "Could not resolve dynamic export type",
				},
			},
		}

		local markdown = formatMarkdownReport(report)

		assert.strContains(markdown, "2 breaking type changes, 1 compatible change")
		assert.eq(markdown:find("> [!CAUTION]", 1, true), nil)
		assert.eq(markdown:find("> [!WARNING]", 1, true), nil)
		assert.eq(markdown:find("> [!TIP]", 1, true), nil)
		assert.eq(markdown:find("version bump", 1, true), nil)
		assert.strContains(markdown, "### ⚠️ Breaking type changes")
		assert.eq(markdown:find("### 💥 Breaking changes", 1, true), nil)
		assert.strContains(markdown, "Story.controls")
		assert.strContains(
			markdown,
			"**1 removed type export**\n\n```luau\nexport type LegacyStory = { name: string }\n```"
		)
		assert.strContains(markdown, "1 compatible change")
		assert.strContains(markdown, "loadStories")
		assert.strContains(markdown, "couldn't be compared")
		assert.strContains(markdown, "dynamicExport")
	end)

	suite:case("separates breaking value changes from breaking type changes when both exist", function()
		local typeChange: types.ApiChange = {
			exportKind = ExportKind.Type,
			changeKind = ChangeKind.Modified,
			severity = Severity.Breaking,
			path = "BooleanControl.type",
			message = "Changed type",
			before = "ControlType",
			after = '"Boolean"',
		}

		local markdown = formatMarkdownReport(makeReport({ loadChange, typeChange, newExport }))

		assert.strContains(markdown, "1 breaking change, 1 breaking type change, 1 compatible change")
		assert.eq(markdown:find("> [!CAUTION]", 1, true), nil)
		assert.eq(markdown:find("version bump", 1, true), nil)
		assert.strContains(markdown, "### 💥 Breaking changes")
		assert.strContains(markdown, "### ⚠️ Breaking type changes")
		assert.strContains(markdown, "load(id)")
		assert.strContains(markdown, "BooleanControl.type")
		assert.strContains(markdown, "<details>\n<summary>✨ <b>1 new export</b></summary>")
	end)

	suite:case("renders an unchanged message when there are no API differences", function()
		local report: types.ApiDiffReport = {
			schemaVersion = 1,
			baselineRef = "v1.17.0",
			currentRef = "HEAD",
			entryModule = "src/init.luau",
			recommendedBump = BumpKind.None,
			hasBreakingChanges = false,
			hasBreakingTypeChanges = false,
			changes = {},
			noLongerResolved = {},
			warnings = {},
		}

		local markdown = formatMarkdownReport(report)

		assert.strContains(markdown, "no changes.")
	end)

	suite:case("serializes empty maps in ApiSurface IR as JSON objects rather than arrays", function()
		local surface: types.ApiSurface = {
			schemaVersion = 1,
			entryModule = "src/init.luau",
			ref = "HEAD",
			values = {},
			types = {},
			noLongerResolved = {},
			warnings = {},
		}

		local encoded = serializeJson(surface, false)

		assert.strContains(encoded, '"values":{}')
		assert.strContains(encoded, '"types":{}')
		assert.strContains(encoded, '"warnings":[]')
	end)

	suite:case("doesn't claim the API is unchanged when some exports could not be compared", function()
		local markdown = formatMarkdownReport({
			schemaVersion = 1,
			baselineRef = "v1.0.0",
			currentRef = "HEAD",
			entryModule = "src/init.luau",
			recommendedBump = BumpKind.None,
			hasBreakingChanges = false,
			hasBreakingTypeChanges = false,
			changes = {},
			noLongerResolved = {},
			warnings = {
				{
					exportKind = ExportKind.Value,
					exportName = "render",
					message = "render is unresolved",
				},
			},
		})

		assert.eq(markdown:find("no changes.", 1, true), nil)
		assert.strContains(markdown, "some exports couldn't be compared")
		assert.strContains(markdown, "render is unresolved")
	end)
end)
