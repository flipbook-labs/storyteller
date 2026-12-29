local function formatTypeList(types: { string }, extra: string?): string
	local items = if extra then table.clone(types) else types
	if extra then
		table.insert(items, extra)
	end

	if #items == 0 then
		return ""
	elseif #items == 1 then
		return items[1]
	elseif #items == 2 then
		return `{items[1]} or {items[2]}`
	end

	local leading = table.concat(items, ", ", 1, #items - 1)
	return `{leading}, or {items[#items]}`
end

return formatTypeList
