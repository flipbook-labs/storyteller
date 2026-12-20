local Roact = require("@pkg/Roact")

return {
	roact = Roact,
	controls = {
		label = "Hello",
	},
	story = function(props)
		return Roact.createElement("TextLabel", {
			AutomaticSize = Enum.AutomaticSize.XY,
			Text = props.controls.label,
			TextSize = 16,
		})
	end,
}
