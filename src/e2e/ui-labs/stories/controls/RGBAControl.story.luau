local React = require("@pkg/React")
local ReactRoblox = require("@pkg/ReactRoblox")
local UILabs = require("@pkg/UILabs")

local ReactProbe = require("../ReactProbe")

-- An RGBA control passes the story a table holding both the color and its
-- transparency.
return {
	react = React,
	reactRoblox = ReactRoblox,
	controls = {
		background = UILabs.RGBA(Color3.new(1, 0, 0), 0.5),
	},
	story = function(props)
		return React.createElement(ReactProbe, {
			text = `{props.controls.background.Color} @ {props.controls.background.Transparency}`,
		})
	end,
}
