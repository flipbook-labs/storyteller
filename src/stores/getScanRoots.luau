local function getScanRoots(roots: { Instance }): { Instance }
	local unique: { Instance } = {}
	local seenRoots: { [Instance]: true } = {}
	for _, root in roots do
		if not seenRoots[root] then
			seenRoots[root] = true
			table.insert(unique, root)
		end
	end

	if #unique <= 1 then
		return unique
	end

	local scanRoots: { Instance } = {}
	for _, candidate in unique do
		local isCoveredByAncestor = false
		for _, other in unique do
			if other ~= candidate and other:IsAncestorOf(candidate) then
				isCoveredByAncestor = true
				break
			end
		end

		if not isCoveredByAncestor then
			table.insert(scanRoots, candidate)
		end
	end

	return scanRoots
end

return getScanRoots
