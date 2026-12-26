local parser = require("@std/syntax/parser")
local syntaxTypes = require("@std/syntax/types")

local isUnresolvableType = require("./isUnresolvableType")
local parseTypeNode = require("./parseTypeNode")
local types = require("./types")

local function parseTypeText(text: string): syntaxTypes.CstType?
	local ok, block = pcall(parser.parseBlock, `type _ = {text}`)
	if not ok then
		return nil
	end
	local statement = block.statements[1]
	if statement == nil or statement.tag ~= "typealias" or #block.statements ~= 1 then
		return nil
	end
	return statement.type
end

--[[
	The annotation and the value share one line, as in `local x:T=value()`,
	and the value can contain `=` of its own. The annotation ends at the first
	`=` that leaves a complete type before it.
]]
local function findAnnotation(rest: string): syntaxTypes.CstType?
	local searchFrom = 1
	while true do
		local equalsAt = rest:find("=", searchFrom, true)
		if equalsAt == nil then
			return nil
		end
		local annotation = parseTypeText(rest:sub(1, equalsAt - 1))
		if annotation then
			return annotation
		end
		searchFrom = equalsAt + 1
	end
end

--[[
	Reads the types that `luau-lsp analyze --annotate` printed for each
	top-level local, keyed by the local's name.

	luau-lsp prints types that Lute's parser can't always read back, such as a
	table type with a field named `function`. Parsing the whole file would fail
	on the first one, so each `local` line is parsed by itself, and a line that
	doesn't parse is left out. So is a local whose type luau-lsp couldn't
	resolve.
]]
local function parseAnnotatedLocals(annotatedSource: string): { [string]: types.TypeExpr }
	local locals: { [string]: types.TypeExpr } = {}

	for _, line in annotatedSource:split("\n") do
		local name, rest = line:match("^local%s+([%a_][%w_]*)%s*:(.*)$")
		if name and rest then
			local annotation = findAnnotation(rest)
			if annotation then
				local parsedType = parseTypeNode(annotation)
				if not isUnresolvableType(parsedType) then
					locals[name] = parsedType
				end
			end
		end
	end

	return locals
end

return parseAnnotatedLocals
