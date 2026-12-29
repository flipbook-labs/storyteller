local ControlTypes = require("@root/controls/ControlTypes")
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

describe("control constructors produce readable validation errors", function()
	test("createBooleanControl reports wrong default type", function()
		expect(function()
			createBooleanControl(("yes" :: unknown) :: boolean)
		end).toThrow(`Invalid Boolean control: "default" must be boolean, got string`)
	end)

	test("createStringControl reports wrong default type", function()
		expect(function()
			createStringControl((123 :: unknown) :: string)
		end).toThrow(`Invalid String control: "default" must be string, got number`)
	end)

	test("createColorControl reports wrong default type", function()
		expect(function()
			createColorControl(("red" :: unknown) :: Color3)
		end).toThrow(`Invalid Color control: "default" must be Color3, got string`)
	end)

	test("createDateControl reports wrong default type", function()
		expect(function()
			createDateControl((123 :: unknown) :: DateTime)
		end).toThrow(`Invalid Date control: "default" must be DateTime, got number`)
	end)

	test("createObjectControl reports wrong default type", function()
		expect(function()
			createObjectControl(("Workspace" :: unknown) :: Instance)
		end).toThrow(`Invalid Object control: "default" must be Instance, got string`)
	end)

	test("createNumberControl reports out-of-range default and wrong field types", function()
		expect(function()
			createNumberControl(1000, NumberRange.new(1, 100))
		end).toThrow(`Invalid Number control: default value "1000" must be a number within the range [1, 100]`)

		expect(function()
			createNumberControl(5, ({ 1, 100 } :: unknown) :: NumberRange)
		end).toThrow(`Invalid Number control: "range" must be NumberRange, got table`)
	end)

	test("createSliderControl reports out-of-range default and wrong field types", function()
		expect(function()
			createSliderControl(-5, NumberRange.new(0, 10))
		end).toThrow(`Invalid Slider control: default value "-5" must be a number within the range [0, 10]`)

		expect(function()
			createSliderControl(5, NumberRange.new(0, 10), ("1" :: unknown) :: number)
		end).toThrow(`Invalid Slider control: "step" must be number, got string`)
	end)

	test("createSelectControl reports invalid default and invalid items", function()
		expect(function()
			createSelectControl({ "A", "B" }, { default = "C" })
		end).toThrow(`Invalid Select control: value "C" not found in "items"`)

		expect(function()
			createSelectControl(({ "A" :: unknown, {} } :: unknown) :: { ControlTypes.StoryControlValue })
		end).toThrow(`Invalid Select control: "items[2]" must be`)
	end)

	test("createSelectControl validates false defaults against items", function()
		local valid = createSelectControl({ true, false }, { default = false })
		expect(valid.default).toBe(false)

		expect(function()
			createSelectControl({ true }, { default = false })
		end).toThrow(`Invalid Select control: value "false" not found in "items"`)
	end)

	test("createRadioControl reports invalid default", function()
		expect(function()
			createRadioControl({ "A", "B" }, { default = "C" })
		end).toThrow(`Invalid Radio control: value "C" not found in "items"`)
	end)

	test("createRadioControl validates false defaults against items", function()
		local valid = createRadioControl({ true, false }, { default = false })
		expect(valid.default).toBe(false)

		expect(function()
			createRadioControl({ true }, { default = false })
		end).toThrow(`Invalid Radio control: value "false" not found in "items"`)
	end)

	test("createCheckControl reports invalid default", function()
		expect(function()
			createCheckControl({ "A", "B" }, { default = { "C" } })
		end).toThrow(`Invalid Check control: value "C" not found in "items"`)
	end)

	test("createMultiSelectControl reports invalid default", function()
		expect(function()
			createMultiSelectControl({ "A", "B" }, { default = { "C" } })
		end).toThrow(`Invalid MultiSelect control: value "C" not found in "items"`)
	end)
end)
