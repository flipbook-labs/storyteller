local parser = require("@std/syntax/parser")
local syntaxTypes = require("@std/syntax/types")

local types = require("./types")

local function hasBreakingFlag(expr: syntaxTypes.CstExpr): boolean
	if expr.tag ~= "table" then
		return false
	end
	for _, item in expr.entries do
		if item.kind == "list" and item.value.tag == "string" then
			if (item.value :: syntaxTypes.CstExprConstantString).value.text:lower() == "breaking" then
				return true
			end
		end
	end
	return false
end

local function isBreakingEntry(source: string): boolean
	local ok, parsed = pcall(parser.parse, source)
	if not ok then
		return false
	end

	for _, stmt in parsed.root.statements do
		if stmt.tag == "return" then
			local first = stmt.expressions[1]
			if first and first.tag == "table" then
				local tbl = first :: syntaxTypes.CstExprTable
				for _, entry in tbl.entries do
					if entry.kind == "record" then
						local key = entry.key.text
						if key == "bump" and entry.value.tag == "string" then
							if (entry.value :: syntaxTypes.CstExprConstantString).value.text == "major" then
								return true
							end
						elseif key == "flags" and hasBreakingFlag(entry.value) then
							return true
						end
					end
				end
			end
		end
	end

	return false
end

local function checkChangewriteGate(entries: { [string]: string }): types.ChangewriteGateResult
	local matching: { string } = {}
	for filename, content in entries do
		if filename:match("%.luau$") and isBreakingEntry(content) then
			table.insert(matching, filename)
		end
	end

	table.sort(matching)
	return {
		isAllowed = #matching > 0,
		matchingEntries = matching,
	}
end

return checkChangewriteGate
