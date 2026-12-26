local React = require("@pkg/React")

local function ReactTextLabel(): React.ReactNode
	return (React.createElement("TextLabel", {
		Text = "Hello, World!",
	}) :: unknown) :: React.ReactNode
end

return {
	story = React.createElement(ReactTextLabel),
}
