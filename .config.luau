return {
	luau = {
		languagemode = "strict",
		aliases = {
			lute = "~/.lute/typedefs/1.0.1/lute",
			std = "~/.lute/typedefs/1.0.1/std",
			lpm = "./.lpm",
			pkg = "./Packages",
			repo = ".",
		},
	},
	lute = {
		lint = {
			ruleconfigs = {
				if_same_then_else = {
					off = false,
				},
			},
		},
	},
}
