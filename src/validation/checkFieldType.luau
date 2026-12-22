local function checkFieldType(
	tbl: { [unknown]: unknown },
	key: string,
	expectedType: string,
	required: boolean?
): string?
	local value = tbl[key]
	if value == nil then
		if required then
			return `missing required field "{key}" (expected {expectedType})`
		end
		return nil
	end

	if typeof(value) ~= expectedType then
		return `"{key}" must be {expectedType}, got {typeof(value)}`
	end

	return nil
end

return checkFieldType
