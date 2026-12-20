local React = require("@pkg/React")
local ReactRoblox = require("@pkg/ReactRoblox")
local UILabs = require("@pkg/UILabs")

local ReactProbe = require("../ReactProbe")

local Workspace = game:GetService("Workspace")

return {
	react = React,
	reactRoblox = ReactRoblox,
	controls = {
		target = UILabs.Object("Workspace", Workspace),
	},
	story = function(props)
		return React.createElement(ReactProbe, {
			text = if props.controls.target then props.controls.target.Name else "nil",
		})
	end,
}
