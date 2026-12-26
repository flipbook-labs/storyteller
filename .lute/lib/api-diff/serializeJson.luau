local json = require("@std/json")

local MAP_KEYS: { [string]: boolean } = {
	values = true,
	types = true,
	properties = true,
}

local function toJsonValue(value: unknown, forceObject: boolean): json.Value
	if value == nil then
		return nil
	end
	if typeof(value) == "boolean" or typeof(value) == "number" or typeof(value) == "string" then
		return value
	end
	if typeof(value) ~= "table" then
		return `{value}`
	end

	local tbl = value :: { [unknown]: unknown }
	local isArray = not forceObject and (#tbl > 0 or next(tbl) == nil)
	if isArray then
		local arr: json.Array = {}
		for _, item in tbl :: { unknown } do
			table.insert(arr, toJsonValue(item, false))
		end
		return arr
	end

	local obj: { [string]: json.Value } = {}
	for key, item in tbl do
		if typeof(key) == "string" then
			obj[key] = toJsonValue(item, MAP_KEYS[key] == true)
		end
	end
	return json.object(obj)
end

local function serializeJson(data: unknown, isPretty: boolean?): string
	return json.serialize(toJsonValue(data, true), isPretty)
end

return serializeJson
