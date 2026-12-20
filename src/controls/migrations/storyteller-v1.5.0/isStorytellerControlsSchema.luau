local function isLegacyPrimitive(value: unknown): boolean
	local valueType = typeof(value)
	return valueType == "number" or valueType == "string" or valueType == "boolean" or valueType == "EnumItem"
end

local function isLegacyPrimitiveArray(value: unknown): boolean
	if typeof(value) ~= "table" then
		return false
	end

	local tbl = value :: { [unknown]: unknown }
	local count = 0
	local maxIndex = 0
	for key, item in tbl do
		if typeof(key) ~= "number" or key < 1 or math.floor(key) ~= key or key ~= key then
			return false
		end
		if not isLegacyPrimitive(item) then
			return false
		end
		count += 1
		if key > maxIndex then
			maxIndex = key
		end
	end

	return count > 0 and count == maxIndex
end

local function isStorytellerControlsSchema(schema: unknown): boolean
	if typeof(schema) ~= "table" then
		return false
	end

	for key, value in schema :: { [unknown]: unknown } do
		if typeof(key) ~= "string" then
			return false
		end
		if not isLegacyPrimitive(value) and not isLegacyPrimitiveArray(value) then
			return false
		end
	end

	return true
end

return isStorytellerControlsSchema
