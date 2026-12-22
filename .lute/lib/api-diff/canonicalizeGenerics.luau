local enums = require("./enums")
local types = require("./types")

local TypePackTag = enums.TypePackTag
local TypeTag = enums.TypeTag

-- Maps each generic parameter in scope, by its source name, to its position.
type Scope = { [string]: string }

local canonicalizeType: (expr: types.TypeExpr, scope: Scope, depth: number) -> types.TypeExpr

--[[
	Names the generic parameters that a type or function declares by their
	position among all the parameters in scope, as `#1`, `#2`, and so on, and keeps
	the source name in `displayName`. A parameter of a function nested inside
	starts counting after the ones around it.
]]
local function declareGenerics(
	generics: { types.GenericParam },
	scope: Scope,
	depth: number
): ({ types.GenericParam }, Scope, number)
	local innerScope = table.clone(scope)
	local renamed: { types.GenericParam } = {}
	for index, param in generics do
		local position = `#{depth + index}`
		table.insert(renamed, {
			name = position,
			displayName = param.displayName or param.name,
			isPack = param.isPack,
			-- A default can name the parameters before it, as in `<T, U = T>`.
			default = if param.default then canonicalizeType(param.default, innerScope, depth + #generics) else nil,
		})
		innerScope[param.name] = position
	end
	return renamed, innerScope, depth + #generics
end

local function canonicalizePack(pack: types.TypePackExpr, scope: Scope, depth: number): types.TypePackExpr
	if pack.tag == TypePackTag.Generic and pack.name and scope[pack.name] then
		return {
			tag = pack.tag,
			name = scope[pack.name],
			displayName = pack.name,
		}
	elseif pack.tag == TypePackTag.Variadic and pack.type then
		return {
			tag = pack.tag,
			type = canonicalizeType(pack.type, scope, depth),
		}
	elseif pack.tag == TypePackTag.Explicit then
		local items: { types.TypeExpr }? = nil
		if pack.types then
			local list: { types.TypeExpr } = {}
			for _, item in pack.types do
				table.insert(list, canonicalizeType(item, scope, depth))
			end
			items = list
		end
		return {
			tag = pack.tag,
			types = items,
			tail = if pack.tail then canonicalizePack(pack.tail, scope, depth) else nil,
		}
	end
	return pack
end

canonicalizeType = function(expr: types.TypeExpr, scope: Scope, depth: number): types.TypeExpr
	local function visit(node: types.TypeExpr): types.TypeExpr
		return canonicalizeType(node, scope, depth)
	end

	if expr.tag == TypeTag.Reference then
		local position = if expr.prefix == nil and expr.name and not expr.parameters then scope[expr.name] else nil
		if position then
			return {
				tag = expr.tag,
				name = position,
				displayName = expr.name,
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
		local generics, innerScope, innerDepth = declareGenerics(expr.generics or {}, scope, depth)
		local params: { types.FunctionParam }? = nil
		if expr.params then
			local mapped: { types.FunctionParam } = {}
			for _, param in expr.params do
				table.insert(mapped, {
					name = param.name,
					type = canonicalizeType(param.type, innerScope, innerDepth),
				})
			end
			params = mapped
		end
		return {
			tag = expr.tag,
			generics = if expr.generics then generics else nil,
			params = params,
			vararg = if expr.vararg then canonicalizePack(expr.vararg, innerScope, innerDepth) else nil,
			returns = if expr.returns then canonicalizePack(expr.returns, innerScope, innerDepth) else nil,
		}
	end
	return expr
end

--[[
	Renaming a generic parameter doesn't change a type for anyone using it.
	Callers pass type arguments by position, so `Box<T> = { value: T }` and
	`Box<U> = { value: U }` are the same type. The same goes for a function's own
	generics, as in `<T>(value: T) -> T`.

	So before two types are compared, this renames every generic parameter in them
	after its position. `formatTypeKey` then writes renamed types the same way,
	while `formatType` still writes the names from the source. `generics` are the
	parameters the exported type itself declares, if any.
]]
local function canonicalizeGenerics(
	expr: types.TypeExpr,
	generics: { types.GenericParam }?
): (types.TypeExpr, { types.GenericParam })
	local renamed, scope, depth = declareGenerics(generics or {}, {}, 0)
	return canonicalizeType(expr, scope, depth), renamed
end

return canonicalizeGenerics
