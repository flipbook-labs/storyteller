local parser = require("@std/syntax/parser")
local syntaxTypes = require("@std/syntax/types")

local enums = require("./enums")
local formatType = require("./formatType")
local parseTypeNode = require("./parseTypeNode")
local types = require("./types")

local ExportKind = enums.ExportKind
local TypePackTag = enums.TypePackTag
local TypeTag = enums.TypeTag

type ParsedModule = {
	requires: { [string]: string },
	exportedTypes: { [string]: syntaxTypes.CstStatTypeAlias },
	localTypes: { [string]: syntaxTypes.CstStatTypeAlias },
}

local function extractRequireSpecifier(expr: syntaxTypes.CstExpr): string?
	if expr.tag ~= "call" then
		return nil
	end
	if expr.func.tag ~= "global" or expr.func.name.text ~= "require" then
		return nil
	end
	local firstArg = expr.arguments[1]
	if not firstArg or firstArg.tag ~= "string" then
		return nil
	end
	return (firstArg :: syntaxTypes.CstExprConstantString).value.text
end

local function parseModuleIndex(modulePath: string, lookup: types.SourceLookup): ParsedModule?
	local source = lookup.readFile(modulePath)
	if not source then
		return nil
	end

	local parsed = parser.parse(source)
	local requires: { [string]: string } = {}
	local exportedTypes: { [string]: syntaxTypes.CstStatTypeAlias } = {}
	local localTypes: { [string]: syntaxTypes.CstStatTypeAlias } = {}

	for _, stmt in parsed.root.statements do
		if stmt.tag == "typealias" then
			if stmt.isExported then
				exportedTypes[stmt.name.text] = stmt
			else
				localTypes[stmt.name.text] = stmt
			end
		elseif stmt.tag == "local" and stmt.values then
			for index, localVar in stmt.variables do
				local valueExpr = stmt.values[index]
				if valueExpr then
					local specifier = extractRequireSpecifier(valueExpr)
					if specifier then
						local resolved = lookup.resolveModule(specifier, modulePath)
						if resolved then
							requires[localVar.name.text] = resolved
						end
					end
				end
			end
		end
	end

	return {
		requires = requires,
		exportedTypes = exportedTypes,
		localTypes = localTypes,
	}
end

local function extractGenerics(stmt: syntaxTypes.CstStatTypeAlias): { types.GenericParam }
	local result: { types.GenericParam } = {}
	if stmt.generics then
		for _, generic in stmt.generics do
			table.insert(result, {
				name = generic.name.text,
				isPack = false,
				default = if generic.default then parseTypeNode(generic.default) else nil,
			})
		end
	end
	if stmt.genericPacks then
		for _, pack in stmt.genericPacks do
			table.insert(result, {
				name = pack.name.text,
				isPack = true,
			})
		end
	end
	return result
end

local function rewritePack(
	pack: types.TypePackExpr,
	rewriteExpr: (expr: types.TypeExpr) -> types.TypeExpr
): types.TypePackExpr
	if pack.tag == TypePackTag.Variadic and pack.type then
		return {
			tag = pack.tag,
			type = rewriteExpr(pack.type),
		}
	elseif pack.tag == TypePackTag.Explicit and pack.types then
		local rewritten: { types.TypeExpr } = {}
		for _, item in pack.types do
			table.insert(rewritten, rewriteExpr(item))
		end
		return {
			tag = pack.tag,
			types = rewritten,
			tail = if pack.tail then rewritePack(pack.tail, rewriteExpr) else nil,
		}
	end
	return pack
end

