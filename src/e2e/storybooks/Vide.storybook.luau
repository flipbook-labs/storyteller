local Vide = require("@pkg/Vide")

local Root = assert(script:FindFirstAncestor("e2e"), "expected e2e ancestor")
local stories = assert(Root:FindFirstChild("stories"), "expected stories folder")

return {
	storyRoots = {
		stories:FindFirstChild("vide"),
	},
	packages = {
		Vide = Vide,
	},
}
