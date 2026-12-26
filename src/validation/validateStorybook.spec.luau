local JestGlobals = require("@pkg/JestGlobals")

local validateStorybook = require("./validateStorybook")

local describe = JestGlobals.describe
local expect = JestGlobals.expect
local test = JestGlobals.test

describe("validateStorybook", function()
	test("accepts valid storybooks and reports missing or invalid fields", function()
		local root = Instance.new("Folder")
		expect(validateStorybook({
			name = "UI",
			storyRoots = { root },
			packages = { React = {} },
		})).toBeNil()

		expect(validateStorybook("not a table")).toBe("expected a table, got string")
		expect(validateStorybook({})).toBe('missing required field "storyRoots" (expected an array of Instance)')
		expect(validateStorybook({
			storyRoots = "not an array",
		})).toBe('"storyRoots" must be an array, got string')
		expect(validateStorybook({
			storyRoots = { root :: unknown, "bad" },
		})).toBe('"storyRoots[2]" must be Instance, got string')
		expect(validateStorybook({
			name = false,
			storyRoots = {},
		})).toBe('"name" must be string, got boolean')
		expect(validateStorybook({
			storyRoots = {},
			packages = { [1] = {} },
		})).toBe('"packages" keys must be string, got number')

		root:Destroy()
	end)
end)
