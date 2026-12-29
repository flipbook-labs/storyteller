local Sift = require("@pkg/Sift")

local function isLegacyPrimitive(value: unknown): boolean
	local valueType = typeof(value)
	return valueType == "number" or valueType == "string" or valueType == "boolean" or valueType == "EnumItem"
end

local function isStorytellerControlsSchema(schema: unknown): boolean
	if typeof(schema) ~= "table" then
		return false
	end

	return Sift.Dictionary.every(schema :: { [unknown]: unknown }, function(value, key)
		return typeof(key) == "string"
			and (
				isLegacyPrimitive(value)
				or (Sift.Array.is(value) and Sift.Array.every(value :: { unknown }, isLegacyPrimitive))
			)
	end)
end

return isStorytellerControlsSchema
