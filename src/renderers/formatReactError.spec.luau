local JestGlobals = require("@pkg/JestGlobals")

local formatReactError = require("./formatReactError")

local describe = JestGlobals.describe
local expect = JestGlobals.expect
local test = JestGlobals.test

describe("primitive and nil errors", function()
	test("returns a string error as-is", function()
		expect(formatReactError("Boom during render")).toBe("Boom during render")
	end)

	test("falls back to Unknown error when err is nil", function()
		expect(formatReactError(nil)).toBe("Unknown error")
	end)

	test("stringifies non-string, non-table errors", function()
		expect(formatReactError(404)).toBe("404")
	end)
end)

describe("table-shaped errors", function()
	test("combines message and stack when stack does not include message", function()
		local err = {
			message = "Boom during render",
			stack = "Story.story:12\nReactFiberWorkLoop:44",
		}

		expect(formatReactError(err)).toBe("Boom during render\nStory.story:12\nReactFiberWorkLoop:44")
	end)

	test("avoids duplicating message when stack already contains it", function()
		local err = {
			message = "Boom during render",
			stack = "Error: Boom during render\nStory.story:12",
		}

		expect(formatReactError(err)).toBe("Error: Boom during render\nStory.story:12")
	end)

	test("uses message when stack is blank or missing", function()
		expect(formatReactError({
			message = "Boom during render",
			stack = "",
		})).toBe("Boom during render")

		expect(formatReactError({
			message = "Boom during render",
		})).toBe("Boom during render")
	end)

	test("uses stack when message is blank or missing", function()
		expect(formatReactError({
			message = "",
			stack = "Story.story:12",
		})).toBe("Story.story:12")

		expect(formatReactError({
			stack = "Story.story:12",
		})).toBe("Story.story:12")
	end)

	test("falls back to tostring when both message and stack are blank", function()
		local err = setmetatable({
			message = "",
			stack = "",
		}, {
			__tostring = function()
				return "CustomError"
			end,
		})

		expect(formatReactError(err)).toBe("CustomError")
	end)
end)

describe("component stack", function()
	test("appends componentStack with a single newline separator", function()
		local err = {
			message = "Boom during render",
			stack = "Story.story:12\n\n",
		}

		expect(formatReactError(err, {
			componentStack = "\n\n    in ThrowingStory\n    in StoryErrorBoundary",
		})).toBe("Boom during render\nStory.story:12\n    in ThrowingStory\n    in StoryErrorBoundary")
	end)

	test("omits blank or newline-only componentStack", function()
		expect(formatReactError("Boom during render", {
			componentStack = "",
		})).toBe("Boom during render")

		expect(formatReactError("Boom during render", {
			componentStack = "\n\n",
		})).toBe("Boom during render")
	end)
end)
