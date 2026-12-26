local React = require("@pkg/React")

local function ReactTextLabel(): React.ReactNode
	return (React.createElement("TextLabel", {
		Text = "Hello, World!",
	}) :: unknown) :: React.ReactNode
end

return {
	story = function()
		return React.createElement(ReactTextLabel)
	end,
}
