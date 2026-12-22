local types = require("./types")

--[[
	Writes a list of generic parameters, such as `<T, U = string>`. `formatType` is
	an argument because `createTypeFormatter.luau` requires this module, so
	requiring it back would be circular. `isCanonical` works as it does there: it
	writes the names the diff compares by instead of the source names.
]]
local function formatGenerics(
	generics: { types.GenericParam }?,
	formatType: (expr: types.TypeExpr, isMultiline: boolean?) -> string,
	isCanonical: boolean?
): string
	if not generics or #generics == 0 then
		return ""
	end

	local parts: { string } = {}
	for _, param in generics do
		local name = if isCanonical then param.name else param.displayName or param.name
		local entry = if param.isPack then `{name}...` else name
		if param.default then
			entry = `{entry} = {formatType(param.default)}`
		end
		table.insert(parts, entry)
	end

	return `<{table.concat(parts, ", ")}>`
end

return formatGenerics
