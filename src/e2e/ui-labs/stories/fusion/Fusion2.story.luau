local Fusion = require("@pkg/Fusion")

local Computed = Fusion.Computed
local New = Fusion.New

-- Fusion 0.2 has no scopes, so UI Labs passes each control as a Value.
return {
	fusion = Fusion,
	controls = {
		label = "Hello",
	},
	story = function(props)
		return New("TextLabel")({
			AutomaticSize = Enum.AutomaticSize.XY,
			Parent = props.target,
			Text = Computed(function()
				return props.controls.label:get()
			end),
			TextSize = 16,
		})
	end,
}
