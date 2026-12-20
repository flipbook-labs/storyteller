local JestGlobals = require("@pkg/JestGlobals")

local validate = require("./validate")

local describe = JestGlobals.describe
local expect = JestGlobals.expect
local test = JestGlobals.test

describe("checkArray", function()
	local function checkString(item: unknown, path: string): string?
		if typeof(item) ~= "string" then
			return `"{path}" must be string, got {typeof(item)}`
		end
		return nil
	end

	test("returns nil for valid arrays including empty arrays", function()
		expect(validate.checkArray({}, checkString, "items")).toBeNil()
		expect(validate.checkArray({ "a", "b" }, checkString, "items")).toBeNil()
	end)

	test("reports non-table inputs, non-numeric keys, bad numeric keys, holes, and bad elements", function()
		expect(validate.checkArray("nope", checkString, "items")).toBe('"items" must be an array, got string')
		expect(validate.checkArray({ foo = "bar" }, checkString, "items")).toBe(
			'"items" must be an array, got string key "foo"'
		)
		expect(validate.checkArray({ [0] = "zero" }, checkString, "items")).toBe(
			'"items" must be a contiguous array starting at 1, got key 0'
		)
		expect(validate.checkArray({ [1] = "a", [3] = "c" }, checkString, "items")).toBe(
			'"items" must be a contiguous array (missing index 2)'
		)
		expect(validate.checkArray({ "a" :: unknown, 2 }, checkString, "items")).toBe(
			'"items[2]" must be string, got number'
		)
	end)
end)

describe("checkStringDict", function()
	test("accepts string-keyed tables and rejects non-tables or non-string keys", function()
		expect(validate.checkStringDict({ a = 1, b = "two" }, "props")).toBeNil()
		expect(validate.checkStringDict("not a table", "props")).toBe(
			'"props" must be a dictionary with string keys, got string'
		)
		expect(validate.checkStringDict({ [1] = "bad" }, "props")).toBe('"props" keys must be string, got number')
	end)
end)

describe("validateStorybook", function()
	test("accepts valid storybooks and reports missing or invalid fields", function()
		local root = Instance.new("Folder")
		expect(validate.validateStorybook({
			name = "UI",
			storyRoots = { root },
			packages = { React = {} },
		})).toBeNil()

		expect(validate.validateStorybook("not a table")).toBe("expected a table, got string")
		expect(validate.validateStorybook({})).toBe(
			'missing required field "storyRoots" (expected an array of Instance)'
		)
		expect(validate.validateStorybook({
			storyRoots = "not an array",
		})).toBe('"storyRoots" must be an array, got string')
		expect(validate.validateStorybook({
			storyRoots = { root :: unknown, "bad" },
		})).toBe('"storyRoots[2]" must be Instance, got string')
		expect(validate.validateStorybook({
			name = false,
			storyRoots = {},
		})).toBe('"name" must be string, got boolean')
		expect(validate.validateStorybook({
			storyRoots = {},
			packages = { [1] = {} },
		})).toBe('"packages" keys must be string, got number')

		root:Destroy()
	end)
end)
