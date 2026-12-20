local UILabs = require("@pkg/UILabs")
local Vide = require("@pkg/Vide")

local create = Vide.create

-- A Choose control arrives as a Vide source like any other control, so a
-- story can pass it to `Vide.switch` to show one of several sections.
local function section(text: string)
	return function()
		return create("TextLabel")({
			AutomaticSize = Enum.AutomaticSize.XY,
			Text = text,
			TextSize = 16,
		})
	end
end

return {
	vide = Vide,
	summary = "A Vide story that switches between sections with a Choose control.",
	controls = {
		section = UILabs.Choose({ "Hello", "Bye" }),
	},
	story = function(props)
		return create("Frame")({
			AutomaticSize = Enum.AutomaticSize.XY,
			[1] = Vide.switch(props.controls.section)({
				Hello = section("Hello"),
				Bye = section("Bye"),
			}),
		})
	end,
}
