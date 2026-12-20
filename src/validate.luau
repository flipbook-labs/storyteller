local function formatLiteral(value: unknown): string
	if typeof(value) == "string" then
		return `"{value}"`
	end
	return tostring(value)
end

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
	local badNonNumberKeys: { string } = {}
	local badNumericKeys: { number } = {}
	local count = 0
	local maxIndex = 0

	for key in tbl do
		if typeof(key) ~= "number" then
			table.insert(badNonNumberKeys, `{typeof(key)} key {formatLiteral(key)}`)
		elseif key < 1 or math.floor(key) ~= key or key ~= key then
			table.insert(badNumericKeys, key)
		else
			count += 1
			if key > maxIndex then
				maxIndex = key
			end
		end
	end

	if #badNonNumberKeys > 0 then
		table.sort(badNonNumberKeys)
		return `{subject} must be an array, got {badNonNumberKeys[1]}`
	end

	if #badNumericKeys > 0 then
		table.sort(badNumericKeys)
		return `{subject} must be a contiguous array starting at 1, got key {badNumericKeys[1]}`
	end

	if count ~= maxIndex then
		for index = 1, maxIndex do
			if tbl[index] == nil then
				return `{subject} must be a contiguous array (missing index {index})`
			end
		end
	end

	for index = 1, maxIndex do
		local elemPath = if path then `{path}[{index}]` else `[{index}]`
		local problem = checkElement(tbl[index], elemPath)
		if problem then
			return problem
		end
	end

	return nil
end

local function checkStringDict(value: unknown, path: string?): string?
	if typeof(value) ~= "table" then
		if path then
			return `"{path}" must be a dictionary with string keys, got {typeof(value)}`
		end
		return `expected a dictionary with string keys, got {typeof(value)}`
	end

	local tbl = value :: { [unknown]: unknown }
	local badKeyTypes: { string } = {}

	for key in tbl do
		if typeof(key) ~= "string" then
			table.insert(badKeyTypes, typeof(key))
		end
	end

	if #badKeyTypes > 0 then
		table.sort(badKeyTypes)
		local keySubject = if path then `"{path}" keys` else "keys"
		return `{keySubject} must be string, got {badKeyTypes[1]}`
	end

	return nil
end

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

local function checkOptionalStringDict(tbl: { [unknown]: unknown }, key: string): string?
	local value = tbl[key]
	if value == nil then
		return nil
	end
	return checkStringDict(value, key)
end

local function checkInstanceElement(item: unknown, path: string): string?
	if typeof(item) ~= "Instance" then
		return `"{path}" must be Instance, got {typeof(item)}`
	end
	return nil
end

-- Mirrors types.Storybook.
local function validateStorybook(value: unknown): string?
	if typeof(value) ~= "table" then
		return `expected a table, got {typeof(value)}`
	end

	local tbl = value :: { [unknown]: unknown }
	if tbl.storyRoots == nil then
		return 'missing required field "storyRoots" (expected an array of Instance)'
	end

	return checkArray(tbl.storyRoots, checkInstanceElement, "storyRoots")
		or checkFieldType(tbl, "name", "string")
		or checkOptionalStringDict(tbl, "packages")
end

-- Mirrors types.StoryDefinitionSource.
local function validateStoryDefinitionSource(value: unknown): string?
	if typeof(value) ~= "table" then
		return `expected a table, got {typeof(value)}`
	end

	local tbl = value :: { [unknown]: unknown }
	if tbl.story == nil then
		return 'missing required field "story"'
	end

	return checkFieldType(tbl, "id", "string")
		or checkFieldType(tbl, "name", "string")
		or checkFieldType(tbl, "summary", "string")
		or checkOptionalStringDict(tbl, "controls")
		or checkOptionalStringDict(tbl, "packages")
		or checkOptionalStringDict(tbl, "props")
end

-- Mirrors types.StoryGroupSource. Key discipline on `stories` is enforced by
-- normalizeStoryModule so mixed keys surface an actionable error.
local function validateStoryGroupSource(value: unknown): string?
	if typeof(value) ~= "table" then
		return `expected a table, got {typeof(value)}`
	end

	local tbl = value :: { [unknown]: unknown }
	return checkFieldType(tbl, "stories", "table", true)
		or checkFieldType(tbl, "name", "string")
		or checkFieldType(tbl, "summary", "string")
		or checkOptionalStringDict(tbl, "controls")
		or checkOptionalStringDict(tbl, "packages")
		or checkOptionalStringDict(tbl, "props")
end

-- Mirrors types.StoryModuleSource.
local function validateStoryModuleSource(value: unknown): string?
	if typeof(value) ~= "table" then
		return `expected a story table or function, got {typeof(value)}`
	end

	local tbl = value :: { [unknown]: unknown }
	if tbl.stories ~= nil then
		return validateStoryGroupSource(tbl)
	end

	if tbl.story ~= nil then
		return validateStoryDefinitionSource(tbl)
	end

	return 'missing required field "story" (or "stories" for a story group)'
end

return {
	formatLiteral = formatLiteral,
	checkArray = checkArray,
	checkStringDict = checkStringDict,
	checkFieldType = checkFieldType,
	checkOptionalStringDict = checkOptionalStringDict,
	validateStorybook = validateStorybook,
	validateStoryDefinitionSource = validateStoryDefinitionSource,
	validateStoryGroupSource = validateStoryGroupSource,
	validateStoryModuleSource = validateStoryModuleSource,
}
