local React = require("@pkg/React")
local ReactRoblox = require("@pkg/ReactRoblox")
local UILabs = require("@pkg/UILabs")

local ReactProbe = require("../ReactProbe")

-- Ordered sets a control's position in the controls panel. The spec checks
-- only that each value still reaches the story.
return {
	react = React,
	reactRoblox = ReactRoblox,
	controls = {
		second = UILabs.Ordered(UILabs.String("World"), 2),
		first = UILabs.Ordered(UILabs.String("Hello"), 1),
	},
	story = function(props)
		return React.createElement(ReactProbe, {
			text = `{props.controls.first} {props.controls.second}`,
		})
	end,
}
