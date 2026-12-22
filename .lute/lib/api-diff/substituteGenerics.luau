local mapTypeReferences = require("./mapTypeReferences")
local types = require("./types")

--[[
	Fills in an alias's generic parameters. `bindings` maps each parameter's name to
	the type it stands for, so with `T` bound to `string`, `{ story: T }` becomes
	`{ story: string }`. A function type in the body that declares its own `T`
	keeps it.
]]
local function substituteGenerics(expr: types.TypeExpr, bindings: { [string]: types.TypeExpr }): types.TypeExpr
	return mapTypeReferences(expr, function(node: types.TypeExpr, functionGenerics): types.TypeExpr?
		if node.prefix == nil and node.name and not node.parameters and not functionGenerics[node.name] then
			return bindings[node.name]
		end
		return nil
	end)
end

return substituteGenerics
