local printer = require("@std/syntax/printer")
local syntaxTypes = require("@std/syntax/types")

local enums = require("./enums")
local formatType = require("./formatType")
local types = require("./types")

local TypePackTag = enums.TypePackTag
local TypeTag = enums.TypeTag

local parseTypeNode: (node: syntaxTypes.CstType) -> types.TypeExpr
local parseTypePackNode: (node: syntaxTypes.CstTypePack) -> types.TypePackExpr

local function isNilReference(expr: types.TypeExpr): boolean
	return expr.tag == TypeTag.Reference and expr.prefix == nil and expr.name == "nil"
end

local function sortAndDedupeMembers(members: { types.TypeExpr }): { types.TypeExpr }
	type SortEntry = {
		key: string,
		expr: types.TypeExpr,
	}
	local entries: { SortEntry } = {}
	for _, member in members do
		table.insert(entries, {
			key = formatType(member),
			expr = member,
		})
	end

	table.sort(entries, function(left: SortEntry, right: SortEntry)
		return left.key < right.key
	end)

	local deduped: { types.TypeExpr } = {}
	local lastKey: string? = nil
	for _, entry in entries do
		if entry.key ~= lastKey then
			table.insert(deduped, entry.expr)
			lastKey = entry.key
		end
	end

	return deduped
end

local function parseUnion(node: syntaxTypes.CstTypeUnion): types.TypeExpr
	local collected: { types.TypeExpr } = {}
	local isOptional = false

	local function appendMember(member: types.TypeExpr)
		if member.tag == TypeTag.Optional then
			isOptional = true
			if member.inner then
				appendMember(member.inner)
			end
		elseif member.tag == TypeTag.Union and member.members then
			for _, sub in member.members do
				appendMember(sub)
			end
		elseif isNilReference(member) then
			isOptional = true
		else
			table.insert(collected, member)
		end
	end

	for _, item in node.types do
		if item.tag == "optional" then
			isOptional = true
		else
			appendMember(parseTypeNode(item))
		end
	end

	local deduped = sortAndDedupeMembers(collected)
	if #deduped == 0 then
		return {
			tag = TypeTag.Reference,
			name = "nil",
		}
	end

	local base: types.TypeExpr = if #deduped == 1
		then deduped[1]
		else {
			tag = TypeTag.Union,
			members = deduped,
		}

	if isOptional then
		return {
			tag = TypeTag.Optional,
			inner = base,
		}
	end
	return base
end

local function parseIntersection(node: syntaxTypes.CstTypeIntersection): types.TypeExpr
	local collected: { types.TypeExpr } = {}

	local function appendMember(member: types.TypeExpr)
		if member.tag == TypeTag.Intersection and member.members then
			for _, sub in member.members do
				appendMember(sub)
			end
		else
			table.insert(collected, member)
		end
	end

	for _, item in node.types do
		appendMember(parseTypeNode(item))
	end

	local deduped = sortAndDedupeMembers(collected)
	if #deduped == 1 then
		return deduped[1]
	end

	return {
		tag = TypeTag.Intersection,
		members = deduped,
	}
end

local function parseReference(node: syntaxTypes.CstTypeReference): types.TypeExpr
	local parameters: { types.TypeExpr }? = nil
	if node.parameters then
		local list: { types.TypeExpr } = {}
		for _, paramNode in node.parameters do
			if paramNode.kind == "type" then
				table.insert(list, parseTypeNode(paramNode :: syntaxTypes.CstType))
			else
				local rawPack = printer.printNode(paramNode):match("^%s*(.-)%s*$")
				table.insert(list, {
					tag = TypeTag.Reference,
					name = rawPack or "...",
				})
			end
		end
		if #list > 0 then
			parameters = list
		end
	end

	return {
		tag = TypeTag.Reference,
		prefix = if node.prefix then node.prefix.text else nil,
		name = node.name.text,
		parameters = parameters,
	}
end

