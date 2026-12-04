local React = require("@pkg/React")
local ReactRoblox = require("@pkg/ReactRoblox")

local ReactProbe = require("../ReactProbe")

return {
	react = React,
	reactRoblox = ReactRoblox,
	controls = {
		label = "Hello",
	},
	story = function(props)
		return React.createElement(ReactProbe, {
			text = props.controls.label,
		})
	end,
}
