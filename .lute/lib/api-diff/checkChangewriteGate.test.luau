local assert = require("@std/test/assert")
local test = require("@std/test")

local checkChangewriteGate = require("./checkChangewriteGate")
local enums = require("./enums")
local types = require("./types")

local BumpKind = enums.BumpKind
local ExportKind = enums.ExportKind

local breakingValueReport: types.ApiDiffReport = {
	schemaVersion = 1,
	baselineRef = "v1.17.0",
	currentRef = "HEAD",
	entryModule = "src/init.luau",
	recommendedBump = BumpKind.Major,
	hasBreakingChanges = true,
	hasBreakingTypeChanges = false,
	changes = {},
	noLongerResolved = {},
	warnings = {},
}

local breakingTypeReport: types.ApiDiffReport = {
	schemaVersion = 1,
	baselineRef = "v1.17.0",
	currentRef = "HEAD",
	entryModule = "src/init.luau",
	recommendedBump = BumpKind.Minor,
	hasBreakingChanges = false,
	hasBreakingTypeChanges = true,
	changes = {},
	noLongerResolved = {},
	warnings = {},
}

local nonBreakingEntries = {
	["add-feature.luau"] = [[
return {
	bump = "minor",
	category = "Features",
	kind = "controls",
	summary = "Add a new control.",
}
]],
	["fix-bug.luau"] = [[
return {
	bump = "patch",
	category = "Fixes",
	kind = "loading",
	summary = "Fix a reload bug.",
}
]],
}

test.suite("checkChangewriteGate", function(suite)
	suite:case("denies breaking value changes when no Changewrite entry marks major or breaking", function()
		local result = checkChangewriteGate(breakingValueReport, nonBreakingEntries)

		assert.eq(result.isAllowed, false)
		assert.eq(#result.matchingEntries, 0)
		assert.eq(#result.unresolvedValues, 0)
	end)

	suite:case("allows breaking type changes without a major or breaking Changewrite entry", function()
		local result = checkChangewriteGate(breakingTypeReport, nonBreakingEntries)

		assert.eq(result.isAllowed, true)
		assert.eq(#result.matchingEntries, 0)
		assert.eq(#result.unresolvedValues, 0)
	end)

	suite:case("denies unresolved value exports without a major or breaking Changewrite entry", function()
		local report: types.ApiDiffReport = {
			schemaVersion = 1,
			baselineRef = "v1.17.0",
			currentRef = "HEAD",
			entryModule = "src/init.luau",
			recommendedBump = BumpKind.None,
			hasBreakingChanges = false,
			hasBreakingTypeChanges = false,
			changes = {},
			noLongerResolved = {
				{
					exportKind = ExportKind.Value,
					name = "StoryContainer",
				},
				{
					exportKind = ExportKind.Type,
					name = "Control",
				},
			},
			warnings = {},
		}
		local result = checkChangewriteGate(report, nonBreakingEntries)

		assert.eq(result.isAllowed, false)
		assert.eq(#result.unresolvedValues, 1)
		assert.eq(result.unresolvedValues[1], "StoryContainer")
	end)

	suite:case("allows unresolved type exports without a major or breaking Changewrite entry", function()
		local report: types.ApiDiffReport = {
			schemaVersion = 1,
			baselineRef = "v1.17.0",
			currentRef = "HEAD",
			entryModule = "src/init.luau",
			recommendedBump = BumpKind.None,
			hasBreakingChanges = false,
			hasBreakingTypeChanges = false,
			changes = {},
			noLongerResolved = {
				{
					exportKind = ExportKind.Type,
					name = "Control",
				},
			},
			warnings = {},
		}
		local result = checkChangewriteGate(report, nonBreakingEntries)

		assert.eq(result.isAllowed, true)
		assert.eq(#result.matchingEntries, 0)
		assert.eq(#result.unresolvedValues, 0)
	end)

	suite:case("allows breaking changes when an entry declares bump = major", function()
		local result = checkChangewriteGate(breakingValueReport, {
			["remove-legacy-api.luau"] = [[
return {
	bump = "major",
	category = "Changes",
	kind = "loading",
	summary = "Remove loadStoryModule.",
}
]],
		})

		assert.eq(result.isAllowed, true)
		assert.eq(#result.matchingEntries, 1)
		assert.eq(result.matchingEntries[1], "remove-legacy-api.luau")
	end)

	suite:case("allows breaking changes when an entry carries the breaking flag", function()
		local result = checkChangewriteGate(breakingValueReport, {
			["require-controls.luau"] = [[
return {
	bump = "minor",
	category = "Changes",
	kind = "controls",
	flags = { "Breaking" },
	summary = "Require controls on stories.",
}
]],
		})

		assert.eq(result.isAllowed, true)
		assert.eq(#result.matchingEntries, 1)
		assert.eq(result.matchingEntries[1], "require-controls.luau")
	end)

	suite:case("ignores non-luau files such as README.md", function()
		local result = checkChangewriteGate(breakingValueReport, {
			["README.md"] = 'bump = "major"',
		})

		assert.eq(result.isAllowed, false)
		assert.eq(#result.matchingEntries, 0)
	end)
end)
