local Root = assert(script:FindFirstAncestor("e2e"), "expected e2e ancestor")
local stories = assert(Root:FindFirstChild("stories"), "expected stories folder")

local Roact = require("@pkg/Roact")

return {
	storyRoots = {
		stories:FindFirstChild("hoarcekat"),
	},
	-- Packages are included for Hoarcekat to ensure the rendering logic does
	-- _not_ attempt to render the stories with them.
	packages = {
		Roact = Roact,
	},
}
