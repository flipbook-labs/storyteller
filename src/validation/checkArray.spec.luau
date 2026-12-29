local JestGlobals = require("@pkg/JestGlobals")

local checkArray = require("./checkArray")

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
		expect(checkArray({}, checkString, "items")).toBeNil()
		expect(checkArray({ "a", "b" }, checkString, "items")).toBeNil()
	end)

	test("reports non-table inputs, non-array tables, and bad elements", function()
		expect(checkArray("nope", checkString, "items")).toBe('"items" must be an array, got string')
		expect(checkArray({ foo = "bar" }, checkString, "items")).toBe('"items" must be an array')
		expect(checkArray({ [0] = "zero" }, checkString, "items")).toBe('"items" must be an array')
		expect(checkArray({ [1] = "a", [3] = "c" }, checkString, "items")).toBe('"items" must be an array')
		expect(checkArray({ "a" :: unknown, 2 }, checkString, "items")).toBe('"items[2]" must be string, got number')
	end)
end)
