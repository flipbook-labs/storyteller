local assert = require("@std/test/assert")
local parser = require("@std/syntax/parser")
local syntaxTypes = require("@std/syntax/types")
local test = require("@std/test")

local enums = require("./enums")
local formatDeclaration = require("./formatDeclaration")
local parseTypeNode = require("./parseTypeNode")
local types = require("./types")

local ExportKind = enums.ExportKind

local function parseTypeText(typeText: string): types.TypeExpr
	local result = parser.parse(`type T = {typeText}`)
	local stmt = result.root.statements[1] :: syntaxTypes.CstStatTypeAlias
	return parseTypeNode(stmt.type)
end

test.suite("formatDeclaration", function(suite)
	suite:case("writes short types with their generics, and short values, on one line", function()
		local generics: { types.GenericParam } = {
			{
				name = "T",
				isPack = false,
			},
		}

		assert.eq(
			formatDeclaration(ExportKind.Type, "Story", parseTypeText("{ story: T }"), generics),
			"export type Story<T> = { story: T }"
		)
		assert.eq(formatDeclaration(ExportKind.Value, "render", parseTypeText("() -> ()")), "render: () -> ()")
	end)

	suite:case("splits a long table or union over several lines", function()
		local longTable = parseTypeText("{ firstProperty: { nested: string }, secondProperty: string, third: number }")
		local longUnion = parseTypeText('"FirstLongMember" | "SecondLongMember" | "ThirdLongMember"')

		assert.eq(
			formatDeclaration(ExportKind.Type, "Record", longTable),
			"export type Record = {\n\tfirstProperty: { nested: string },\n\tsecondProperty: string,\n\tthird: number,\n}"
		)
		assert.eq(
			formatDeclaration(ExportKind.Type, "Priority", longUnion),
			'export type Priority =\n\t| "FirstLongMember"\n\t| "SecondLongMember"\n\t| "ThirdLongMember"'
		)
	end)
end)
