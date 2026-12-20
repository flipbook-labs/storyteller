local React = require("@pkg/React")
local ReactRoblox = require("@pkg/ReactRoblox")
local UILabs = require("@pkg/UILabs")

local ReactProbe = require("../ReactProbe")

-- A control group nests its controls under the group's key.
return {
	react = React,
	reactRoblox = ReactRoblox,
	controls = {
		text = UILabs.ControlGroup({
			label = UILabs.String("Hello"),
		}),
	},
	story = function(props)
		return React.createElement(ReactProbe, {
			text = props.controls.text.label,
		})
	end,
}
