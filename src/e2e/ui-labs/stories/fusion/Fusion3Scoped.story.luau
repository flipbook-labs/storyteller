local Fusion = require("@pkg/Fusion3")

local components = {
	Probe = function(scope: Fusion.Scope<typeof(Fusion)>, props: { target: GuiObject, text: Fusion.UsedAs<string> })
		return scope:New("TextLabel")({
			AutomaticSize = Enum.AutomaticSize.XY,
			Parent = props.target,
			Text = props.text,
			TextSize = 16,
		})
	end,
}

-- Fusion 0.3 creates its objects inside a scope. UI Labs builds `props.scope`
-- from `Fusion` and any extra tables in `scoped`, with each control as a Value
-- made in that scope.
return {
	fusion = Fusion,
	scoped = { components },
	controls = {
		label = "Hello",
	},
	story = function(props)
		props.scope:Probe({
			target = props.target,
			text = props.scope:Computed(function(use)
				return use(props.controls.label)
			end),
		})
	end,
}
