-- UI Labs converts plain primitives and Color3 values alongside explicit
-- `UILabs.*` controls in the same `controls` table.
local function isPlainControlValue(value: unknown): boolean
	local valueType = typeof(value)
	return valueType == "boolean" or valueType == "number" or valueType == "string" or valueType == "Color3"
end

local function isUILabsControl(value: unknown): boolean
	if typeof(value) ~= "table" then
		return false
	end

	local tbl = value :: { [unknown]: unknown }
	return rawget(tbl, "EntryType") == "Control" and typeof(rawget(tbl, "Type")) == "string"
end

local function isUILabsControlsSchema(schema: unknown): boolean
	if typeof(schema) ~= "table" then
		return false
	end

	local hasUILabsControl = false
	for key, value in schema :: { [unknown]: unknown } do
		if typeof(key) ~= "string" then
			return false
		end

		if isUILabsControl(value) then
			hasUILabsControl = true
		elseif not isPlainControlValue(value) then
			return false
		end
	end

	return hasUILabsControl
end

return isUILabsControlsSchema
