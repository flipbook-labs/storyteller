local React = require("@pkg/React")
local ReactRoblox = require("@pkg/ReactRoblox")
local UILabs = require("@pkg/UILabs")

local ReactProbe = require("../ReactProbe")

return {
	react = React,
	reactRoblox = ReactRoblox,
	controls = {
		volume = UILabs.Slider(3, 0, 10, 1),
	},
	story = function(props)
		return React.createElement(ReactProbe, {
			text = tostring(props.controls.volume),
		})
	end,
}
