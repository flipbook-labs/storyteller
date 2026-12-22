local renameGenerics = require("./renameGenerics")
local types = require("./types")

--[[
	Renaming a generic parameter doesn't change a type for anyone using it.
	Callers pass type arguments by position, so `Box<T> = { value: T }` and
	`Box<U> = { value: U }` are the same type. The same goes for a function's own
	generics, as in `<T>(value: T) -> T`.

	So before two types are compared, this names every generic parameter after
	where it's declared: `#0.1` is the exported type's first parameter, and `#1.2`
	is the second parameter of the outermost function that declares any. A
	function's parameters are numbered within that function, so adding a
	parameter somewhere else doesn't rename them. `formatTypeKey` then writes
	renamed types the same way, while `formatType` still writes the source names.
]]
local function canonicalizeGenerics(
	expr: types.TypeExpr,
	generics: { types.GenericParam }?
): (types.TypeExpr, { types.GenericParam })
	return renameGenerics(expr, generics, function(_param: types.GenericParam, depth: number, index: number): string
		return `#{depth}.{index}`
	end)
end

return canonicalizeGenerics
