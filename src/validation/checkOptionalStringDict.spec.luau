local JestGlobals = require("@pkg/JestGlobals")

local checkOptionalStringDict = require("./checkOptionalStringDict")

local describe = JestGlobals.describe
local expect = JestGlobals.expect
local test = JestGlobals.test

describe("checkOptionalStringDict", function()
	test("accepts nil or string-keyed tables and rejects non-tables or non-string keys", function()
		expect(checkOptionalStringDict({}, "props")).toBeNil()
		expect(checkOptionalStringDict({ props = { a = 1, b = "two" } }, "props")).toBeNil()
		expect(checkOptionalStringDict({ props = "not a table" }, "props")).toBe(
			'"props" must be a dictionary with string keys, got string'
		)
		expect(checkOptionalStringDict({ props = { [1] = "bad" } }, "props")).toBe(
			'"props" keys must be string, got number'
		)
	end)
end)
