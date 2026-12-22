local assert = require("@std/test/assert")
local parser = require("@std/syntax/parser")
local syntaxTypes = require("@std/syntax/types")
local test = require("@std/test")

local diffApiSurfaces = require("./diffApiSurfaces")
local enums = require("./enums")
local extractTypesFromSource = require("./extractTypesFromSource")
local parseTypeNode = require("./parseTypeNode")
local types = require("./types")

local ExportKind = enums.ExportKind

local function resolveFixtureModule(specifier: string, _fromPath: string): string?
	if specifier == "@self/types" then
		return "src/types.luau"
	elseif specifier == "@self/controls/ControlTypes" then
		return "src/controls/ControlTypes.luau"
	end
	return nil
end

test.suite("extractTypesFromSource", function(suite)
	suite:case("follows re-exported type aliases across modules and preserves generics", function()
		local files: { [string]: string } = {
			["src/init.luau"] = [[
local types = require("@self/types")

export type Story<T> = types.Story<T>
export type Storybook = types.Storybook

return {}
]],
			["src/types.luau"] = [[
type MapStoryFn = (story: unknown) -> unknown

export type Story<T> = {
	story: T,
	name: string?,
}

export type Storybook = {
	storyRoots: { Instance },
	mapStory: MapStoryFn?,
}

return {}
]],
		}
		local lookup: types.SourceLookup = {
			readFile = function(filePath: string): string?
				return files[filePath]
			end,
			resolveModule = resolveFixtureModule,
		}

		local extracted, warnings = extractTypesFromSource("src/init.luau", lookup)

		assert.eq(#warnings, 0)
		assert.that(extracted.Story ~= nil)
		assert.eq(#extracted.Story.generics, 1)
		assert.eq(extracted.Story.generics[1].name, "T")
		assert.eq(extracted.Story.signature, "{ name: string?, story: T }")

		assert.that(extracted.Storybook ~= nil)
		assert.eq(
			extracted.Storybook.signature,
			"{ mapStory: ((story: unknown) -> unknown)?, storyRoots: { Instance } }"
		)
	end)

	suite:case("resolves typeof aliases through the typeof resolver callback", function()
		local files: { [string]: string } = {
			["src/init.luau"] = [[
local ControlTypes = require("@self/controls/ControlTypes")

export type BooleanControl = ControlTypes.BooleanControl

return {}
]],
			["src/controls/ControlTypes.luau"] = [[
local BooleanControl = {}
export type BooleanControl = typeof(BooleanControl)
return {}
]],
		}
		local lookup: types.SourceLookup = {
			readFile = function(filePath: string): string?
				return files[filePath]
			end,
			resolveModule = resolveFixtureModule,
			resolveTypeof = function(modulePath: string, expressionName: string): types.TypeExpr?
				if modulePath == "src/controls/ControlTypes.luau" and expressionName == "BooleanControl" then
					local parsed = parser.parse('type T = { default: boolean?, type: "Boolean" }')
					local stmt = parsed.root.statements[1] :: syntaxTypes.CstStatTypeAlias
					return parseTypeNode(stmt.type)
				end
				return nil
			end,
		}

		local extracted, warnings = extractTypesFromSource("src/init.luau", lookup)

		assert.eq(#warnings, 0)
		assert.that(extracted.BooleanControl ~= nil)
		assert.eq(extracted.BooleanControl.signature, '{ default: boolean?, type: "Boolean" }')
	end)

	suite:case("emits a warning when a typeof alias cannot be resolved", function()
		local files: { [string]: string } = {
			["src/init.luau"] = [[
local ControlTypes = require("@self/controls/ControlTypes")
export type BooleanControl = ControlTypes.BooleanControl
return {}
]],
			["src/controls/ControlTypes.luau"] = [[
local BooleanControl = {}
export type BooleanControl = typeof(BooleanControl)
return {}
]],
		}
		local lookup: types.SourceLookup = {
			readFile = function(filePath: string): string?
				return files[filePath]
			end,
			resolveModule = resolveFixtureModule,
		}

		local extracted, warnings = extractTypesFromSource("src/init.luau", lookup)

		assert.that(extracted.BooleanControl ~= nil)
		assert.eq(#warnings, 1)
		assert.eq(warnings[1].exportKind, ExportKind.Type)
		assert.eq(warnings[1].exportName, "BooleanControl")
	end)

	suite:case("fills in an alias's generic parameters from its arguments and defaults", function()
		local files: { [string]: string } = {
			["src/init.luau"] = [[
local types = require("@self/types")

export type StringBox = types.Box<string>
export type DefaultBox = types.Box
export type ListBox<T> = types.Box<{ T }>

return {}
]],
			["src/types.luau"] = [[
export type Box<T = number> = {
	value: T,
}

return {}
]],
		}
		local lookup: types.SourceLookup = {
			readFile = function(filePath: string): string?
				return files[filePath]
			end,
			resolveModule = resolveFixtureModule,
		}

		local extracted = extractTypesFromSource("src/init.luau", lookup)

		assert.eq(extracted.StringBox.signature, "{ value: string }")
		assert.eq(extracted.DefaultBox.signature, "{ value: number }")
		assert.eq(extracted.ListBox.signature, "{ value: { T } }")
	end)

	suite:case("leaves a function's own generics alone and lets a default name an earlier parameter", function()
		local files: { [string]: string } = {
			["src/init.luau"] = [[
local types = require("@self/types")

export type StringMapper = types.Mapper<string>

return {}
]],
			["src/types.luau"] = [[
export type Mapper<T, U = { T }> = {
	input: T,
	output: U,
	map: <T>(value: T) -> T,
}

return {}
]],
		}
		local lookup: types.SourceLookup = {
			readFile = function(filePath: string): string?
				return files[filePath]
			end,
			resolveModule = resolveFixtureModule,
		}

		local extracted = extractTypesFromSource("src/init.luau", lookup)

		assert.eq(extracted.StringMapper.signature, "{ input: string, map: <T>(value: T) -> T, output: { string } }")
	end)

	suite:case("writes out types the entry module doesn't export where they're used", function()
		local files: { [string]: string } = {
			["src/init.luau"] = [[
local types = require("@self/types")

export type Story<T> = types.Story<T>
export type Storybook = types.Storybook

return {}
]],
			["src/types.luau"] = [[
local ControlTypes = require("@self/controls/ControlTypes")

export type StoryPackages = {
	React: unknown,
}

type Wrapped<T> = {
	inner: T,
}

type Tree = {
	children: { Tree },
}

export type Story<T> = {
	story: T,
}

export type Storybook = {
	packages: StoryPackages?,
	controls: ControlTypes.Controls,
	first: Story<string>,
	wrapped: Wrapped<number>,
	tree: Tree,
}

return {}
]],
			["src/controls/ControlTypes.luau"] = [[
export type Controls = {
	[string]: boolean,
}

return {}
]],
		}
		local lookup: types.SourceLookup = {
			readFile = function(filePath: string): string?
				return files[filePath]
			end,
			resolveModule = resolveFixtureModule,
		}

		local extracted = extractTypesFromSource("src/init.luau", lookup)

		assert.eq(
			extracted.Storybook.signature,
			"{ controls: { [string]: boolean }, first: Story<string>, packages: { React: unknown }?, tree: { children: { Tree } }, wrapped: { inner: number } }"
		)
	end)

	suite:case("keeps a type argument from being captured by a function's own generic", function()
		local function extractBox(innerFunctionGeneric: string): types.ApiSurface
			local files: { [string]: string } = {
				["src/init.luau"] = `type Inner<X> = \{ make: <{innerFunctionGeneric}>() -> X }\n\nexport type Box<T> = \{ wrapped: Inner<T> }\n\nreturn \{}\n`,
			}
			local extracted = extractTypesFromSource("src/init.luau", {
				readFile = function(filePath: string): string?
					return files[filePath]
				end,
				resolveModule = resolveFixtureModule,
			})
			return {
				schemaVersion = 1,
				entryModule = "src/init.luau",
				values = {},
				types = extracted,
				warnings = {},
			}
		end

		local report = diffApiSurfaces(extractBox("T"), extractBox("U"))

		assert.eq(#report.changes, 0)
	end)
end)
