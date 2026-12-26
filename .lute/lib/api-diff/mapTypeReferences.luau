local enums = require("./enums")
local types = require("./types")

local TypePackTag = enums.TypePackTag
local TypeTag = enums.TypeTag

-- `functionGenerics` holds the generic parameters of the function types around
-- the reference, such as `T` in `<T>(value: T) -> T`.
export type ReplaceReference = (reference: types.TypeExpr, functionGenerics: { [string]: boolean }) -> types.TypeExpr?

local mapTypeReferences: (
	expr: types.TypeExpr,
	replace: ReplaceReference,
	functionGenerics: { [string]: boolean }?
) -> types.TypeExpr

local function mapPack(
	pack: types.TypePackExpr,
	replace: ReplaceReference,
	functionGenerics: { [string]: boolean }
): types.TypePackExpr
	if pack.tag == TypePackTag.Variadic and pack.type then
		return {
			tag = pack.tag,
			type = mapTypeReferences(pack.type, replace, functionGenerics),
		}
	elseif pack.tag == TypePackTag.Explicit and pack.types then
		local mapped: { types.TypeExpr } = {}
		for _, item in pack.types do
			table.insert(mapped, mapTypeReferences(item, replace, functionGenerics))
		end
		return {
			tag = pack.tag,
			types = mapped,
			tail = if pack.tail then mapPack(pack.tail, replace, functionGenerics) else nil,
		}
	end
	return pack
end

--[[
	Builds a new type from `expr`, letting `replace` swap out any named type in
	it, such as `Story<T>` or `types.Story`. When `replace` returns nil, the name
	stays and its type arguments go through `replace` the same way. A replacement
	is used as it is, without going through `replace` again. Parts of the type
	that don't change can be shared with `expr` rather than copied.
]]
mapTypeReferences = function(
	expr: types.TypeExpr,
	replace: ReplaceReference,
	functionGenerics: { [string]: boolean }?
): types.TypeExpr
	local generics = functionGenerics or {}
	if expr.tag == TypeTag.Function and expr.generics and #expr.generics > 0 then
		generics = table.clone(generics)
		for _, generic in expr.generics do
			generics[generic.name] = true
		end
	end

	local function visit(node: types.TypeExpr): types.TypeExpr
		return mapTypeReferences(node, replace, generics)
	end

	if expr.tag == TypeTag.Reference then
		local replacement = replace(expr, generics)
		if replacement then
			return replacement
		end
		if not expr.parameters then
			return expr
		end
		local parameters: { types.TypeExpr } = {}
		for _, parameter in expr.parameters do
			table.insert(parameters, visit(parameter))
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
		local params: { types.FunctionParam }? = nil
		if expr.params then
			local mapped: { types.FunctionParam } = {}
			for _, param in expr.params do
				table.insert(mapped, {
					name = param.name,
					type = visit(param.type),
				})
			end
			params = mapped
		end
		return {
			tag = expr.tag,
			generics = expr.generics,
			params = params,
			vararg = if expr.vararg then mapPack(expr.vararg, replace, generics) else nil,
			returns = if expr.returns then mapPack(expr.returns, replace, generics) else nil,
		}
	end
	return expr
end

return mapTypeReferences
