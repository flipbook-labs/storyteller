local React = require("@pkg/React")
local ReactRoblox = require("@pkg/ReactRoblox")
local UILabs = require("@pkg/UILabs")

local ReactProbe = require("../ReactProbe")

return {
	react = React,
	reactRoblox = ReactRoblox,
	controls = {
		label = UILabs.String("Hello"),
		count = UILabs.Number(3, 0, 10, 1),
		enabled = UILabs.Boolean(true),
	},
	story = function(props)
		return React.createElement(ReactProbe, {
			text = `{props.controls.label} {props.controls.count} {props.controls.enabled}`,
		})
	end,
}