local function inlineLocalAliases(expr: types.TypeExpr, mod: ParsedModule, seen: { [string]: boolean }): types.TypeExpr
	local function visit(node: types.TypeExpr): types.TypeExpr
		if node.tag == TypeTag.Reference and node.prefix == nil and node.name then
			local localAlias = mod.localTypes[node.name]
			if localAlias and not localAlias.generics and not localAlias.genericPacks and not seen[node.name] then
				seen[node.name] = true
				local expanded = visit(parseTypeNode(localAlias.type))
				seen[node.name] = nil
				return expanded
			end
			if node.parameters then
				local params: { types.TypeExpr } = {}
				for _, param in node.parameters do
					table.insert(params, visit(param))
				end
				return {
					tag = node.tag,
					prefix = node.prefix,
					name = node.name,
					parameters = params,
				}
			end
			return node
		elseif node.tag == TypeTag.Reference and node.prefix and node.name and mod.requires[node.prefix] then
			--[[
				Strip module-import prefixes (`types.StoryProps` -> `StoryProps`)
				so aliases referenced across files match their public names.
			]]
			local params: { types.TypeExpr }? = nil
			if node.parameters then
				local list: { types.TypeExpr } = {}
				for _, param in node.parameters do
					table.insert(list, visit(param))
				end
				params = list
			end
			return {
				tag = TypeTag.Reference,
				name = node.name,
				parameters = params,
			}
		elseif node.tag == TypeTag.Optional and node.inner then
			return {
				tag = TypeTag.Optional,
				inner = visit(node.inner),
			}
		elseif (node.tag == TypeTag.Union or node.tag == TypeTag.Intersection) and node.members then
			local members: { types.TypeExpr } = {}
			for _, member in node.members do
				table.insert(members, visit(member))
			end
			return {
				tag = node.tag,
				members = members,
			}
		elseif node.tag == TypeTag.Array and node.inner then
			return {
				tag = TypeTag.Array,
				access = node.access,
				inner = visit(node.inner),
			}
		elseif node.tag == TypeTag.Table then
			local props: { [string]: types.TableProperty }? = nil
			if node.properties then
				local nextProps: { [string]: types.TableProperty } = {}
				for key, prop in node.properties do
					nextProps[key] = {
						name = prop.name,
						access = prop.access,
						type = visit(prop.type),
					}
				end
				props = nextProps
			end
			local indexer: types.TableIndexer? = nil
			if node.indexer then
				indexer = {
					access = node.indexer.access,
					key = visit(node.indexer.key),
					value = visit(node.indexer.value),
				}
			end
			return {
				tag = TypeTag.Table,
				properties = props,
				indexer = indexer,
			}
		elseif node.tag == TypeTag.Function then
			local params: { types.FunctionParam }? = nil
			if node.params then
				local nextParams: { types.FunctionParam } = {}
				for _, param in node.params do
					table.insert(nextParams, {
						name = param.name,
						type = visit(param.type),
					})
				end
				params = nextParams
			end
			return {
				tag = TypeTag.Function,
				generics = node.generics,
				params = params,
				vararg = if node.vararg then rewritePack(node.vararg, visit) else nil,
				returns = if node.returns then rewritePack(node.returns, visit) else nil,
			}
		end
		return node
	end

	return visit(expr)
end

local function extractTypesFromSource(
	entryPath: string,
	lookup: types.SourceLookup
): ({ [string]: types.TypeExport }, { types.ApiWarning })
	local moduleCache: { [string]: ParsedModule? } = {}
	local warnings: { types.ApiWarning } = {}

	local function getModule(modulePath: string): ParsedModule?
		if moduleCache[modulePath] == nil then
			moduleCache[modulePath] = parseModuleIndex(modulePath, lookup)
		end
		return moduleCache[modulePath]
	end

	local function resolveAliasBody(
		exportName: string,
		modulePath: string,
		stmt: syntaxTypes.CstStatTypeAlias,
		visited: { [string]: boolean }
	): types.TypeExpr
		local mod = getModule(modulePath)
		if not mod then
			return parseTypeNode(stmt.type)
		end

		if stmt.type.tag == "reference" and stmt.type.prefix then
			local targetPath = mod.requires[stmt.type.prefix.text]
			if targetPath then
				local targetMod = getModule(targetPath)
				local targetStmt = if targetMod then targetMod.exportedTypes[stmt.type.name.text] else nil
				local visitKey = `{targetPath}::{stmt.type.name.text}`
				if targetStmt and not visited[visitKey] then
					visited[visitKey] = true
					return resolveAliasBody(exportName, targetPath, targetStmt, visited)
				end
			end
		elseif stmt.type.tag == "reference" and not stmt.type.prefix then
			local sameModTarget = mod.exportedTypes[stmt.type.name.text] or mod.localTypes[stmt.type.name.text]
			local visitKey = `{modulePath}::{stmt.type.name.text}`
			if sameModTarget and not visited[visitKey] then
				visited[visitKey] = true
				return resolveAliasBody(exportName, modulePath, sameModTarget, visited)
			end
		elseif stmt.type.tag == "typeof" then
			local rawExpr = parseTypeNode(stmt.type :: syntaxTypes.CstType).raw or ""
			if lookup.resolveTypeof then
				local resolved = lookup.resolveTypeof(modulePath, rawExpr)
				if resolved then
					return resolved
				end
			end
			table.insert(warnings, {
				exportKind = ExportKind.Type,
				exportName = exportName,
				message = `Could not resolve typeof({rawExpr}) in {modulePath}`,
			})
			return parseTypeNode(stmt.type :: syntaxTypes.CstType)
		end

		return inlineLocalAliases(parseTypeNode(stmt.type), mod, {})
	end

	local entryMod = getModule(entryPath)
	if not entryMod then
		table.insert(warnings, {
			exportKind = ExportKind.Type,
			message = `Could not read entry module {entryPath}`,
		})
		return {}, warnings
	end

	local result: { [string]: types.TypeExport } = {}
	for name, stmt in entryMod.exportedTypes do
		local body = resolveAliasBody(name, entryPath, stmt, {
			[`{entryPath}::{name}`] = true,
		})
		result[name] = {
			name = name,
			generics = extractGenerics(stmt),
			type = body,
			signature = formatType(body),
		}
	end

	return result, warnings
end

return extractTypesFromSource
