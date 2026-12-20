local JestGlobals = require("@pkg/JestGlobals")
local UILabs = require("@pkg/UILabs")

local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local migrateControlsSchema = require("./migrateControlsSchema")

type StoryControlsSchema = ControlTypes.StoryControlsSchema

local describe = JestGlobals.describe
local expect = JestGlobals.expect
local test = JestGlobals.test

local function expectReadableError(schema: unknown): string
	local ok, err = pcall(function()
		migrateControlsSchema(schema :: StoryControlsSchema)
	end)

	expect(ok).toBe(false)

	local message = tostring(err)
	expect(message).toMatch("^Invalid controls schema:")
	expect(message).never.toMatch("<cyclic>")
	expect(message).never.toMatch("input did not match")
	expect(message).never.toMatch("custom<")
	expect(message).never.toMatch("%^%^%^")
	return message
end

describe("valid schemas", function()
	test("returns a valid StoryControlsSchema unchanged", function()
		local schema: StoryControlsSchema = {
			label = "Hello",
			count = {
				type = ControlType.Number,
				default = 5,
				range = NumberRange.new(0, 10),
			},
		}

		expect(migrateControlsSchema(schema)).toBe(schema)
	end)

	test("migrates a legacy Storyteller v1.5.0 schema", function()
		local legacySchema: unknown = {
			size = { "Small", "Medium", "Large" },
			enabled = true,
		}
		local migrated = migrateControlsSchema(legacySchema :: StoryControlsSchema)

		expect(migrated).toMatchObject({
			size = {
				type = ControlType.Select,
				items = { "Small", "Medium", "Large" },
				default = "Small",
			},
			enabled = true,
		})
	end)

	test("migrates a UI Labs schema", function()
		local schema: unknown = {
			label = UILabs.String("Hello"),
		}
		local migrated = migrateControlsSchema(schema :: StoryControlsSchema)

		expect(migrated).toMatchObject({
			label = {
				type = ControlType.String,
				default = "Hello",
			},
		})
	end)
end)

