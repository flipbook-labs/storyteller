local parser = require("@std/syntax/parser")
local syntaxTypes = require("@std/syntax/types")
local trivia = require("@std/syntax/utils/trivia")

local parseDocComment = require("./parseDocComment")
local types = require("./types")

type LocalTarget = {
	statement: syntaxTypes.CstStat,
	valueExpr: syntaxTypes.CstExpr?,
	isDeprecated: boolean,
}

type ParsedModule = {
	statements: { syntaxTypes.CstStat },
	requires: { [string]: string },
	locals: { [string]: LocalTarget },
	exportedTypes: { [string]: syntaxTypes.CstStatTypeAlias },
	localTypes: { [string]: syntaxTypes.CstStatTypeAlias },
	returnExpr: syntaxTypes.CstExpr?,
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

local function hasDeprecatedAttribute(attributes: { syntaxTypes.CstAttribute }?): boolean
	if not attributes then
		return false
	end
	for _, attribute in attributes do
		if attribute.name.text == "@deprecated" then
			return true
		end
	end
	return false
end

local function unwrapReturnedTable(expr: syntaxTypes.CstExpr): syntaxTypes.CstExprTable?
	if expr.tag == "table" then
		return expr
	end
	if expr.tag == "cast" then
		return unwrapReturnedTable(expr.operand)
	end
	if expr.tag == "group" then
		return unwrapReturnedTable(expr.expression)
	end
	if expr.tag == "call" and expr.func.tag == "indexname" then
		if
			expr.func.expression.tag == "global"
			and expr.func.expression.name.text == "table"
			and expr.func.index.text == "freeze"
		then
			local firstArg = expr.arguments[1]
			if firstArg then
				return unwrapReturnedTable(firstArg)
			end
		end
	end
	return nil
end

local function extractSectionCategory(triviaList: { syntaxTypes.Trivia }): string?
	local category: string? = nil
	for _, item in triviaList do
		if item.tag == "comment" and item.text:sub(1, 3) ~= "---" then
			local heading = item.text:match("^%-%-%s*(.-)%s*$")
			if heading and heading ~= "" and not heading:match("^lute%-lint%-") then
				category = heading
			end
		end
	end
	return category
end

local function getFirstTagCategory(doc: types.DocComment?): string?
	if not doc then
		return nil
	end
	for _, tag in doc.tags do
		if tag.name == "tag" and tag.value ~= "" then
			return tag.value
		end
	end
	return nil
end

local function attachDeprecatedFlag(doc: types.DocComment?, isDeprecated: boolean): types.DocComment?
	if not isDeprecated then
		return doc
	end
	if doc then
		if doc.deprecated ~= nil then
			return doc
		end
		return {
			description = doc.description,
			summary = doc.summary,
			tags = doc.tags,
			deprecated = "",
			since = doc.since,
		}
	end
	return {
		description = "",
		summary = nil,
		tags = {},
		deprecated = "",
		since = nil,
	}
end

local function parseModule(modulePath: string, lookup: types.SourceLookup): ParsedModule?
	local source = lookup.readFile(modulePath)
	if not source then
		return nil
	end

	local parsed = parser.parse(source)
	local requires: { [string]: string } = {}
	local locals: { [string]: LocalTarget } = {}
	local exportedTypes: { [string]: syntaxTypes.CstStatTypeAlias } = {}
	local localTypes: { [string]: syntaxTypes.CstStatTypeAlias } = {}
	local returnExpr: syntaxTypes.CstExpr? = nil

	for _, stmt in parsed.root.statements do
		if stmt.tag == "typealias" then
			if stmt.isExported then
				exportedTypes[stmt.name.text] = stmt
			else
				localTypes[stmt.name.text] = stmt
			end
		elseif stmt.tag == "localfunction" then
			locals[stmt.name.name.text] = {
				statement = stmt,
				valueExpr = nil,
				isDeprecated = hasDeprecatedAttribute(stmt.func.attributes),
			}
		elseif stmt.tag == "local" or stmt.tag == "const" then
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
				locals[localVar.name.text] = {
					statement = stmt,
					valueExpr = valueExpr,
					isDeprecated = valueExpr ~= nil and valueExpr.tag == "function" and hasDeprecatedAttribute(
						valueExpr.attributes
					),
				}
			end
		elseif stmt.tag == "return" then
			returnExpr = stmt.expressions[1]
		end
	end

	return {
		statements = parsed.root.statements,
		requires = requires,
		locals = locals,
		exportedTypes = exportedTypes,
		localTypes = localTypes,
		returnExpr = returnExpr,
	}
end

local function extractDocsFromSource(entryPath: string, lookup: types.SourceLookup): types.ExtractedDocs
	local moduleCache: { [string]: ParsedModule? } = {}

	local function getModule(modulePath: string): ParsedModule?
		if moduleCache[modulePath] == nil then
			moduleCache[modulePath] = parseModule(modulePath, lookup)
		end
		return moduleCache[modulePath]
	end

	local resolveExprDocs: (
		modulePath: string,
		expr: syntaxTypes.CstExpr,
		visited: { [string]: boolean }
	) -> (types.DocComment?, types.SourceLocation?)

	local function resolveModuleReturn(
		targetPath: string,
		visited: { [string]: boolean }
	): (types.DocComment?, types.SourceLocation?)
		if visited[targetPath] then
			return nil, nil
		end
		local nextVisited = table.clone(visited)
		nextVisited[targetPath] = true

		local targetMod = getModule(targetPath)
		if not targetMod or not targetMod.returnExpr then
			return nil, {
				file = targetPath,
				line = 1,
			}
		end

		local returnDoc, returnLoc = resolveExprDocs(targetPath, targetMod.returnExpr, nextVisited)
		if not returnLoc then
			returnLoc = {
				file = targetPath,
				line = targetMod.returnExpr.location.beginLine,
			}
		end
		return returnDoc, returnLoc
	end

	local function resolveModuleField(
		targetPath: string,
		fieldName: string,
		visited: { [string]: boolean }
	): (types.DocComment?, types.SourceLocation?)
		local visitKey = `{targetPath}::{fieldName}`
		if visited[visitKey] then
			return nil, nil
		end
		local nextVisited = table.clone(visited)
		nextVisited[visitKey] = true

		local targetMod = getModule(targetPath)
		if not targetMod or not targetMod.returnExpr then
			return nil, nil
		end

		local returnedTable = unwrapReturnedTable(targetMod.returnExpr)
		if not returnedTable and targetMod.returnExpr.tag == "local" then
			local localTarget = targetMod.locals[targetMod.returnExpr.token.text]
			if localTarget and localTarget.valueExpr then
				returnedTable = unwrapReturnedTable(localTarget.valueExpr)
			end
		end

		if returnedTable then
			for _, entry in returnedTable.entries do
				if entry.kind == "record" and entry.key.text == fieldName then
					local entryDoc = parseDocComment(trivia.leftmostTrivia(entry.key))
					local targetDoc, targetLoc = resolveExprDocs(targetPath, entry.value, nextVisited)
					local finalDoc = entryDoc or targetDoc
					local finalLoc = targetLoc
						or {
							file = targetPath,
							line = entry.key.location.beginLine,
						}
					return finalDoc, finalLoc
				end
			end
		end

		return nil, {
			file = targetPath,
			line = 1,
		}
	end

	resolveExprDocs = function(
		modulePath: string,
		expr: syntaxTypes.CstExpr,
		visited: { [string]: boolean }
	): (types.DocComment?, types.SourceLocation?)
		local mod = getModule(modulePath)
		if not mod then
			return nil, nil
		end

		local specifier = extractRequireSpecifier(expr)
		if specifier then
			local resolved = lookup.resolveModule(specifier, modulePath)
			if resolved then
				return resolveModuleReturn(resolved, visited)
			end
			return nil, nil
		end

		if expr.tag == "local" then
			local requiredPath = mod.requires[expr.token.text]
			if requiredPath then
				return resolveModuleReturn(requiredPath, visited)
			end

			local localTarget = mod.locals[expr.token.text]
			if localTarget then
				local stmtDoc = parseDocComment(trivia.leftmostTrivia(localTarget.statement))
				stmtDoc = attachDeprecatedFlag(stmtDoc, localTarget.isDeprecated)
				local stmtLoc: types.SourceLocation = {
					file = modulePath,
					line = localTarget.statement.location.beginLine,
				}
				return stmtDoc, stmtLoc
			end
		elseif expr.tag == "indexname" and expr.expression.tag == "local" then
			local modName = expr.expression.token.text
			local requiredPath = mod.requires[modName]
			if requiredPath then
				return resolveModuleField(requiredPath, expr.index.text, visited)
			end
		elseif expr.tag == "function" then
			local fnDoc = attachDeprecatedFlag(nil, hasDeprecatedAttribute(expr.attributes))
			return fnDoc, {
				file = modulePath,
				line = expr.location.beginLine,
			}
		end

		return nil, {
			file = modulePath,
			line = expr.location.beginLine,
		}
	end

	local function resolveTypeDocs(
		modulePath: string,
		stmt: syntaxTypes.CstStatTypeAlias,
		visited: { [string]: boolean }
	): (types.DocComment?, types.SourceLocation)
		local ownDoc = parseDocComment(trivia.leftmostTrivia(stmt))
		local ownLoc: types.SourceLocation = {
			file = modulePath,
			line = stmt.location.beginLine,
		}

		local mod = getModule(modulePath)
		if not mod then
			return ownDoc, ownLoc
		end

		if stmt.type.tag == "reference" and stmt.type.prefix then
			local targetPath = mod.requires[stmt.type.prefix.text]
			if targetPath then
				local targetMod = getModule(targetPath)
				local targetStmt = if targetMod then targetMod.exportedTypes[stmt.type.name.text] else nil
				local visitKey = `{targetPath}::{stmt.type.name.text}`
				if targetStmt and not visited[visitKey] then
					local nextVisited = table.clone(visited)
					nextVisited[visitKey] = true
					local targetDoc, targetLoc = resolveTypeDocs(targetPath, targetStmt, nextVisited)
					return ownDoc or targetDoc, targetLoc
				end
			end
		elseif stmt.type.tag == "reference" and not stmt.type.prefix then
			local sameModTarget = mod.exportedTypes[stmt.type.name.text] or mod.localTypes[stmt.type.name.text]
			local visitKey = `{modulePath}::{stmt.type.name.text}`
			if sameModTarget and not visited[visitKey] then
				local nextVisited = table.clone(visited)
				nextVisited[visitKey] = true
				local targetDoc, targetLoc = resolveTypeDocs(modulePath, sameModTarget, nextVisited)
				return ownDoc or targetDoc, targetLoc
			end
		end

		return ownDoc, ownLoc
	end

	local entryMod = getModule(entryPath)
	if not entryMod then
		return {
			values = {},
			types = {},
		}
	end

	local moduleDoc: types.DocComment? = nil
	for _, stmt in entryMod.statements do
		local found = parseDocComment(trivia.leftmostTrivia(stmt), true)
		if found then
			moduleDoc = found
			break
		end
	end

	local valueDocs: { [string]: types.ExtractedExportDocs } = {}
	if entryMod.returnExpr then
		local returnedTable = unwrapReturnedTable(entryMod.returnExpr)
		if returnedTable then
			local currentCategory: string? = nil
			for _, entry in returnedTable.entries do
				if entry.kind == "record" then
					local keyTrivia = trivia.leftmostTrivia(entry.key)
					local section = extractSectionCategory(keyTrivia)
					if section then
						currentCategory = section
					end

					local entryDoc = parseDocComment(keyTrivia)
					local targetDoc, targetLoc = resolveExprDocs(entryPath, entry.value, {})
					local finalDoc = entryDoc or targetDoc
					local category = currentCategory or getFirstTagCategory(finalDoc)

					valueDocs[entry.key.text] = {
						doc = finalDoc,
						location = targetLoc or {
							file = entryPath,
							line = entry.key.location.beginLine,
						},
						category = category,
					}
				end
			end
		end
	end

	local typeDocs: { [string]: types.ExtractedExportDocs } = {}
	for name, stmt in entryMod.exportedTypes do
		local doc, location = resolveTypeDocs(entryPath, stmt, {
			[`{entryPath}::{name}`] = true,
		})
		typeDocs[name] = {
			doc = doc,
			location = location,
		}
	end

	return {
		moduleDoc = moduleDoc,
		values = valueDocs,
		types = typeDocs,
	}
end

return extractDocsFromSource
