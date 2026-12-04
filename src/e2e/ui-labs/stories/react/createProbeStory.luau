local React = require("@pkg/React")
local ReactRoblox = require("@pkg/ReactRoblox")
local UILabs = require("@pkg/UILabs")

local ReactProbe = require("../ReactProbe")

-- Some projects build every story from one shared function like this one, so
-- each story module is a single call to it. This module has no `.story`
-- suffix, so Storyteller doesn't list it as a story of its own.
return function(label: string)
	return UILabs.CreateReactStory({
		react = React,
		reactRoblox = ReactRoblox,
		controls = {
			label = UILabs.String(label),
		},
	}, function(props)
		return React.createElement(ReactProbe, {
			text = props.controls.label,
		})
	end)
end
