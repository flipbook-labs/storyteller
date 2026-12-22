local Sift = require("@pkg/Sift")

local function checkArray(
	value: unknown,
	checkElement: (item: unknown, path: string) -> string?,
	path: string?
): string?
	local subject = if path then `"{path}"` else "value"

	if typeof(value) ~= "table" then
		if path then
			return `"{path}" must be an array, got {typeof(value)}`
		end
		return `expected an array, got {typeof(value)}`
	end

	local tbl = value :: { [unknown]: unknown }
	if next(tbl) == nil then
		return nil
	end

	if not Sift.Array.is(tbl) then
		return `{subject} must be an array`
	end

	for index, item in tbl :: { unknown } do
		local elemPath = if path then `{path}[{index}]` else `[{index}]`
		local problem = checkElement(item, elemPath)
		if problem then
			return problem
		end
	end

	return nil
end

return checkArray
