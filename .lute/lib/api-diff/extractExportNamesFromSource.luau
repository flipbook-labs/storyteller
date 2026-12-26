local parser = require("@std/syntax/parser")
local syntaxTypes = require("@std/syntax/types")

local function collectTableKeys(tableExpr: syntaxTypes.CstExprTable): { string }
	local names: { string } = {}
	for _, item in tableExpr.entries do
		if item.kind == "record" then
			table.insert(names, item.key.text)
		elseif item.kind == "general" and item.key.tag == "string" then
			table.insert(names, (item.key :: syntaxTypes.CstExprConstantString).value.text)
		end
	end
	table.sort(names)
	return names
end

local function unwrapReturnTable(
	expr: syntaxTypes.CstExpr,
	localTables: { [string]: syntaxTypes.CstExprTable }
): syntaxTypes.CstExprTable?
	if expr.tag == "table" then
		return expr :: syntaxTypes.CstExprTable
	end
	if expr.tag == "local" then
		return localTables[(expr :: syntaxTypes.CstExprLocal).token.text]
	end
	return nil
end

local function extractExportNamesFromSource(source: string): { string }?
	local parsed = parser.parse(source)
	local localTables: { [string]: syntaxTypes.CstExprTable } = {}

	for _, stmt in parsed.root.statements do
		if stmt.tag == "local" and stmt.values then
			for index, variable in stmt.variables do
				local value = stmt.values[index]
				if value and value.tag == "table" then
					localTables[variable.name.text] = value :: syntaxTypes.CstExprTable
				end
			end
		elseif stmt.tag == "return" then
			local firstExpr = stmt.expressions[1]
			if firstExpr then
				local tableExpr = unwrapReturnTable(firstExpr, localTables)
				if tableExpr then
					return collectTableKeys(tableExpr)
				end
			end
		end
	end

	return nil
end

return extractExportNamesFromSource
