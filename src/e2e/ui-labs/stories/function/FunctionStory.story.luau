return function(target: Frame)
	local label = Instance.new("TextLabel")
	label.AutomaticSize = Enum.AutomaticSize.XY
	label.Text = "Hello"
	label.TextSize = 16
	label.Parent = target

	return function()
		label:Destroy()
	end
end
