local React = require("@pkg/React")
local ReactRoblox = require("@pkg/ReactRoblox")

local ReactProbe = require("../ReactProbe")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- UI Labs calls a story's `cleanup` when the story unmounts. The attribute is
-- how ui-labs.spec sees that it ran, since the story and the spec load
-- separate copies of every module.
return {
	react = React,
	reactRoblox = ReactRoblox,
	cleanup = function()
		ReplicatedStorage:SetAttribute("UILabsFixtureCleanup", true)
	end,
	story = function()
		return React.createElement(ReactProbe, {
			text = "Hello",
		})
	end,
}
