local assert = require("@std/test/assert")
local test = require("@std/test")

local enums = require("./enums")
local parseAnnotatedExports = require("./parseAnnotatedExports")

local ExportKind = enums.ExportKind

test.suite("parseAnnotatedExports", function(suite)
	suite:case("extracts resolved function, enum, and generic exports from luau-lsp --annotate output", function()
		local annotated = [[
local API:{ControlType:{Boolean:'Boolean',String:'String'},loadStoryModule:<T>(storyModule:ModuleScript,storybook:LoadedStorybook)->(LoadedStory<T>),render:<T>(container:Instance,story:LoadedStory<T>)->(RenderLifecycle)}=require('@root/init')
return API
]]

		local exports, warnings = parseAnnotatedExports(annotated, "API")

		assert.eq(#warnings, 0)
		assert.that(exports.ControlType ~= nil)
		assert.eq(exports.ControlType.signature, '{ Boolean: "Boolean", String: "String" }')
		assert.that(exports.loadStoryModule ~= nil)
		assert.eq(
			exports.loadStoryModule.signature,
			"<T>(storyModule: ModuleScript, storybook: LoadedStorybook) -> LoadedStory<T>"
		)
		assert.that(exports.render ~= nil)
		assert.eq(exports.render.signature, "<T>(container: Instance, story: LoadedStory<T>) -> RenderLifecycle")
	end)

	suite:case("warns and skips exports that resolve to Unifiable<Error> or any", function()
		local annotated = [[
local API:{good:(value:string)->(boolean),broken:Unifiable<Error>,dynamic:any}=require('@root/init')
return API
]]

		local exports, warnings = parseAnnotatedExports(annotated, "API")

		assert.that(exports.good ~= nil)
		assert.eq(exports.broken, nil)
		assert.eq(exports.dynamic, nil)
		assert.eq(#warnings, 2)
		for _, warning in warnings do
			assert.eq(warning.exportKind, ExportKind.Value)
			assert.that(warning.exportName == "broken" or warning.exportName == "dynamic")
		end
	end)

	suite:case("warns when the module return itself cannot be resolved to a table", function()
		local annotated = [[
local API:any=require('@root/init')
return API
]]

		local exports, warnings = parseAnnotatedExports(annotated, "API")

		assert.eq(next(exports), nil)
		assert.eq(#warnings, 1)
		assert.eq(warnings[1].exportKind, ExportKind.Value)
		assert.eq(warnings[1].exportName, nil)
	end)
end)
