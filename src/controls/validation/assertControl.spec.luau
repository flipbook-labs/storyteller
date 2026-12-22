local JestGlobals = require("@pkg/JestGlobals")

local createBooleanControl = require("@root/controls/constructors/createBooleanControl")
local createCheckControl = require("@root/controls/constructors/createCheckControl")
local createColorControl = require("@root/controls/constructors/createColorControl")
local createDateControl = require("@root/controls/constructors/createDateControl")
local createMultiSelectControl = require("@root/controls/constructors/createMultiSelectControl")
local createNumberControl = require("@root/controls/constructors/createNumberControl")
local createObjectControl = require("@root/controls/constructors/createObjectControl")
local createRadioControl = require("@root/controls/constructors/createRadioControl")
local createSelectControl = require("@root/controls/constructors/createSelectControl")
local createSliderControl = require("@root/controls/constructors/createSliderControl")
local createStringControl = require("@root/controls/constructors/createStringControl")

local describe = JestGlobals.describe
local expect = JestGlobals.expect
local test = JestGlobals.test

local function expectReadableError(callback: () -> ()): string
	local ok, err = pcall(function(): unknown
		callback()
		return nil
	end)

	expect(ok).toBe(false)

	local message = tostring(err)
	expect(message).never.toMatch("<cyclic>")
	expect(message).never.toMatch("input did not match")
	expect(message).never.toMatch("custom<")
	expect(message).never.toMatch("%^%^%^")
	return message
end

describe("control constructors produce readable validation errors", function()
	test("createBooleanControl reports wrong default type", function()
		local invalid: unknown = "yes"
		local message = expectReadableError(function()
			createBooleanControl(invalid :: boolean)
		end)

		expect(message).toMatch('Invalid Boolean control: "default" must be boolean, got string')
	end)

	test("createStringControl reports wrong default type", function()
		local invalid: unknown = 123
		local message = expectReadableError(function()
			createStringControl(invalid :: string)
		end)

		expect(message).toMatch('Invalid String control: "default" must be string, got number')
	end)

	test("createColorControl reports wrong default type", function()
		local invalid: unknown = "red"
		local message = expectReadableError(function()
			createColorControl(invalid :: Color3)
		end)

		expect(message).toMatch('Invalid Color control: "default" must be Color3, got string')
	end)

	test("createDateControl reports wrong default type", function()
		local invalid: unknown = 123
		local message = expectReadableError(function()
			createDateControl(invalid :: DateTime)
		end)

		expect(message).toMatch('Invalid Date control: "default" must be DateTime, got number')
	end)

	test("createObjectControl reports wrong default type", function()
		local invalid: unknown = "Workspace"
		local message = expectReadableError(function()
			createObjectControl(invalid :: Instance)
		end)

		expect(message).toMatch('Invalid Object control: "default" must be Instance, got string')
	end)

	test("createNumberControl reports out-of-range default and wrong field types", function()
		local rangeMessage = expectReadableError(function()
			createNumberControl(1000, NumberRange.new(1, 100))
		end)
		expect(rangeMessage).toMatch(
			'Invalid Number control: default value "1000" must be a number within the range %[1, 100%]'
		)

		local invalidRange: unknown = { 1, 100 }
		local typeMessage = expectReadableError(function()
			createNumberControl(5, invalidRange :: NumberRange)
		end)
		expect(typeMessage).toMatch('Invalid Number control: "range" must be NumberRange, got table')
	end)

	test("createSliderControl reports out-of-range default and wrong field types", function()
		local rangeMessage = expectReadableError(function()
			createSliderControl(-5, NumberRange.new(0, 10))
		end)
		expect(rangeMessage).toMatch(
			'Invalid Slider control: default value "%-5" must be a number within the range %[0, 10%]'
		)

		local invalidStep: unknown = "1"
		local typeMessage = expectReadableError(function()
			createSliderControl(5, NumberRange.new(0, 10), invalidStep :: number)
		end)
		expect(typeMessage).toMatch('Invalid Slider control: "step" must be number, got string')
	end)

	test("createSelectControl reports invalid default and invalid items", function()
		local defaultMessage = expectReadableError(function()
			createSelectControl({ "A", "B" }, { default = "C" })
		end)
		expect(defaultMessage).toMatch("Invalid Select control: value \"C\" not found in 'items'")

		local invalidItems: unknown = { "A" :: unknown, {} }
		local itemsMessage = expectReadableError(function()
			createSelectControl(invalidItems :: { string })
		end)
		expect(itemsMessage).toMatch('Invalid Select control: "items%[2%]" must be')
		expect(itemsMessage).toMatch("got table")
	end)

	test("createRadioControl reports invalid default", function()
		local message = expectReadableError(function()
			createRadioControl({ "A", "B" }, { default = "C" })
		end)

		expect(message).toMatch("Invalid Radio control: value \"C\" not found in 'items'")
	end)

	test("createCheckControl reports invalid default", function()
		local message = expectReadableError(function()
			createCheckControl({ "A", "B" }, { default = { "C" } })
		end)

		expect(message).toMatch("Invalid Check control: value \"C\" not found in 'items'")
	end)

	test("createMultiSelectControl reports invalid default", function()
		local message = expectReadableError(function()
			createMultiSelectControl({ "A", "B" }, { default = { "C" } })
		end)

		expect(message).toMatch("Invalid MultiSelect control: value \"C\" not found in 'items'")
	end)
end)