local function parseTable(node: syntaxTypes.CstTypeTable): types.TypeExpr
	local properties: { [string]: types.TableProperty } = {}
	local indexer: types.TableIndexer? = nil

	for _, item in node.entries do
		local access: string? = if item.access then item.access.text else nil
		if item.kind == "property" then
			local key = item.key.text
			properties[key] = {
				name = key,
				access = access,
				type = parseTypeNode(item.value),
			}
		elseif item.kind == "indexer" then
			indexer = {
				access = access,
				key = parseTypeNode(item.key),
				value = parseTypeNode(item.value),
			}
		end
	end

	return {
		tag = TypeTag.Table,
		properties = properties,
		indexer = indexer,
	}
end

local function parseGenerics(
	generics: syntaxTypes.CstPunctuated<syntaxTypes.CstGenericType>?,
	genericPacks: syntaxTypes.CstPunctuated<syntaxTypes.CstGenericTypePack>?
): { types.GenericParam }
	local result: { types.GenericParam } = {}
	if generics then
		for _, generic in generics do
			table.insert(result, {
				name = generic.name.text,
				isPack = false,
				default = if generic.default then parseTypeNode(generic.default) else nil,
			})
		end
	end
	if genericPacks then
		for _, pack in genericPacks do
			table.insert(result, {
				name = pack.name.text,
				isPack = true,
			})
		end
	end
	return result
end

local function parseFunction(node: syntaxTypes.CstTypeFunction): types.TypeExpr
	local generics = parseGenerics(node.generics, node.genericPacks)
	local params: { types.FunctionParam } = {}

	for _, param in node.parameters do
		table.insert(params, {
			name = if param.name then param.name.text else nil,
			type = parseTypeNode(param.type),
		})
	end

	return {
		tag = TypeTag.Function,
		generics = if #generics > 0 then generics else nil,
		params = params,
		vararg = if node.vararg then parseTypePackNode(node.vararg) else nil,
		returns = parseTypePackNode(node.returnTypes),
	}
end

parseTypePackNode = function(pack: syntaxTypes.CstTypePack): types.TypePackExpr
	if pack.tag == "variadic" then
		return {
			tag = TypePackTag.Variadic,
			type = parseTypeNode(pack.type),
		}
	elseif pack.tag == "generic" then
		return {
			tag = TypePackTag.Generic,
			name = pack.name.text,
		}
	end

	local list: { types.TypeExpr } = {}
	for _, item in pack.types do
		table.insert(list, parseTypeNode(item))
	end

	return {
		tag = TypePackTag.Explicit,
		types = list,
		tail = if pack.tailType then parseTypePackNode(pack.tailType) else nil,
	}
end

parseTypeNode = function(node: syntaxTypes.CstType): types.TypeExpr
	if node.tag == "group" then
		return parseTypeNode(node.type)
	elseif node.tag == "reference" then
		return parseReference(node)
	elseif node.tag == "boolean" then
		return {
			tag = TypeTag.Singleton,
			value = node.value,
		}
	elseif node.tag == "string" then
		return {
			tag = TypeTag.Singleton,
			value = node.value.text,
		}
	elseif node.tag == "union" then
		return parseUnion(node)
	elseif node.tag == "intersection" then
		return parseIntersection(node)
	elseif node.tag == "array" then
		return {
			tag = TypeTag.Array,
			access = if node.access then node.access.text else nil,
			inner = parseTypeNode(node.type),
		}
	elseif node.tag == "table" then
		return parseTable(node)
	elseif node.tag == "function" then
		return parseFunction(node)
	elseif node.tag == "typeof" then
		local raw = printer.printNode(node.expression):match("^%s*(.-)%s*$")
		return {
			tag = TypeTag.Typeof,
			raw = raw or "",
		}
	elseif node.tag == "optional" then
		return {
			tag = TypeTag.Reference,
			name = "nil",
		}
	end

	local raw = printer.printNode(node):match("^%s*(.-)%s*$")
	return {
		tag = TypeTag.Reference,
		name = raw or "unknown",
	}
end

return parseTypeNode
