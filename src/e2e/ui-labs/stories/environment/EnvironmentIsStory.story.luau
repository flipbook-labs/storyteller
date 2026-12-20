local React = require("@pkg/React")
local ReactRoblox = require("@pkg/ReactRoblox")
local UILabs = require("@pkg/UILabs")

local ReactProbe = require("../ReactProbe")

-- UI Labs' Environment module reads a table that the UI Labs plugin injects
-- into the environment of every module it loads. IsStory() returns true only when that table is there.
return {
	react = React,
	reactRoblox = ReactRoblox,
	story = function()
		return React.createElement(ReactProbe, {
			text = if UILabs.Environment.IsStory() then "story" else "not a story",
		})
	end,
}
