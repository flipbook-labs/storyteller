-- A generic story builds its own UI in `target`, and listens for control
-- changes through `subscribe`.
return {
	controls = {
		label = "Hello",
	},
	render = function(props)
		local label = Instance.new("TextLabel")
		label.AutomaticSize = Enum.AutomaticSize.XY
		label.Text = props.controls.label
		label.TextSize = 16
		label.Parent = props.target

		local unsubscribe = props.subscribe(function(values)
			label.Text = values.label
		end)

		return function()
			unsubscribe()
			label:Destroy()
		end
	end,
}
