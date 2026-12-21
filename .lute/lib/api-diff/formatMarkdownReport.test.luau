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

test.suite("formatMarkdownReport and serializeJson", function(suite)
	suite:case("groups changes into breaking, additive, and non-breaking sections", function()
		local report: types.ApiDiffReport = {
			schemaVersion = 1,
			baselineRef = "v1.17.0",
			currentRef = "HEAD",
			entryModule = "src/init.luau",
			recommendedBump = BumpKind.Major,
			hasBreakingChanges = true,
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

		assert.strContains(markdown, "v1.17.0")
		assert.strContains(markdown, "major")
		assert.strContains(markdown, "Breaking changes")
		assert.strContains(markdown, "Story.controls")
		assert.strContains(markdown, "Additions")
		assert.strContains(markdown, "loadStories")
		assert.strContains(markdown, "Warnings")
		assert.strContains(markdown, "dynamicExport")
	end)

	suite:case("renders an unchanged message when there are no API differences", function()
		local report: types.ApiDiffReport = {
			schemaVersion = 1,
			baselineRef = "v1.17.0",
			currentRef = "HEAD",
			entryModule = "src/init.luau",
			recommendedBump = BumpKind.None,
			hasBreakingChanges = false,
			changes = {},
			noLongerResolved = {},
			warnings = {},
		}

		local markdown = formatMarkdownReport(report)

		assert.strContains(markdown, "No public API changes")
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

		assert.eq(markdown:find("No public API changes detected", 1, true), nil)
		assert.strContains(markdown, "could not be compared")
		assert.strContains(markdown, "render is unresolved")
	end)
end)
