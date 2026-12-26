local function checkOptionalStringDict(tbl: { [unknown]: unknown }, key: string): string?
	local value = tbl[key]
	if value == nil then
		return nil
	end

	if typeof(value) ~= "table" then
		return `"{key}" must be a dictionary with string keys, got {typeof(value)}`
	end

	for entryKey in value :: { [unknown]: unknown } do
		if typeof(entryKey) ~= "string" then
			return `"{key}" keys must be string, got {typeof(entryKey)}`
		end
	end

	return nil
end

return checkOptionalStringDict
