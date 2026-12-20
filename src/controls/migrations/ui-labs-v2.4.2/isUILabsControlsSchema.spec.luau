local JestGlobals = require("@pkg/JestGlobals")
local UILabs = require("@pkg/UILabs")

local isUILabsControlsSchema = require("./isUILabsControlsSchema")

local expect = JestGlobals.expect
local test = JestGlobals.test

test("matches a schema of UI Labs controls", function()
	local folder = Instance.new("Folder")
	local matched = isUILabsControlsSchema({
		background = UILabs.Datatype.Color3(Color3.new(1, 0, 0)),
		target = UILabs.Object("Folder", folder),
	})

	expect(matched).toBe(true)
end)

test("matches UILabs.Object without a default instance", function()
	local matched = isUILabsControlsSchema({
		target = UILabs.Object("ModuleScript"),
	})

	expect(matched).toBe(true)
end)

test("matches a schema mixing UI Labs controls with plain values", function()
	local matched = isUILabsControlsSchema({
		background = UILabs.Datatype.Color3(Color3.new(1, 0, 0)),
		foreground = Color3.new(0, 0, 1),
		label = "Hello",
		count = 3,
		enabled = true,
	})

	expect(matched).toBe(true)
end)

test("rejects a schema with only plain values", function()
	local matched = isUILabsControlsSchema({
		foreground = Color3.new(0, 0, 1),
		label = "Hello",
		count = 3,
		enabled = true,
	})

	expect(matched).toBe(false)
end)

test("rejects an empty schema", function()
	local matched = isUILabsControlsSchema({})

	expect(matched).toBe(false)
end)

test("rejects a Storyteller v1.5.0 list control schema", function()
	local matched = isUILabsControlsSchema({
		size = { "Small", "Medium", "Large" },
	})

	expect(matched).toBe(false)
end)
