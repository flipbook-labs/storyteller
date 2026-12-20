local React = require("@pkg/React")
local ReactRoblox = require("@pkg/ReactRoblox")
local UILabs = require("@pkg/UILabs")

local ReactProbe = require("../ReactProbe")

-- Without an index, a Choose control starts on the first item in its list.
return {
	react = React,
	reactRoblox = ReactRoblox,
	controls = {
		colorMode = UILabs.Choose({ "Dark", "Light" }),
	},
	story = function(props)
		return React.createElement(ReactProbe, {
			text = props.controls.colorMode,
		})
	end,
}
