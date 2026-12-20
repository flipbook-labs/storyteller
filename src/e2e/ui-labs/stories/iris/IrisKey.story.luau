local Iris = require("@pkg/Iris")

-- UI Labs calls the story once and passes each control as an Iris state. The
-- story connects its own widgets, and the connection's disconnect function is
-- the story's cleanup.
return {
	iris = Iris,
	controls = {
		label = "Hello",
	},
	story = function(props)
		return Iris:Connect(function()
			Iris.Text({ props.controls.label:get() })
		end)
	end,
}
