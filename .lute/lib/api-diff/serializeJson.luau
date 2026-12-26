local json = require("@std/json")

local MAP_KEYS: { [string]: boolean } = {
	values = true,
	properties = true,
}

local function shouldForceObject(parent: { [unknown]: unknown }, key: string): boolean
	if key == "types" then
		-- `ApiSurface.types` is a name-keyed map, while `TypePackExpr.types`
		-- (whose parent carries `tag = "explicit"`) is an array of return types.
		return parent.tag == nil
	end
	return MAP_KEYS[key] == true
end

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
	local isArray = if #tbl > 0 then true elseif next(tbl) == nil then not forceObject else false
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
			obj[key] = toJsonValue(item, shouldForceObject(tbl, key))
		end
	end
	return json.object(obj)
end

local function serializeJson(data: unknown, isPretty: boolean?): string
	return json.serialize(toJsonValue(data, true), isPretty)
end

return serializeJson
