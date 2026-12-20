local assert = require("@std/test/assert")
local parser = require("@std/syntax/parser")
local syntaxTypes = require("@std/syntax/types")
local test = require("@std/test")

local enums = require("./enums")
local formatType = require("./formatType")
local parseTypeNode = require("./parseTypeNode")

local TypeTag = enums.TypeTag

local function parseTypeText(typeText: string)
	local result = parser.parse(`type T = {typeText}`)
	local stmt = result.root.statements[1] :: syntaxTypes.CstStatTypeAlias
	return parseTypeNode(stmt.type)
end

test.suite("parseTypeNode and formatType", function(suite)
	suite:case("normalizes T? and T | nil to the same optional representation", function()
		local shorthand = parseTypeText("string?")
		local explicitUnion = parseTypeText("string | nil")
		local reversedUnion = parseTypeText("nil | string")

		assert.eq(shorthand.tag, TypeTag.Optional)
		assert.eq(formatType(shorthand), "string?")
		assert.eq(formatType(explicitUnion), "string?")
		assert.eq(formatType(reversedUnion), "string?")
	end)

	suite:case("normalizes union member ordering and flattens nested groups", function()
		local first = parseTypeText('("Dark" | "Light")')
		local second = parseTypeText("'Light' | 'Dark'")

		assert.eq(first.tag, TypeTag.Union)
		assert.eq(formatType(first), '"Dark" | "Light"')
		assert.eq(formatType(second), '"Dark" | "Light"')
	end)

	suite:case("parses table properties, access modifiers, and indexers", function()
		local tbl = parseTypeText("{ read id: string, count: number?, [string]: boolean }")

		assert.eq(tbl.tag, TypeTag.Table)
		assert.that(tbl.properties ~= nil)
		assert.that(tbl.indexer ~= nil)
		if tbl.properties then
			assert.eq(tbl.properties.id.access, "read")
			assert.eq(formatType(tbl.properties.id.type), "string")
			assert.eq(formatType(tbl.properties.count.type), "number?")
		end
		if tbl.indexer then
			assert.eq(formatType(tbl.indexer.key), "string")
			assert.eq(formatType(tbl.indexer.value), "boolean")
		end
		assert.eq(formatType(tbl), "{ [string]: boolean, count: number?, read id: string }")
	end)

	suite:case("parses generic functions with named params and multi-returns", function()
		local fn = parseTypeText("<T>(module: ModuleScript, storybook: LoadedStorybook) -> (LoadedStory<T>?, string?)")

		assert.eq(fn.tag, TypeTag.Function)
		assert.eq(formatType(fn), "<T>(module: ModuleScript, storybook: LoadedStorybook) -> (LoadedStory<T>?, string?)")
	end)

	suite:case("parses array and intersection types", function()
		local intersection = parseTypeText("{ items: { string } } & SelectOptions")

		assert.eq(intersection.tag, TypeTag.Intersection)
		assert.eq(formatType(intersection), "SelectOptions & { items: { string } }")
	end)
end)
