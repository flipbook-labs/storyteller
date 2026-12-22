local React = require("@pkg/React")

-- Renders the TextLabel that ui-labs.spec reads a story's output from.
local function ReactProbe(props: {
	text: string,
}): React.ReactNode
	return (
		React.createElement("TextLabel", {
			AutomaticSize = Enum.AutomaticSize.XY,
			Text = props.text,
			TextSize = 16,
		}) :: unknown
	) :: React.ReactNode
end

return ReactProbe
