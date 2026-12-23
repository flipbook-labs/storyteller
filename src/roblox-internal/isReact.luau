--[[
	This function is used to differentiate between React and legacy Roact only
	for the consumption of Roblox Internal storybooks.
]]
local function isReact(maybeModule: unknown): boolean
	if typeof(maybeModule) ~= "table" then
		return false
	end

	local maybeReact = maybeModule :: { [string]: unknown }
	-- Legacy Roact is a strict table, and indexing it directly throws an error
	-- if a member doesn't exist. Check `useState` with rawget so legacy Roact
	-- returns false instead of throwing.
	return (maybeReact.Ref == "ref" and maybeReact.Children == "children") or rawget(maybeReact, "useState") ~= nil
end

return isReact
