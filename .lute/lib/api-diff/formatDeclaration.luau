local enums = require("./enums")
local formatGenerics = require("./formatGenerics")
local formatType = require("./formatType")
local types = require("./types")

local ExportKind = enums.ExportKind

-- When a declaration is longer than this and its type is a table or a union, that
-- type is split over several lines. It saves scrolling sideways in a code block.
local MAX_LINE_LENGTH = 80

--[[
	Writes a whole export as Luau. A type is written as its declaration, like
	`export type Story<T> = { story: T }`. A value is written like a property of the
	module, such as `render: () -> ()`.
]]
local function formatDeclaration(
	exportKind: types.ExportKind,
	name: string,
	exportedType: types.TypeExpr,
	generics: { types.GenericParam }?
): string
	local prefix = if exportKind == ExportKind.Type
		then `export type {name}{formatGenerics(generics, formatType)} =`
		else `{name}:`

	local line = `{prefix} {formatType(exportedType)}`
	if #line <= MAX_LINE_LENGTH then
		return line
	end

	local isUnion = exportedType.tag == enums.TypeTag.Union
	return `{prefix}{if isUnion then "" else " "}{formatType(exportedType, true)}`
end

return formatDeclaration