describe("readable validation errors", function()
	test("reports when schema is not a table", function()
		local message = expectReadableError("not a table")

		expect(message).toMatch("Invalid controls schema")
		expect(message).toMatch("expected a table, got string")
	end)

	test("reports non-string control keys", function()
		local message = expectReadableError({
			[1] = "hello",
		})

		expect(message).toMatch("control keys must be strings, got number")
	end)

	test("pinpoints the control name and range constraint for out-of-range Number defaults", function()
		local message = expectReadableError({
			count = {
				type = ControlType.Number,
				default = -10,
				range = NumberRange.new(0, 100),
			},
		})

		expect(message).toMatch('control "count" %(Number%)')
		expect(message).toMatch('default value "%-10" must be a number within the range %[0, 100%]')
	end)

	test("pinpoints wrong field types on typed controls", function()
		local rangeMessage = expectReadableError({
			count = {
				type = ControlType.Number,
				range = { 0, 100 },
			},
		})
		expect(rangeMessage).toMatch('control "count" %(Number%)')
		expect(rangeMessage).toMatch('"range" must be NumberRange, got table')

		local defaultMessage = expectReadableError({
			enabled = {
				type = ControlType.Boolean,
				default = "yes",
			},
		})
		expect(defaultMessage).toMatch('control "enabled" %(Boolean%)')
		expect(defaultMessage).toMatch('"default" must be boolean, got string')

		local colorMessage = expectReadableError({
			tint = {
				type = ControlType.Color,
				default = "red",
			},
		})
		expect(colorMessage).toMatch('control "tint" %(Color%)')
		expect(colorMessage).toMatch('"default" must be Color3, got string')
	end)

	test("reports missing required fields on list controls", function()
		local message = expectReadableError({
			size = {
				type = ControlType.Select,
				default = "Small",
			},
		})

		expect(message).toMatch('control "size" %(Select%)')
		expect(message).toMatch('missing required field "items"')
	end)

	test("reports invalid elements inside items arrays", function()
		local message = expectReadableError({
			size = {
				type = ControlType.Select,
				items = { "Small" :: unknown, {} },
			},
		})

		expect(message).toMatch('control "size" %(Select%)')
		expect(message).toMatch('"items%[2%]" must be')
		expect(message).toMatch("got table")
	end)

	test("reports when Select or MultiSelect default is not in items", function()
		local selectMessage = expectReadableError({
			size = {
				type = ControlType.Select,
				items = { "Small", "Large" },
				default = "XL",
			},
		})
		expect(selectMessage).toMatch('control "size" %(Select%)')
		expect(selectMessage).toMatch("value \"XL\" not found in 'items'")

		local multiMessage = expectReadableError({
			tags = {
				type = ControlType.MultiSelect,
				items = { "A", "B" },
				default = "A",
			},
		})
		expect(multiMessage).toMatch('control "tags" %(MultiSelect%)')
		expect(multiMessage).toMatch('"default" must be an array')
		expect(multiMessage).toMatch("got string")
	end)

	test("reports unknown control types and lists valid types", function()
		local message = expectReadableError({
			size = {
				type = "Dropdown",
				items = { "Small", "Large" },
			},
		})

		expect(message).toMatch('control "size" has unknown type "Dropdown"')
		expect(message).toMatch("Select")
		expect(message).toMatch("Number")
	end)

	test("reports non-string type fields", function()
		local message = expectReadableError({
			size = {
				type = 123,
			},
		})

		expect(message).toMatch('control "size" has invalid "type" field')
		expect(message).toMatch("expected string, got number")
	end)

	test("reports unsupported non-table control values", function()
		local message = expectReadableError({
			position = Vector3.new(1, 2, 3),
		})

		expect(message).toMatch('control "position" has unsupported value type "Vector3"')
	end)

	test("reports plain tables missing a type field", function()
		local message = expectReadableError({
			speed = {
				min = 0,
				max = 10,
			},
		})

		expect(message).toMatch('control "speed" is a table without a "type" field')
	end)

	test("reports legacy list controls mixed with newer control formats", function()
		local message = expectReadableError({
			color = Color3.new(1, 0, 0),
			size = { "Small", "Medium", "Large" },
		})

		expect(message).toMatch('control "size"')
		expect(message).toMatch("legacy list control")
		expect(message).never.toMatch("got nil")
	end)

	test("reports unsupported UI Labs controls and UI Labs ControlGroups", function()
		local unsupportedMessage = expectReadableError({
			offset = {
				EntryType = "Control",
				Type = "Vector3",
			},
			-- Mixing with a Storyteller control prevents the UI Labs migrator from silently dropping it.
			label = {
				type = ControlType.String,
				default = "Hi",
			},
		})
		expect(unsupportedMessage).toMatch('control "offset"')
		expect(unsupportedMessage).toMatch('unsupported UI Labs control type "Vector3"')

		local groupMessage = expectReadableError({
			group = UILabs.ControlGroup({
				toggle = UILabs.Boolean(false),
			}),
		})
		expect(groupMessage).toMatch('control "group"')
		expect(groupMessage).toMatch("UI Labs ControlGroup")

		local mixedMessage = expectReadableError({
			label = UILabs.String("Hello"),
			count = {
				type = ControlType.Number,
				default = 5,
			},
		})
		expect(mixedMessage).toMatch('control "label"')
		expect(mixedMessage).toMatch('UI Labs "String" control')
	end)

	test("reports readable errors when a migrated UI Labs schema is invalid", function()
		local message = expectReadableError({
			count = UILabs.Number(500, 0, 100),
		})

		expect(message).toMatch('control "count" %(Number%)')
		expect(message).toMatch('default value "500" must be a number within the range %[0, 100%]')
	end)

	test("reports multiple invalid controls in sorted key order", function()
		local message = expectReadableError({
			zebra = Vector3.new(),
			alpha = {
				type = "UnknownType",
			},
		})

		local alphaPos = message:find('control "alpha"', 1, true)
		local zebraPos = message:find('control "zebra"', 1, true)
		expect(alphaPos).toBeDefined()
		expect(zebraPos).toBeDefined()
		expect((alphaPos :: number) < (zebraPos :: number)).toBe(true)
	end)

	test("dispatches to a narrow validator for every ControlType", function()
		for _, controlType in ControlType do
			local message = expectReadableError({
				sample = {
					type = controlType,
					default = Vector3.new(),
				},
			})

			expect(message).toMatch(`control "sample" %({controlType}%)`)
			expect(message).never.toMatch("unknown type")
		end
	end)
end)
