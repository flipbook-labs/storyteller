local Roact = require("@pkg/Roact")

local Root = assert(script:FindFirstAncestor("e2e"), "expected e2e ancestor")
local stories = assert(Root:FindFirstChild("stories"), "expected stories folder")

return {
	storyRoots = {
		stories:FindFirstChild("roact"),
	},
	packages = {
		Roact = Roact,
	},
}
