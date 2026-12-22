local parser = require("@std/syntax/parser")
local syntaxTypes = require("@std/syntax/types")

local enums = require("./enums")
local formatType = require("./formatType")
local mapTypeReferences = require("./mapTypeReferences")
local parseTypeNode = require("./parseTypeNode")
local substituteGenerics = require("./substituteGenerics")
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

	-- The names of the types the entry module exports. It's filled in once the
	-- entry module has been read.
	local publicNames: { [string]: boolean } = {}

	-- `seen` holds the aliases being expanded, as `path::Name`, so a type that
	-- refers to itself stops there.
	local expandReferences: (expr: types.TypeExpr, modulePath: string, seen: { [string]: boolean }) -> types.TypeExpr

	--[[
		Works out what an alias's generic parameters stand for when it's used with
		`arguments`. A parameter left out takes its default, if it has one, and a
		default can name the parameters before it, as in `<T, U = T>`. Generic packs
		like `T...` aren't filled in and stay as they are.
	]]
	local function bindGenerics(
		targetPath: string,
		targetStmt: syntaxTypes.CstStatTypeAlias,
		arguments: { types.TypeExpr },
		seen: { [string]: boolean }
	): { [string]: types.TypeExpr }
		local bindings: { [string]: types.TypeExpr } = {}
		for index, generic in extractGenerics(targetStmt) do
			if generic.isPack then
				continue
			end
			local bound = arguments[index]
			if not bound and generic.default then
				bound = substituteGenerics(expandReferences(generic.default, targetPath, seen), bindings)
			end
			bindings[generic.name] = bound
		end
		return bindings
	end

	-- Builds the type that an alias in `targetPath` stands for. Returns nil for a
	-- `typeof` alias when `lookup.resolveTypeof`, which asks luau-lsp, is missing or
	-- can't resolve it.
	local function expandAlias(
		targetPath: string,
		targetStmt: syntaxTypes.CstStatTypeAlias,
		arguments: { types.TypeExpr },
		seen: { [string]: boolean }
	): types.TypeExpr?
		local body: types.TypeExpr? = nil
		if targetStmt.type.tag == "typeof" then
			local rawExpr = parseTypeNode(targetStmt.type :: syntaxTypes.CstType).raw or ""
			body = if lookup.resolveTypeof then lookup.resolveTypeof(targetPath, rawExpr) else nil
		else
			body = expandReferences(parseTypeNode(targetStmt.type), targetPath, seen)
		end
		if not body then
			return nil
		end
		return substituteGenerics(body, bindGenerics(targetPath, targetStmt, arguments, seen))
	end

	--[[
		A public type can be built from types the entry module doesn't export, such
		as a `StoryPackages` defined next to `Storybook`. A change to one of those
		changes the public type too, so they're written out where they're used.
		Inside a type, any name the entry module exports stays a name, since each of
		those is compared on its own. Public types are matched by name only, so a
		`Story` from any module counts as the public one. A prefix that names one of
		the module's requires is dropped either way, so `types.Story` reads as
		`Story`.
	]]
	expandReferences = function(expr, modulePath, seen)
		local mod = getModule(modulePath)
		if not mod then
			return expr
		end

		return mapTypeReferences(expr, function(node: types.TypeExpr, functionGenerics): types.TypeExpr?
			if not node.name then
				return nil
			end

			local targetPath: string? = nil
			local targetStmt: syntaxTypes.CstStatTypeAlias? = nil
			if node.prefix == nil then
				if functionGenerics[node.name] then
					return nil
				end
				targetPath = modulePath
				targetStmt = mod.localTypes[node.name]
					or if publicNames[node.name] then nil else mod.exportedTypes[node.name]
			elseif mod.requires[node.prefix] then
				targetPath = mod.requires[node.prefix]
				local targetMod = getModule(mod.requires[node.prefix])
				targetStmt = if targetMod and not publicNames[node.name]
					then targetMod.exportedTypes[node.name]
					else nil
			else
				return nil
			end

			local arguments: { types.TypeExpr } = {}
			if node.parameters then
				for _, parameter in node.parameters do
					table.insert(arguments, expandReferences(parameter, modulePath, seen))
				end
			end

			local key = `{targetPath}::{node.name}`
			if targetPath and targetStmt and not seen[key] then
				local innerSeen = table.clone(seen)
				innerSeen[key] = true
				local expanded = expandAlias(targetPath, targetStmt, arguments, innerSeen)
				if expanded then
					return expanded
				end
			end

			if node.prefix then
				return {
					tag = TypeTag.Reference,
					name = node.name,
					parameters = if node.parameters then arguments else nil,
				}
			end
			return nil
		end)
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

		-- Follows this alias to the one it names, such as `types.Story<string>`,
		-- and fills in that alias's generic parameters with the type arguments
		-- given here.
		local function followAlias(targetPath: string, targetStmt: syntaxTypes.CstStatTypeAlias): types.TypeExpr
			local body = resolveAliasBody(exportName, targetPath, targetStmt, visited)
			local arguments: { types.TypeExpr } = {}
			for _, argument in parseTypeNode(stmt.type).parameters or {} do
				table.insert(arguments, expandReferences(argument, modulePath, {}))
			end
			return substituteGenerics(body, bindGenerics(targetPath, targetStmt, arguments, {}))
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

		return expandReferences(parseTypeNode(stmt.type), modulePath, table.clone(visited))
	end

	local entryMod = getModule(entryPath)
	if not entryMod then
		table.insert(warnings, {
			exportKind = ExportKind.Type,
			message = `Could not read entry module {entryPath}`,
		})
		return {}, warnings
	end
	for name in entryMod.exportedTypes do
		publicNames[name] = true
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
