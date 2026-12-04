local Roact = require("@pkg/Roact")

return {
	roact = Roact,
	controls = {
		label = "Hello",
	},
	story = function(props)
		return Roact.createElement("TextLabel", {
			Text = props.controls.label,
		})
	end,
}
