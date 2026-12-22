local enums = require("./enums")
local types = require("./types")

local TypePackTag = enums.TypePackTag
local TypeTag = enums.TypeTag

--[[
	Picks the new name for a generic parameter. `depth` counts the function types
	that declare generics around it, and is 0 for the parameters of an exported
	type itself. `index` is the parameter's position in its own list.
]]
export type NameGeneric = (param: types.GenericParam, depth: number, index: number) -> string

-- Maps each generic parameter in scope, by its current name, to its new name.
type Scope = { [string]: string }

local renameType: (expr: types.TypeExpr, scope: Scope, depth: number, nameGeneric: NameGeneric) -> types.TypeExpr

-- Renames the generic parameters that a type or function declares, keeping the
-- source name in `displayName`.
local function declareGenerics(
	generics: { types.GenericParam },
	scope: Scope,
	depth: number,
	nameGeneric: NameGeneric
): ({ types.GenericParam }, Scope)
	local innerScope = table.clone(scope)
	local renamed: { types.GenericParam } = {}
	for index, param in generics do
		local newName = nameGeneric(param, depth, index)
		table.insert(renamed, {
			name = newName,
			displayName = param.displayName or param.name,
			isPack = param.isPack,
			-- A default can name the parameters before it, as in `<T, U = T>`.
			default = if param.default then renameType(param.default, innerScope, depth, nameGeneric) else nil,
		})
		innerScope[param.name] = newName
	end
	return renamed, innerScope
end

local function renamePack(
	pack: types.TypePackExpr,
	scope: Scope,
	depth: number,
	nameGeneric: NameGeneric
): types.TypePackExpr
	if pack.tag == TypePackTag.Generic and pack.name and scope[pack.name] then
		return {
			tag = pack.tag,
			name = scope[pack.name],
			displayName = pack.displayName or pack.name,
		}
	elseif pack.tag == TypePackTag.Variadic and pack.type then
		return {
			tag = pack.tag,
			type = renameType(pack.type, scope, depth, nameGeneric),
		}
	elseif pack.tag == TypePackTag.Explicit then
		local items: { types.TypeExpr }? = nil
		if pack.types then
			local list: { types.TypeExpr } = {}
			for _, item in pack.types do
				table.insert(list, renameType(item, scope, depth, nameGeneric))
			end
			items = list
		end
		return {
			tag = pack.tag,
			types = items,
			tail = if pack.tail then renamePack(pack.tail, scope, depth, nameGeneric) else nil,
		}
	end
	return pack
end

renameType = function(expr: types.TypeExpr, scope: Scope, depth: number, nameGeneric: NameGeneric): types.TypeExpr
	local function visit(node: types.TypeExpr): types.TypeExpr
		return renameType(node, scope, depth, nameGeneric)
	end

	if expr.tag == TypeTag.Reference then
		local position = if expr.prefix == nil and expr.name and not expr.parameters then scope[expr.name] else nil
		if position then
			return {
				tag = expr.tag,
				name = position,
				displayName = expr.displayName or expr.name,
			}
		end
		local parameters: { types.TypeExpr }? = nil
		if expr.parameters then
			local list: { types.TypeExpr } = {}
			for _, parameter in expr.parameters do
				table.insert(list, visit(parameter))
			end
			parameters = list
		end
		return {
			tag = expr.tag,
			prefix = expr.prefix,
			name = expr.name,
			parameters = parameters,
		}
	elseif expr.tag == TypeTag.Optional and expr.inner then
		return {
			tag = expr.tag,
			inner = visit(expr.inner),
		}
	elseif (expr.tag == TypeTag.Union or expr.tag == TypeTag.Intersection) and expr.members then
		local members: { types.TypeExpr } = {}
		for _, member in expr.members do
			table.insert(members, visit(member))
		end
		return {
			tag = expr.tag,
			members = members,
		}
	elseif expr.tag == TypeTag.Array and expr.inner then
		return {
			tag = expr.tag,
			access = expr.access,
			inner = visit(expr.inner),
		}
	elseif expr.tag == TypeTag.Table then
		local properties: { [string]: types.TableProperty }? = nil
		if expr.properties then
			local mapped: { [string]: types.TableProperty } = {}
			for key, property in expr.properties do
				mapped[key] = {
					name = property.name,
					access = property.access,
					type = visit(property.type),
				}
			end
			properties = mapped
		end
		return {
			tag = expr.tag,
			properties = properties,
			indexer = if expr.indexer
				then {
					access = expr.indexer.access,
					key = visit(expr.indexer.key),
					value = visit(expr.indexer.value),
				}
				else nil,
		}
	elseif expr.tag == TypeTag.Function then
		local hasGenerics = expr.generics ~= nil and #expr.generics > 0
		local innerDepth = if hasGenerics then depth + 1 else depth
		local generics, innerScope = declareGenerics(expr.generics or {}, scope, innerDepth, nameGeneric)
		local params: { types.FunctionParam }? = nil
		if expr.params then
			local mapped: { types.FunctionParam } = {}
			for _, param in expr.params do
				table.insert(mapped, {
					name = param.name,
					type = renameType(param.type, innerScope, innerDepth, nameGeneric),
				})
			end
			params = mapped
		end
		return {
			tag = expr.tag,
			generics = if expr.generics then generics else nil,
			params = params,
			vararg = if expr.vararg then renamePack(expr.vararg, innerScope, innerDepth, nameGeneric) else nil,
			returns = if expr.returns then renamePack(expr.returns, innerScope, innerDepth, nameGeneric) else nil,
		}
	end
	return expr
end

--[[
	Renames every generic parameter that `expr` declares, along with the
	parameters in `generics`, which the exported type itself declares, if any.
	Each new name comes from `nameGeneric`, and the name from the source stays in
	`displayName`, so `formatType` still writes it.
]]
local function renameGenerics(
	expr: types.TypeExpr,
	generics: { types.GenericParam }?,
	nameGeneric: NameGeneric
): (types.TypeExpr, { types.GenericParam })
	local renamed, scope = declareGenerics(generics or {}, {}, 0, nameGeneric)
	return renameType(expr, scope, 0, nameGeneric), renamed
end

return renameGenerics
