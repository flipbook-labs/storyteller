local enums = require("./enums")
local formatGenerics = require("./formatGenerics")
local types = require("./types")

local TypePackTag = enums.TypePackTag
local TypeTag = enums.TypeTag

export type FormatType = (expr: types.TypeExpr, isMultiline: boolean?) -> string

--[[
	Makes a function that writes a type as Luau. A generic parameter can carry two
	names: the one the diff compares by, and the one written in the source, in
	`displayName`. With `isCanonical`, the function writes the first, so two types
	that differ only in what their generics are called come out the same.
	Otherwise it writes the source names, for people to read.
]]
local function createTypeFormatter(isCanonical: boolean): FormatType
	local formatType: FormatType
	local formatTypePack: (pack: types.TypePackExpr, isReturn: boolean) -> string

	local function getName(node: { name: string?, displayName: string? }): string?
		return if isCanonical then node.name else node.displayName or node.name
	end

	local function needsGroupInOptional(expr: types.TypeExpr): boolean
		return expr.tag == TypeTag.Union or expr.tag == TypeTag.Intersection or expr.tag == TypeTag.Function
	end

	local function needsGroupInCompound(expr: types.TypeExpr, parentTag: types.TypeTag): boolean
		if expr.tag == TypeTag.Function then
			return true
		end
		if parentTag == TypeTag.Intersection and expr.tag == TypeTag.Union then
			return true
		end
		return false
	end

	local function formatReference(expr: types.TypeExpr): string
		local base = getName(expr) or "unknown"
		if expr.prefix then
			base = `{expr.prefix}.{base}`
		end

		if expr.parameters and #expr.parameters > 0 then
			local args: { string } = {}
			for _, param in expr.parameters do
				table.insert(args, formatType(param))
			end
			return `{base}<{table.concat(args, ", ")}>`
		end

		return base
	end

	local function formatSingleton(expr: types.TypeExpr): string
		if typeof(expr.value) == "string" then
			local escaped = expr.value:gsub("\\", "\\\\"):gsub('"', '\\"')
			return `"{escaped}"`
		end
		return `{expr.value}`
	end

	local function formatTable(expr: types.TypeExpr, isMultiline: boolean?): string
		local entries: { string } = {}

		if expr.indexer then
			local prefix = if expr.indexer.access then `{expr.indexer.access} ` else ""
			table.insert(entries, `{prefix}[{formatType(expr.indexer.key)}]: {formatType(expr.indexer.value)}`)
		end

		if expr.properties then
			local keys: { string } = {}
			for key in expr.properties do
				table.insert(keys, key)
			end
			table.sort(keys)

			for _, key in keys do
				local prop = expr.properties[key]
				local prefix = if prop.access then `{prop.access} ` else ""
				local keyText = if key:match("^[%a_][%w_]*$") then key else `["{key}"]`
				table.insert(entries, `{prefix}{keyText}: {formatType(prop.type)}`)
			end
		end

		if #entries == 0 then
			return "{}"
		end
		if isMultiline then
			return `\{\n\t{table.concat(entries, ",\n\t")},\n\}`
		end
		return `\{ {table.concat(entries, ", ")} \}`
	end

	local function formatFunction(expr: types.TypeExpr): string
		local genericsText = formatGenerics(expr.generics, formatType, isCanonical)
		local params: { string } = {}

		if expr.params then
			for _, param in expr.params do
				local typeText = formatType(param.type)
				if param.name then
					table.insert(params, `{param.name}: {typeText}`)
				else
					table.insert(params, typeText)
				end
			end
		end

		if expr.vararg then
			table.insert(params, formatTypePack(expr.vararg, false))
		end

		local returnText = if expr.returns then formatTypePack(expr.returns, true) else "()"
		return `{genericsText}({table.concat(params, ", ")}) -> {returnText}`
	end

	formatTypePack = function(pack: types.TypePackExpr, isReturn: boolean): string
		if pack.tag == TypePackTag.Variadic then
			local inner = if pack.type then formatType(pack.type) else "unknown"
			return `...{inner}`
		end
		if pack.tag == TypePackTag.Generic then
			return `{getName(pack) or "T"}...`
		end

		local parts: { string } = {}
		if pack.types then
			for _, item in pack.types do
				table.insert(parts, formatType(item))
			end
		end
		if pack.tail then
			table.insert(parts, formatTypePack(pack.tail, false))
		end

		if isReturn and #parts == 1 and not pack.tail then
			local onlyType = if pack.types then pack.types[1] else nil
			if onlyType and onlyType.tag ~= TypeTag.Function then
				return parts[1]
			end
		end

		return `({table.concat(parts, ", ")})`
	end

	--[[
		Writes a type as Luau. With `isMultiline`, a type that is itself a table or a
		union puts each property or member on its own line. The types inside it aren't
		split any further, and other kinds of types aren't affected.
	]]
	formatType = function(expr: types.TypeExpr, isMultiline: boolean?): string
		if expr.tag == TypeTag.Reference then
			return formatReference(expr)
		elseif expr.tag == TypeTag.Singleton then
			return formatSingleton(expr)
		elseif expr.tag == TypeTag.Optional then
			if not expr.inner then
				return "nil"
			end
			local innerText = formatType(expr.inner)
			if needsGroupInOptional(expr.inner) then
				return `({innerText})?`
			end
			return `{innerText}?`
		elseif expr.tag == TypeTag.Union or expr.tag == TypeTag.Intersection then
			local sep = if expr.tag == TypeTag.Union then " | " else " & "
			local parts: { string } = {}
			if expr.members then
				for _, member in expr.members do
					local text = formatType(member)
					if needsGroupInCompound(member, expr.tag) then
						text = `({text})`
					end
					table.insert(parts, text)
				end
			end
			if isMultiline and expr.tag == TypeTag.Union then
				return `\n\t| {table.concat(parts, "\n\t| ")}`
			end
			return table.concat(parts, sep)
		elseif expr.tag == TypeTag.Array then
			local accessPrefix = if expr.access then `{expr.access} ` else ""
			local inner = if expr.inner then formatType(expr.inner) else "unknown"
			return `\{ {accessPrefix}{inner} \}`
		elseif expr.tag == TypeTag.Table then
			return formatTable(expr, isMultiline)
		elseif expr.tag == TypeTag.Function then
			return formatFunction(expr)
		elseif expr.tag == TypeTag.Typeof then
			return `typeof({expr.raw or ""})`
		end
		return expr.raw or "unknown"
	end

	return formatType
end

return createTypeFormatter
