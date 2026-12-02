local React = require("@pkg/React")
local ReactRoblox = require("@pkg/ReactRoblox")
local UILabs = require("@pkg/UILabs")

local ReactProbe = require("../ReactProbe")

-- An EnumList shows its keys, and passes the story the value of the chosen key.
return {
	react = React,
	reactRoblox = ReactRoblox,
	controls = {
		textSize = UILabs.EnumList({
			Small = 12,
			Large = 24,
		}, "Large"),
	},
	story = function(props)
		return React.createElement(ReactProbe, {
			text = tostring(props.controls.textSize),
		})
	end,
}
