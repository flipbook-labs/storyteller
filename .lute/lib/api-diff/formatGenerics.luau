local types = require("./types")

-- Writes a list of generic parameters, such as `<T, U = string>`. `formatType` is
-- an argument because `formatType.luau` requires this module, so requiring it back
-- would be circular.
local function formatGenerics(
	generics: { types.GenericParam }?,
	formatType: (expr: types.TypeExpr, isMultiline: boolean?) -> string
): string
	if not generics or #generics == 0 then
		return ""
	end

	local parts: { string } = {}
	for _, param in generics do
		local entry = if param.isPack then `{param.name}...` else param.name
		if param.default then
			entry = `{entry} = {formatType(param.default)}`
		end
		table.insert(parts, entry)
	end

	return `<{table.concat(parts, ", ")}>`
end

return formatGenerics
