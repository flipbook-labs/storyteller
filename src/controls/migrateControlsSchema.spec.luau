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
	expect(message).toContain("Invalid controls schema:")
	expect(message).never.toContain("<cyclic>")
	expect(message).never.toContain("input did not match")
	expect(message).never.toContain("custom<")
	expect(message).never.toContain("^^^")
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
		local legacySchema = {
			size = { "Small", "Medium", "Large" },
			enabled = true,
		}
		local migrated = migrateControlsSchema((legacySchema :: unknown) :: StoryControlsSchema)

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
		local schema = {
			label = UILabs.String("Hello"),
		}
		local migrated = migrateControlsSchema((schema :: unknown) :: StoryControlsSchema)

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
		expect(function()
			migrateControlsSchema(("not a table" :: unknown) :: StoryControlsSchema)
		end).toThrow("Invalid controls schema: expected a table, got string")
	end)

	test("reports non-string control keys", function()
		expect(function()
			migrateControlsSchema(({ [1] = "hello" } :: unknown) :: StoryControlsSchema)
		end).toThrow("Invalid controls schema: control keys must be strings, got number")
	end)

	test("pinpoints the control name and range constraint for out-of-range Number defaults", function()
		local message = expectReadableError({
			count = {
				type = ControlType.Number,
				default = -10,
				range = NumberRange.new(0, 100),
			},
		})

		expect(message).toContain(`control "count" (Number)`)
		expect(message).toContain(`default value "-10" must be a number within the range [0, 100]`)
	end)

	test("pinpoints wrong field types on typed controls", function()
		local rangeMessage = expectReadableError({
			count = {
				type = ControlType.Number,
				range = { 0, 100 },
			},
		})
		expect(rangeMessage).toContain(`control "count" (Number)`)
		expect(rangeMessage).toContain(`"range" must be NumberRange, got table`)

		local defaultMessage = expectReadableError({
			enabled = {
				type = ControlType.Boolean,
				default = "yes",
			},
		})
		expect(defaultMessage).toContain(`control "enabled" (Boolean)`)
		expect(defaultMessage).toContain(`"default" must be boolean, got string`)

		local colorMessage = expectReadableError({
			tint = {
				type = ControlType.Color,
				default = "red",
			},
		})
		expect(colorMessage).toContain(`control "tint" (Color)`)
		expect(colorMessage).toContain(`"default" must be Color3, got string`)
	end)

	test("reports missing required fields on list controls", function()
		local message = expectReadableError({
			size = {
				type = ControlType.Select,
				default = "Small",
			},
		})

		expect(message).toContain(`control "size" (Select)`)
		expect(message).toContain(`missing required field "items"`)
	end)

	test("reports invalid elements inside items arrays", function()
		local message = expectReadableError({
			size = {
				type = ControlType.Select,
				items = { "Small" :: unknown, {} },
			},
		})

		expect(message).toContain(`control "size" (Select)`)
		expect(message).toContain(`"items[2]" must be`)
		expect(message).toContain("got table")
	end)

	test("reports when Select or MultiSelect default is not in items", function()
		local selectMessage = expectReadableError({
			size = {
				type = ControlType.Select,
				items = { "Small", "Large" },
				default = "XL",
			},
		})
		expect(selectMessage).toContain(`control "size" (Select)`)
		expect(selectMessage).toContain(`value "XL" not found in "items"`)

		local multiMessage = expectReadableError({
			tags = {
				type = ControlType.MultiSelect,
				items = { "A", "B" },
				default = "A",
			},
		})
		expect(multiMessage).toContain(`control "tags" (MultiSelect)`)
		expect(multiMessage).toContain(`"default" must be an array, got string`)
	end)

	test("reports unknown control types and lists valid types", function()
		local message = expectReadableError({
			size = {
				type = "Dropdown",
				items = { "Small", "Large" },
			},
		})

		expect(message).toContain(`control "size" has unknown type "Dropdown"`)
		expect(message).toContain("Select")
		expect(message).toContain("Number")
	end)

	test("reports non-string type fields", function()
		local message = expectReadableError({
			size = {
				type = 123,
			},
		})

		expect(message).toContain(`control "size" has invalid "type" field (expected string, got number)`)
	end)

	test("reports unsupported non-table control values", function()
		local message = expectReadableError({
			position = Vector3.new(1, 2, 3),
		})

		expect(message).toContain(`control "position" has unsupported value type "Vector3"`)
	end)

	test("reports plain tables missing a type field", function()
		local message = expectReadableError({
			speed = {
				min = 0,
				max = 10,
			},
		})

		expect(message).toContain(`control "speed" is a table without a "type" field`)
	end)

	test("reports unmigrated schemas instead of failing with got nil", function()
		local message = expectReadableError({
			color = Color3.new(1, 0, 0),
			size = { "Small", "Medium", "Large" },
		})

		expect(message).toContain(`control "size" is a table without a "type" field`)
		expect(message).never.toContain("got nil")
	end)

	test("reports readable errors when a migrated UI Labs schema is invalid", function()
		local message = expectReadableError({
			count = UILabs.Number(500, 0, 100),
		})

		expect(message).toContain(`control "count" (Number)`)
		expect(message).toContain(`default value "500" must be a number within the range [0, 100]`)
	end)

	test("reports multiple invalid controls in sorted key order", function()
		local message = expectReadableError({
			zebra = Vector3.new(),
			alpha = {
				type = "UnknownType",
			},
		})

		local alphaPos = message:find(`control "alpha"`, 1, true)
		local zebraPos = message:find(`control "zebra"`, 1, true)
		expect(alphaPos).toBeDefined()
		expect(zebraPos).toBeDefined()
		expect((alphaPos :: number) < (zebraPos :: number)).toBe(true)
	end)

	test("dispatches to a narrow validator for every ControlType", function()
		for _, controlType in ControlType :: { [string]: ControlTypes.ControlType } do
			local message = expectReadableError({
				sample = {
					type = controlType,
					default = Vector3.new(),
				},
			})

			expect(message).toContain(`control "sample" ({controlType})`)
			expect(message).never.toContain("unknown type")
		end
	end)
end)
