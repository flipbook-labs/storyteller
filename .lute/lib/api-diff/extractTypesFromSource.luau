local parser = require("@std/syntax/parser")
local syntaxTypes = require("@std/syntax/types")

local enums = require("./enums")
local formatType = require("./formatType")
local mapTypeReferences = require("./mapTypeReferences")
local parseTypeNode = require("./parseTypeNode")
local types = require("./types")

local ExportKind = enums.ExportKind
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

local function inlineLocalAliases(expr: types.TypeExpr, mod: ParsedModule, seen: { [string]: boolean }): types.TypeExpr
	local function replace(node: types.TypeExpr): types.TypeExpr?
		if node.prefix == nil and node.name then
			local localAlias = mod.localTypes[node.name]
			if localAlias and not localAlias.generics and not localAlias.genericPacks and not seen[node.name] then
				seen[node.name] = true
				local expanded = inlineLocalAliases(parseTypeNode(localAlias.type), mod, seen)
				seen[node.name] = nil
				return expanded
			end
		elseif node.prefix and node.name and mod.requires[node.prefix] then
			--[[
				Strip module-import prefixes (`types.StoryProps` -> `StoryProps`)
				so aliases referenced across files match their public names.
			]]
			local parameters: { types.TypeExpr }? = nil
			if node.parameters then
				local list: { types.TypeExpr } = {}
				for _, parameter in node.parameters do
					table.insert(list, inlineLocalAliases(parameter, mod, seen))
				end
				parameters = list
			end
			return {
				tag = TypeTag.Reference,
				name = node.name,
				parameters = parameters,
			}
		end
		return nil
	end

	return mapTypeReferences(expr, replace)
end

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

		--[[
			Follows this alias to the one it names, such as `types.Story<string>`,
			and fills in that alias's generic parameters with the type arguments
			given here. A parameter left out takes its default, if it has one, and
			a default can name the parameters before it, as in `<T, U = T>`.
		]]
		local function followAlias(targetPath: string, targetStmt: syntaxTypes.CstStatTypeAlias): types.TypeExpr
			local body = resolveAliasBody(exportName, targetPath, targetStmt, visited)
			local arguments = parseTypeNode(stmt.type).parameters or {}
			local targetMod = getModule(targetPath)

			local bindings: { [string]: types.TypeExpr } = {}
			local hasBindings = false
			for index, generic in extractGenerics(targetStmt) do
				if generic.isPack then
					continue
				end
				local argument = arguments[index]
				local bound = if argument
					then inlineLocalAliases(argument, mod, {})
					elseif generic.default and targetMod then substituteGenerics(
						inlineLocalAliases(generic.default, targetMod, {}),
						bindings
					)
					else nil
				if bound then
					bindings[generic.name] = bound
					hasBindings = true
				end
			end

			return if hasBindings then substituteGenerics(body, bindings) else body
		end

		if stmt.type.tag == "reference" and stmt.type.prefix then
			local targetPath = mod.requires[stmt.type.prefix.text]
			if targetPath then
				local targetMod = getModule(targetPath)
				local targetStmt = if targetMod then targetMod.exportedTypes[stmt.type.name.text] else nil
				local visitKey = `{targetPath}::{stmt.type.name.text}`
				if targetStmt and not visited[visitKey] then
					visited[visitKey] = true
					return followAlias(targetPath, targetStmt)
				end
			end
		elseif stmt.type.tag == "reference" and not stmt.type.prefix then
			local sameModTarget = mod.exportedTypes[stmt.type.name.text] or mod.localTypes[stmt.type.name.text]
			local visitKey = `{modulePath}::{stmt.type.name.text}`
			if sameModTarget and not visited[visitKey] then
				visited[visitKey] = true
				return followAlias(modulePath, sameModTarget)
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
