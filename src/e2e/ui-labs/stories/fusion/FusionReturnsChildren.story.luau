local Fusion = require("@pkg/Fusion3")
local UILabs = require("@pkg/UILabs")

-- A Fusion story can return its instances instead of parenting them to
-- `props.target`. UI Labs then puts whatever the story returns into the
-- story's container.
return UILabs.CreateFusionStory({
	fusion = Fusion,
	name = "Returns its children",
	summary = "A Fusion story that returns its instances instead of parenting them.",
	controls = {
		label = "Hello",
	},
}, function(props)
	return {
		props.scope:New("TextLabel")({
			AutomaticSize = Enum.AutomaticSize.XY,
			Text = props.scope:Computed(function(use)
				return use(props.controls.label)
			end),
			TextSize = 16,
		}),
	}
end)
