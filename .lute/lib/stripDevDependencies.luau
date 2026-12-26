--[[
	Wally installs `[dev-dependencies]` into a separate `DevPackages` folder,
	while Storyteller's Rojo projects only mount `Packages`. So `wally.toml`
	keeps test and renderer packages under `[dependencies]` after a
	`# [dev-dependencies]` marker so local installs put every package in
	`Packages`. This strips everything from that marker to the next TOML section
	or the end of the file, and errors if the marker is missing.
]]
local function stripDevDependencies(manifest: string): string
	local keptLines: { string } = {}
	local isSkipping = false
	local hasDevDependencies = false

	for _, rawLine in manifest:split("\n") do
		local line = rawLine:gsub("\r$", "")
		local trimmed = line:match("^%s*(.-)%s*$") or ""

		if isSkipping then
			if trimmed:match("^%[.+%]$") then
				isSkipping = false
				if #keptLines > 0 then
					table.insert(keptLines, "")
				end
				table.insert(keptLines, line)
			end
		elseif trimmed:match("^#%s*%[dev%-dependencies%]%s*$") then
			hasDevDependencies = true
			isSkipping = true
			while #keptLines > 0 and keptLines[#keptLines]:match("^%s*$") do
				table.remove(keptLines)
			end
		else
			table.insert(keptLines, line)
		end
	end

	assert(hasDevDependencies, 'expected a "# [dev-dependencies]" marker in wally.toml')

	while #keptLines > 0 and keptLines[#keptLines]:match("^%s*$") do
		table.remove(keptLines)
	end

	return table.concat(keptLines, "\n") .. "\n"
end

return stripDevDependencies
