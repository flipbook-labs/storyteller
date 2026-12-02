return function(target: Frame)
	local label = Instance.new("TextLabel")
	label.Text = "Hello"
	label.Parent = target

	return function()
		label:Destroy()
	end
end
