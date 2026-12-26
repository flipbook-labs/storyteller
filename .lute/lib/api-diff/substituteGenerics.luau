local mapTypeReferences = require("./mapTypeReferences")
local renameGenerics = require("./renameGenerics")
local types = require("./types")

--[[
	Fills in an alias's generic parameters. `bindings` maps each parameter's name to
	the type it stands for, so with `T` bound to `string`, `{ story: T }` becomes
	`{ story: string }`. A function type in the body that declares its own `T`
	keeps it.

	A bound type can also name a generic, as when `Inner<X> = { make: <T>() -> X }`
	is used as `Inner<T>`. Putting that `T` under the function's own `<T>` would
	change what it means. So first, every generic the body declares gets a name
	that no source name can match, since it contains a `'`. The source name stays
	in `displayName`.
]]
local function substituteGenerics(expr: types.TypeExpr, bindings: { [string]: types.TypeExpr }): types.TypeExpr
	if next(bindings) == nil then
		return expr
	end

	local count = 0
	local freshExpr = renameGenerics(expr, nil, function(param: types.GenericParam): string
		count += 1
		return `{param.name}'{count}`
	end)

	return mapTypeReferences(freshExpr, function(node: types.TypeExpr, functionGenerics): types.TypeExpr?
		if node.prefix == nil and node.name and not node.parameters and not functionGenerics[node.name] then
			return bindings[node.name]
		end
		return nil
	end)
end

return substituteGenerics
