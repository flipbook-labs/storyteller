local expect = require("@std/test/assert")
local test = require("@std/test")

local extractExportNamesFromSource = require("./extractExportNamesFromSource")

test.case("extracts sorted export names from a returned table literal", function()
	local source = [[
local helper = require("@self/helper")

return {
	zeta = helper.zeta,
	alpha = require("@self/alpha"),
	["beta-key"] = 123,
}
]]

	expect.eq(extractExportNamesFromSource(source), {
		"alpha",
		"beta-key",
		"zeta",
	})
end)

test.case("follows a returned local table variable", function()
	local source = [[
local exports = {
	mountStory = require("@self/mountStory"),
	findStoryModules = require("@self/findStoryModules"),
}

return exports
]]

	expect.eq(extractExportNamesFromSource(source), {
		"findStoryModules",
		"mountStory",
	})
end)

test.case("returns nil when the module does not return a table", function()
	expect.eq(extractExportNamesFromSource("return function() end\n"), nil)
end)
