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
			Text = function()
				return props.controls.label()
			end,
		})
	end,
}
