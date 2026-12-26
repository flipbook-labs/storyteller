local React = require("@pkg/React")

local ControlTypes = require("@root/controls/ControlTypes")
local createStory = require("@root/test-utils/createStory")

local StoryContainer = require("./StoryContainer")

local story = createStory<<unknown>>({
	controls = {
		text = "Hello, World!",
	},
	props = {
		static = "Static prop",
	},
	story = function(props)
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromOffset(100, 100)
		label.BackgroundColor3 = Color3.fromRGB(255, 0, 255)
		label.Text = props.controls.text

		return label
	end,
})

return {
	controls = {
		text = "Hello, World!",
	},
	story = function(props: { controls: ControlTypes.StoryControls? })
		return React.createElement(StoryContainer, {
			story = story,
			controls = props.controls,
			extraProps = {
				colorMode = "Light",
				locale = "en-us",
				script = script,
			},
			onError = function(message)
				print("onError", message)
			end,
		})
	end,
}
