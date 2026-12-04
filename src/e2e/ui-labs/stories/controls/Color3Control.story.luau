local React = require("@pkg/React")
local ReactRoblox = require("@pkg/ReactRoblox")
local UILabs = require("@pkg/UILabs")

local ReactProbe = require("../ReactProbe")

-- UI Labs turns a plain Color3 in `controls` into the control that
-- Datatype.Color3 makes.
return {
	react = React,
	reactRoblox = ReactRoblox,
	controls = {
		background = UILabs.Datatype.Color3(Color3.new(1, 0, 0)),
		foreground = Color3.new(0, 0, 1),
	},
	story = function(props)
		return React.createElement(ReactProbe, {
			text = `{props.controls.background} / {props.controls.foreground}`,
		})
	end,
}
