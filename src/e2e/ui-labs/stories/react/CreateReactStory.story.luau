local React = require("@pkg/React")
local ReactRoblox = require("@pkg/ReactRoblox")
local UILabs = require("@pkg/UILabs")

local ReactProbe = require("../ReactProbe")

return UILabs.CreateReactStory({
	react = React,
	reactRoblox = ReactRoblox,
	controls = {
		label = UILabs.String("Hello"),
	},
}, function(props)
	return React.createElement(ReactProbe, {
		text = props.controls.label,
	})
end)
