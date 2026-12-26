local Root = assert(script:FindFirstAncestor("e2e"), "expected e2e ancestor")
local stories = assert(Root:FindFirstChild("stories"), "expected stories folder")

local React = require("@pkg/React")
local ReactRoblox = require("@pkg/ReactRoblox")

return {
	storyRoots = {
		stories:FindFirstChild("react"),
	},
	packages = {
		React = React,
		ReactRoblox = ReactRoblox,
	},
}
