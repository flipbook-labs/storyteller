local React = require("@pkg/React")
local ReactRoblox = require("@pkg/ReactRoblox")
local UILabs = require("@pkg/UILabs")

local ReactProbe = require("../ReactProbe")

return {
	react = React,
	reactRoblox = ReactRoblox,
	controls = {
		size = UILabs.Choose({ "Small", "Large" }, 2),
	},
	story = function(props)
		return React.createElement(ReactProbe, {
			text = props.controls.size,
		})
	end,
}
