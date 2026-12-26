local expect = require("@std/test/assert")
local json = require("@std/json")
local test = require("@std/test")

local serializeJson = require("./serializeJson")

test.case("preserves TypePackExpr.types arrays while keeping ApiSurface.types as an object", function()
	local serialized = serializeJson({
		schemaVersion = 1,
		values = {},
		types = {
			Callback = {
				name = "Callback",
				type = {
					tag = "function",
					returns = {
						tag = "explicit",
						types = {
							{ tag = "reference", name = "string" },
							{ tag = "reference", name = "number" },
						},
					},
				},
			},
		},
	})

	local decoded = json.deserialize(serialized) :: {
		types: {
			Callback: {
				type: {
					returns: {
						types: { { name: string } },
					},
				},
			},
		},
	}
	expect.eq(decoded.types.Callback.type.returns.types[1].name, "string")
	expect.eq(decoded.types.Callback.type.returns.types[2].name, "number")
end)

test.case("serializes empty ApiSurface.types as object and empty TypePackExpr.types as array", function()
	local emptySurface = serializeJson({
		schemaVersion = 1,
		values = {},
		types = {},
	})
	expect.eq(emptySurface:find('"types":{}', 1, true) ~= nil, true)

	local emptyPack = serializeJson({
		tag = "explicit",
		types = {},
	})
	expect.eq(emptyPack:find('"types":[]', 1, true) ~= nil, true)
end)
