local Fusion = require("@pkg/Fusion3")

-- Fusion 0.3 creates its objects inside a scope. UI Labs makes the story's
-- scope from the tables in `scoped` and passes it as `props.scope`, with each
-- control as a Value made in that scope.
return {
	fusion = Fusion,
	scoped = { Fusion },
	controls = {
		label = "Hello",
	},
	story = function(props)
		return props.scope:New("TextLabel")({
			AutomaticSize = Enum.AutomaticSize.XY,
			Parent = props.target,
			Text = props.scope:Computed(function(use)
				return use(props.controls.label)
			end),
			TextSize = 16,
		})
	end,
}
