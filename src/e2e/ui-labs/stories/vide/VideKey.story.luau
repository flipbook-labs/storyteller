local Vide = require("@pkg/Vide")

local create = Vide.create

-- UI Labs passes each control as a Vide source.
return {
	vide = Vide,
	controls = {
		label = "Hello",
	},
	story = function(props)
		return create("TextLabel")({
			AutomaticSize = Enum.AutomaticSize.XY,
			Text = function()
				return props.controls.label()
			end,
			TextSize = 16,
		})
	end,
}
