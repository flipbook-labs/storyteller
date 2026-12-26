local expect = require("@std/test/assert")
local test = require("@std/test")

local enums = require("./enums")
local probeValueExports = require("./probeValueExports")
local types = require("./types")

local TypeTag = enums.TypeTag

test.case("isolates failing exports with binary splitting while resolving healthy ones", function()
	local calls = 0
	local failing = {
		StoryContainer = true,
		StorytellerProvider = true,
	}

	local exports, warnings = probeValueExports({
		"ControlType",
		"StoryContainer",
		"StorytellerProvider",
		"findStoryModules",
		"mountStory",
	}, function(batch: { string }): { [string]: types.TypeExpr }?
		calls += 1
		for _, name in batch do
			if failing[name] then
				return nil
			end
		end
		local result: { [string]: types.TypeExpr } = {}
		for _, name in batch do
			result[name] = {
				tag = TypeTag.Reference,
				name = "string",
			}
		end
		return result
	end)

	expect.eq(exports.ControlType ~= nil, true)
	expect.eq(exports.findStoryModules ~= nil, true)
	expect.eq(exports.mountStory ~= nil, true)
	expect.eq(exports.StoryContainer, nil)
	expect.eq(exports.StorytellerProvider, nil)
	expect.eq(#warnings, 2)
	expect.eq(warnings[1].exportName, "StoryContainer")
	expect.eq(warnings[2].exportName, "StorytellerProvider")
	expect.eq(calls > 1, true)
end)

test.case("warns when an export resolves to any", function()
	local exports, warnings = probeValueExports({
		"good",
		"bad",
	}, function(): { [string]: types.TypeExpr }?
		return {
			good = {
				tag = TypeTag.Reference,
				name = "number",
			},
			bad = {
				tag = TypeTag.Reference,
				name = "any",
			},
		}
	end)

	expect.eq(exports.good ~= nil, true)
	expect.eq(exports.bad, nil)
	expect.eq(#warnings, 1)
	expect.eq(warnings[1].exportName, "bad")
end)
