local assert = require("@std/test/assert")
local test = require("@std/test")

local checkChangewriteGate = require("./checkChangewriteGate")

test.suite("checkChangewriteGate", function(suite)
	suite:case("denies breaking changes when no Changewrite entry marks major or breaking", function()
		local result = checkChangewriteGate({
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
		})

		assert.eq(result.isAllowed, false)
		assert.eq(#result.matchingEntries, 0)
	end)

	suite:case("allows breaking changes when an entry declares bump = major", function()
		local result = checkChangewriteGate({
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
		local result = checkChangewriteGate({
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
		local result = checkChangewriteGate({
			["README.md"] = 'bump = "major"',
		})

		assert.eq(result.isAllowed, false)
		assert.eq(#result.matchingEntries, 0)
	end)
end)
