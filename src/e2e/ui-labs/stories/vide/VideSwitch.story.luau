local UILabs = require("@pkg/UILabs")
local Vide = require("@pkg/Vide")

local create = Vide.create

-- A Choose control arrives as a Vide source like any other control, so a
-- story can pass it to `Vide.switch` to show one of several sections.
local function section(text: string)
	return function()
		return create("TextLabel")({
			Text = text,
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
			Vide.switch(props.controls.section)({
				Hello = section("Hello"),
				Bye = section("Bye"),
			}),
		})
	end,
}
