local assert = require("@std/test/assert")
local parser = require("@std/syntax/parser")
local syntaxTypes = require("@std/syntax/types")
local test = require("@std/test")

local diffApiSurfaces = require("./diffApiSurfaces")
local enums = require("./enums")
local formatType = require("./formatType")
local parseTypeNode = require("./parseTypeNode")
local types = require("./types")

local BumpKind = enums.BumpKind
local ChangeKind = enums.ChangeKind
local ExportKind = enums.ExportKind
local Severity = enums.Severity

local function parseTypeText(typeText: string): types.TypeExpr
	local result = parser.parse(`type T = {typeText}`)
	local stmt = result.root.statements[1] :: syntaxTypes.CstStatTypeAlias
	return parseTypeNode(stmt.type)
end

local function makeSurface(
	ref: string,
	valueSigs: { [string]: string },
	typeSigs: { [string]: { generics: { string }?, body: string } }
): types.ApiSurface
	local values: { [string]: types.ValueExport } = {}
	for name, sig in valueSigs do
		local expr = parseTypeText(sig)
		values[name] = {
			name = name,
			type = expr,
			signature = formatType(expr),
		}
	end

	local exportedTypes: { [string]: types.TypeExport } = {}
	for name, spec in typeSigs do
		local expr = parseTypeText(spec.body)
		local generics: { types.GenericParam } = {}
		if spec.generics then
			for _, g in spec.generics do
				table.insert(generics, {
					name = g,
					isPack = false,
				})
			end
		end
		exportedTypes[name] = {
			name = name,
			generics = generics,
			type = expr,
			signature = formatType(expr),
		}
	end

	return {
		schemaVersion = 1,
		entryModule = "src/init.luau",
		ref = ref,
		values = values,
		types = exportedTypes,
		warnings = {},
	}
end

test.suite("diffApiSurfaces practical semver rules", function(suite)
	suite:case("reports no changes and bump none when surfaces match", function()
		local base = makeSurface("v1.17.0", {
			isStoryModule = "(instance: Instance) -> boolean",
		}, {
			StudioTheme = { body = '"Light" | "Dark"' },
		})
		local head = makeSurface("HEAD", {
			isStoryModule = "(instance: Instance) -> boolean",
		}, {
			StudioTheme = { body = "'Dark' | 'Light'" },
		})

		local report = diffApiSurfaces(base, head)

		assert.eq(report.recommendedBump, BumpKind.None)
		assert.eq(report.hasBreakingChanges, false)
		assert.eq(report.hasBreakingTypeChanges, false)
		assert.eq(#report.changes, 0)
	end)

	suite:case("treats removed value and type exports as breaking", function()
		local base = makeSurface("v1.17.0", {
			render = "(container: Instance) -> ()",
			isStoryModule = "(instance: Instance) -> boolean",
		}, {
			StoryRenderer = { body = "{ mount: () -> () }" },
		})
		local head = makeSurface("HEAD", {
			render = "(container: Instance) -> ()",
		}, {})

		local report = diffApiSurfaces(base, head)

		assert.eq(report.recommendedBump, BumpKind.Major)
		assert.eq(report.hasBreakingChanges, true)
		assert.eq(report.hasBreakingTypeChanges, true)
		assert.eq(#report.changes, 2)
		for _, change in report.changes do
			assert.eq(change.severity, Severity.Breaking)
			assert.eq(change.changeKind, ChangeKind.Removed)
		end
	end)

	suite:case("recommends a minor bump without a breaking value flag when only exported types break", function()
		local base = makeSurface("v1.17.0", {
			render = "(container: Instance) -> ()",
		}, {
			StoryRenderer = { body = "{ mount: () -> () }" },
		})
		local head = makeSurface("HEAD", {
			render = "(container: Instance) -> ()",
		}, {})

		local report = diffApiSurfaces(base, head)

		assert.eq(report.recommendedBump, BumpKind.Minor)
		assert.eq(report.hasBreakingChanges, false)
		assert.eq(report.hasBreakingTypeChanges, true)
		assert.eq(#report.changes, 1)
		assert.eq(report.changes[1].exportKind, ExportKind.Type)
		assert.eq(report.changes[1].severity, Severity.Breaking)
		assert.eq(report.changes[1].changeKind, ChangeKind.Removed)
	end)

	suite:case("treats added value and type exports as additive", function()
		local base = makeSurface("v1.17.0", {}, {})
		local head = makeSurface("HEAD", {
			loadStories = "(module: ModuleScript) -> ()",
		}, {
			StoryRequest = { body = "{ storyModule: ModuleScript }" },
		})

		local report = diffApiSurfaces(base, head)

		assert.eq(report.recommendedBump, BumpKind.Minor)
		assert.eq(report.hasBreakingChanges, false)
		assert.eq(#report.changes, 2)
		for _, change in report.changes do
			assert.eq(change.severity, Severity.Additive)
			assert.eq(change.changeKind, ChangeKind.Added)
		end
	end)

	suite:case("classifies optional table field additions as additive and required additions as breaking", function()
		local base = makeSurface("v1.17.0", {}, {
			Story = {
				generics = { "T" },
				body = "{ story: T, name: string? }",
			},
		})
		local additiveHead = makeSurface("HEAD", {}, {
			Story = {
				generics = { "T" },
				body = "{ story: T, name: string?, summary: string? }",
			},
		})
		local breakingHead = makeSurface("HEAD", {}, {
			Story = {
				generics = { "T" },
				body = "{ story: T, name: string?, id: string }",
			},
		})

		local additiveReport = diffApiSurfaces(base, additiveHead)
		assert.eq(additiveReport.recommendedBump, BumpKind.Minor)
		assert.eq(additiveReport.hasBreakingChanges, false)
		assert.eq(#additiveReport.changes, 1)
		assert.eq(additiveReport.changes[1].path, "Story.summary")
		assert.eq(additiveReport.changes[1].severity, Severity.Additive)

		local breakingReport = diffApiSurfaces(base, breakingHead)
		assert.eq(breakingReport.recommendedBump, BumpKind.Minor)
		assert.eq(breakingReport.hasBreakingChanges, false)
		assert.eq(breakingReport.hasBreakingTypeChanges, true)
		assert.eq(#breakingReport.changes, 1)
		assert.eq(breakingReport.changes[1].path, "Story.id")
		assert.eq(breakingReport.changes[1].severity, Severity.Breaking)
	end)

	suite:case("classifies making an optional table field required or vice versa as breaking", function()
		local base = makeSurface("v1.17.0", {}, {
			Story = {
				generics = { "T" },
				body = "{ controls: StoryControlsSchema?, name: string }",
			},
		})
		local madeRequired = makeSurface("HEAD", {}, {
			Story = {
				generics = { "T" },
				body = "{ controls: StoryControlsSchema, name: string }",
			},
		})
		local madeOptional = makeSurface("HEAD", {}, {
			Story = {
				generics = { "T" },
				body = "{ controls: StoryControlsSchema?, name: string? }",
			},
		})

		local requiredReport = diffApiSurfaces(base, madeRequired)
		assert.eq(requiredReport.recommendedBump, BumpKind.Minor)
		assert.eq(requiredReport.hasBreakingChanges, false)
		assert.eq(requiredReport.hasBreakingTypeChanges, true)
		assert.eq(requiredReport.changes[1].path, "Story.controls")
		assert.eq(requiredReport.changes[1].severity, Severity.Breaking)

		local optionalReport = diffApiSurfaces(base, madeOptional)
		assert.eq(optionalReport.recommendedBump, BumpKind.Minor)
		assert.eq(optionalReport.hasBreakingChanges, false)
		assert.eq(optionalReport.hasBreakingTypeChanges, true)
		assert.eq(optionalReport.changes[1].path, "Story.name")
		assert.eq(optionalReport.changes[1].severity, Severity.Breaking)
	end)

	suite:case("applies contravariant rules to function parameters", function()
		local base = makeSurface("v1.17.0", {
			useStory = "(module: ModuleScript, storybook: LoadedStorybook) -> string",
		}, {})

		local addedOptional = makeSurface("HEAD", {
			useStory = "(module: ModuleScript, storybook: LoadedStorybook, storyId: string?) -> string",
		}, {})
		local addedRequired = makeSurface("HEAD", {
			useStory = "(module: ModuleScript, storybook: LoadedStorybook, storyId: string) -> string",
		}, {})
		local widenedParam = makeSurface("HEAD", {
			useStory = "(module: ModuleScript | string, storybook: LoadedStorybook) -> string",
		}, {})
		local narrowedParam = makeSurface("HEAD", {
			useStory = "(module: ModuleScript, storybook: LoadedStorybook) -> string",
		}, {})
		local baseWide = makeSurface("v1.17.0", {
			useStory = "(module: ModuleScript | string, storybook: LoadedStorybook) -> string",
		}, {})

		local optReport = diffApiSurfaces(base, addedOptional)
		assert.eq(optReport.recommendedBump, BumpKind.Minor)
		assert.eq(optReport.hasBreakingChanges, false)

		local reqReport = diffApiSurfaces(base, addedRequired)
		assert.eq(reqReport.recommendedBump, BumpKind.Major)
		assert.eq(reqReport.hasBreakingChanges, true)

		local wideReport = diffApiSurfaces(base, widenedParam)
		assert.eq(wideReport.recommendedBump, BumpKind.Minor)
		assert.eq(wideReport.hasBreakingChanges, false)

		local narrowReport = diffApiSurfaces(baseWide, narrowedParam)
		assert.eq(narrowReport.recommendedBump, BumpKind.Major)
		assert.eq(narrowReport.hasBreakingChanges, true)
	end)

	suite:case("applies covariant rules to function return types", function()
		local base = makeSurface("v1.17.0", {
			getTheme = "() -> string",
		}, {})
		local widenedReturn = makeSurface("HEAD", {
			getTheme = "() -> string?",
		}, {})

		local wideBase = makeSurface("v1.17.0", {
			getTheme = '() -> "Light" | "Dark"',
		}, {})
		local narrowedReturn = makeSurface("HEAD", {
			getTheme = '() -> "Dark"',
		}, {})

		local wideReport = diffApiSurfaces(base, widenedReturn)
		assert.eq(wideReport.recommendedBump, BumpKind.Major)
		assert.eq(wideReport.hasBreakingChanges, true)

		local narrowReport = diffApiSurfaces(wideBase, narrowedReturn)
		assert.eq(narrowReport.recommendedBump, BumpKind.Patch)
		assert.eq(narrowReport.hasBreakingChanges, false)
	end)

	suite:case("classifies exported union additions as additive and removals as breaking", function()
		local base = makeSurface("v1.17.0", {}, {
			ControlType = { body = '"Boolean" | "String"' },
		})
		local addedVariant = makeSurface("HEAD", {}, {
			ControlType = { body = '"Boolean" | "String" | "Color"' },
		})
		local removedVariant = makeSurface("HEAD", {}, {
			ControlType = { body = '"Boolean"' },
		})

		local addReport = diffApiSurfaces(base, addedVariant)
		assert.eq(addReport.recommendedBump, BumpKind.Minor)
		assert.eq(addReport.hasBreakingChanges, false)

		local removeReport = diffApiSurfaces(base, removedVariant)
		assert.eq(removeReport.recommendedBump, BumpKind.Minor)
		assert.eq(removeReport.hasBreakingChanges, false)
		assert.eq(removeReport.hasBreakingTypeChanges, true)
		assert.eq(removeReport.changes[1].severity, Severity.Breaking)
	end)

	suite:case("flags breaking generic parameter changes on exported types", function()
		local base = makeSurface("v1.17.0", {}, {
			Story = {
				generics = { "T" },
				body = "{ story: T }",
			},
		})
		local addedRequiredGeneric = makeSurface("HEAD", {}, {
			Story = {
				generics = { "T", "U" },
				body = "{ story: T }",
			},
		})

		local report = diffApiSurfaces(base, addedRequiredGeneric)
		assert.eq(report.recommendedBump, BumpKind.Minor)
		assert.eq(report.hasBreakingChanges, false)
		assert.eq(report.hasBreakingTypeChanges, true)
		assert.eq(report.changes[1].severity, Severity.Breaking)
	end)

	suite:case("lists a warning once when the baseline and current surfaces both have it", function()
		local baseline = makeSurface("v1.0.0", {}, {})
		local current = makeSurface("HEAD", {}, {})
		local shared: types.ApiWarning = {
			exportName = "BooleanControl",
			message = "Could not resolve typeof(BooleanControl) in src/controls/ControlTypes.luau",
		}
		local onlyCurrent: types.ApiWarning = {
			exportName = "StringControl",
			message = "Could not resolve typeof(StringControl) in src/controls/ControlTypes.luau",
		}
		table.insert(baseline.warnings, shared)
		table.insert(current.warnings, table.clone(shared))
		table.insert(current.warnings, onlyCurrent)

		local report = diffApiSurfaces(baseline, current)

		assert.eq(#report.warnings, 2)
		assert.eq(report.warnings[1].exportName, "BooleanControl")
		assert.eq(report.warnings[2].exportName, "StringControl")
	end)

	suite:case("leaves out a value export that only one side could resolve", function()
		local resolved = makeSurface("v1.0.0", {
			render = "() -> ()",
			removed = "() -> ()",
		}, {})
		local unresolved = makeSurface("HEAD", {}, {})
		table.insert(unresolved.warnings, {
			exportKind = ExportKind.Value,
			exportName = "render",
			message = "render is unresolved",
		})

		local forward = diffApiSurfaces(resolved, unresolved)
		assert.eq(#forward.changes, 1)
		assert.eq(forward.changes[1].path, "removed")
		assert.eq(forward.changes[1].changeKind, ChangeKind.Removed)
		assert.eq(#forward.warnings, 1)

		local backward = diffApiSurfaces(unresolved, resolved)
		assert.eq(#backward.changes, 1)
		assert.eq(backward.changes[1].path, "removed")
		assert.eq(backward.changes[1].changeKind, ChangeKind.Added)
		assert.eq(#backward.warnings, 1)
	end)

	suite:case("leaves out a type export that only one side could resolve", function()
		local resolved = makeSurface("v1.0.0", {}, {
			Control = {
				body = "{ default: string? }",
			},
		})
		local unresolved = makeSurface("HEAD", {}, {
			Control = {
				body = "typeof(Control)",
			},
		})
		table.insert(unresolved.warnings, {
			exportKind = ExportKind.Type,
			exportName = "Control",
			message = "Control is unresolved",
		})

		for _, report in { diffApiSurfaces(resolved, unresolved), diffApiSurfaces(unresolved, resolved) } do
			assert.eq(#report.changes, 0)
			assert.eq(report.recommendedBump, BumpKind.None)
			assert.eq(#report.warnings, 1)
		end
	end)

	suite:case("still compares a value whose name matches an unresolved type", function()
		local baseline = makeSurface("v1.0.0", {
			ControlType = "{ Boolean: string }",
		}, {})
		local current = makeSurface("HEAD", {}, {})
		table.insert(current.warnings, {
			exportKind = ExportKind.Type,
			exportName = "ControlType",
			message = "ControlType is unresolved",
		})

		local report = diffApiSurfaces(baseline, current)

		assert.eq(#report.changes, 1)
		assert.eq(report.changes[1].exportKind, ExportKind.Value)
		assert.eq(report.changes[1].changeKind, ChangeKind.Removed)
	end)

	suite:case("leaves out every value export when one side's entry module could not be resolved", function()
		local resolved = makeSurface("v1.0.0", {
			render = "() -> ()",
		}, {
			Story = {
				body = "{ name: string }",
			},
		})
		local unresolved = makeSurface("HEAD", {}, {})
		table.insert(unresolved.warnings, {
			exportKind = ExportKind.Value,
			message = "the entry module is unresolved",
		})

		for _, report in { diffApiSurfaces(resolved, unresolved), diffApiSurfaces(unresolved, resolved) } do
			assert.eq(#report.changes, 1)
			assert.eq(report.changes[1].path, "Story")
		end
	end)

	suite:case("lists the exports that resolved at the baseline but no longer do", function()
		local baseline = makeSurface("v1.0.0", {
			render = "() -> ()",
			removed = "() -> ()",
		}, {
			Control = {
				body = "{ default: string? }",
			},
			AlwaysUnresolved = {
				body = "typeof(AlwaysUnresolved)",
			},
		})
		local current = makeSurface("HEAD", {}, {
			Control = {
				body = "typeof(Control)",
			},
			AlwaysUnresolved = {
				body = "typeof(AlwaysUnresolved)",
			},
		})
		local alwaysUnresolved: types.ApiWarning = {
			exportKind = ExportKind.Type,
			exportName = "AlwaysUnresolved",
			message = "AlwaysUnresolved is unresolved",
		}
		table.insert(baseline.warnings, alwaysUnresolved)
		table.insert(current.warnings, alwaysUnresolved)
		table.insert(current.warnings, {
			exportKind = ExportKind.Value,
			exportName = "render",
			message = "render is unresolved",
		})
		table.insert(current.warnings, {
			exportKind = ExportKind.Type,
			exportName = "Control",
			message = "Control is unresolved",
		})

		local report = diffApiSurfaces(baseline, current)

		assert.eq(#report.noLongerResolved, 2)
		assert.eq(report.noLongerResolved[1].exportKind, ExportKind.Value)
		assert.eq(report.noLongerResolved[1].name, "render")
		assert.eq(report.noLongerResolved[2].exportKind, ExportKind.Type)
		assert.eq(report.noLongerResolved[2].name, "Control")
	end)

	suite:case("lists every baseline value when the current entry module no longer resolves", function()
		local baseline = makeSurface("v1.0.0", {
			render = "() -> ()",
			useStory = "() -> ()",
		}, {})
		local current = makeSurface("HEAD", {}, {})
		table.insert(current.warnings, {
			exportKind = ExportKind.Value,
			message = "the entry module is unresolved",
		})

		local lost = diffApiSurfaces(baseline, current).noLongerResolved
		assert.eq(#lost, 2)
		assert.eq(lost[1].name, "render")
		assert.eq(lost[2].name, "useStory")

		-- An export that starts resolving isn't a loss.
		local gained = diffApiSurfaces(current, baseline)
		assert.eq(#gained.warnings, 1)
		assert.eq(#gained.noLongerResolved, 0)
	end)

	suite:case("treats a removed or changed generic default as breaking and an added one as additive", function()
		local function makeBox(default: string?): types.ApiSurface
			local surface = makeSurface("v1.17.0", {}, {
				Box = {
					generics = { "T" },
					body = "{ value: T }",
				},
			})
			surface.types.Box.generics[1].default = if default then parseTypeText(default) else nil
			return surface
		end

		local removed = diffApiSurfaces(makeBox("string"), makeBox(nil))
		local changed = diffApiSurfaces(makeBox("string"), makeBox("number"))
		local added = diffApiSurfaces(makeBox(nil), makeBox("string"))

		assert.eq(removed.recommendedBump, BumpKind.Minor)
		assert.eq(removed.hasBreakingChanges, false)
		assert.eq(removed.hasBreakingTypeChanges, true)
		assert.eq(removed.changes[1].path, "Box<T>")
		assert.eq(removed.changes[1].severity, Severity.Breaking)
		assert.eq(changed.recommendedBump, BumpKind.Minor)
		assert.eq(changed.hasBreakingChanges, false)
		assert.eq(changed.hasBreakingTypeChanges, true)
		assert.eq(changed.changes[1].severity, Severity.Breaking)
		assert.eq(added.recommendedBump, BumpKind.Minor)
		assert.eq(added.hasBreakingTypeChanges, false)
		assert.eq(added.changes[1].severity, Severity.Additive)
	end)

	suite:case("compares variadic parameters and return values", function()
		local base = makeSurface("v1.17.0", {
			log = "(...string) -> ()",
			collect = "() -> ...string",
			print = "(message: string) -> ()",
		}, {})
		local head = makeSurface("HEAD", {
			log = "(...number) -> ()",
			collect = "() -> ...number",
			print = "(message: string, ...unknown) -> ()",
		}, {})

		local report = diffApiSurfaces(base, head)
		local severities: { [string]: types.Severity } = {}
		for _, change in report.changes do
			severities[change.path] = change.severity
		end

		assert.eq(severities["log(...)"], Severity.Breaking)
		assert.eq(severities["collect()..."], Severity.Breaking)
		assert.eq(severities["print(...)"], Severity.Additive)
	end)

	suite:case("doesn't report renamed generic parameters", function()
		local base = makeSurface("v1.17.0", {}, {
			Box = {
				generics = { "T", "U" },
				body = "{ value: U, fallback: T }",
			},
		})
		local head = makeSurface("HEAD", {}, {
			Box = {
				generics = { "X", "U" },
				body = "{ value: U, fallback: X }",
			},
		})
		base.types.Box.generics[2].default = parseTypeText("T")
		head.types.Box.generics[2].default = parseTypeText("X")

		local report = diffApiSurfaces(base, head)

		assert.eq(#report.changes, 0)
	end)

	suite:case("doesn't report a union whose members only changed order", function()
		local base = makeSurface("v1.17.0", {}, {
			Public = { body = "number | string" },
		})
		local head = makeSurface("HEAD", {}, {
			Public = { body = "number | string" },
		})
		local members = head.types.Public.type.members :: { types.TypeExpr }
		members[1], members[2] = members[2], members[1]

		local report = diffApiSurfaces(base, head)

		assert.eq(#report.changes, 0)
	end)

	suite:case("still reports a change that a renamed generic would hide", function()
		local base = makeSurface("v1.17.0", {}, {
			Box = {
				generics = { "T" },
				body = "{ make: <U>() -> T }",
			},
		})
		local head = makeSurface("HEAD", {}, {
			Box = {
				generics = { "U" },
				body = "{ make: <U>() -> U }",
			},
		})

		local report = diffApiSurfaces(base, head)

		assert.eq(report.hasBreakingChanges, false)
		assert.eq(report.hasBreakingTypeChanges, true)
		assert.eq(report.changes[1].severity, Severity.Breaking)
		assert.eq(report.changes[1].before, "T")
		assert.eq(report.changes[1].after, "U")
	end)

	suite:case("doesn't report renamed generics on a type and the functions inside it", function()
		local base = makeSurface("v1.17.0", {
			identity = "<T>(value: T) -> T",
		}, {
			Box = {
				generics = { "T" },
				body = "{ make: <U>() -> T }",
			},
		})
		local head = makeSurface("HEAD", {
			identity = "<V>(value: V) -> V",
		}, {
			Box = {
				generics = { "U" },
				body = "{ make: <V>() -> U }",
			},
		})

		local report = diffApiSurfaces(base, head)

		assert.eq(#report.changes, 0)
	end)

	suite:case("doesn't let a new outer parameter rename a function's own generics", function()
		local base = makeSurface("v1.17.0", {}, {
			Box = {
				generics = { "T" },
				body = "{ make: <U>() -> U }",
			},
		})
		local head = makeSurface("HEAD", {}, {
			Box = {
				generics = { "T", "V" },
				body = "{ make: <U>() -> U }",
			},
		})
		head.types.Box.generics[2].default = parseTypeText("string")

		local report = diffApiSurfaces(base, head)

		assert.eq(#report.changes, 1)
		assert.eq(report.recommendedBump, BumpKind.Minor)
	end)

	suite:case("marks a new required return on a callback parameter as breaking", function()
		local base = makeSurface("v1.17.0", {
			subscribe = "(callback: () -> ()) -> ()",
		}, {})
		local head = makeSurface("HEAD", {
			subscribe = "(callback: () -> string) -> ()",
		}, {})

		local report = diffApiSurfaces(base, head)

		assert.eq(report.hasBreakingChanges, true)
		assert.eq(report.recommendedBump, BumpKind.Major)
	end)

	suite:case("marks removing a callback parameter's return as non-breaking", function()
		local base = makeSurface("v1.17.0", {
			subscribe = "(callback: () -> string) -> ()",
		}, {})
		local head = makeSurface("HEAD", {
			subscribe = "(callback: () -> ()) -> ()",
		}, {})

		local report = diffApiSurfaces(base, head)

		assert.eq(report.hasBreakingChanges, false)
		assert.eq(#report.changes, 1)
		assert.eq(report.changes[1].severity, Severity.NonBreaking)
	end)

	suite:case("marks restricting array or indexer write access as breaking", function()
		local base = makeSurface("v1.17.0", {}, {
			Names = {
				body = "{ string }",
			},
			Scores = {
				body = "{ [string]: number }",
			},
		})
		local head = makeSurface("HEAD", {}, {
			Names = {
				body = "{ read string }",
			},
			Scores = {
				body = "{ read [string]: number }",
			},
		})

		local report = diffApiSurfaces(base, head)

		assert.eq(report.recommendedBump, BumpKind.Minor)
		assert.eq(report.hasBreakingChanges, false)
		assert.eq(report.hasBreakingTypeChanges, true)
		assert.eq(#report.changes, 2)
		assert.eq(report.changes[1].severity, Severity.Breaking)
		assert.eq(report.changes[2].severity, Severity.Breaking)
	end)

	suite:case("marks narrowing array or indexer access on a parameter as non-breaking", function()
		local base = makeSurface("v1.17.0", {
			consume = "(names: { string }, scores: { [string]: number }) -> ()",
		}, {})
		local head = makeSurface("HEAD", {
			consume = "(names: { read string }, scores: { read [string]: number }) -> ()",
		}, {})

		local report = diffApiSurfaces(base, head)

		assert.eq(report.hasBreakingChanges, false)
		assert.eq(#report.changes, 2)
		assert.eq(report.changes[1].severity, Severity.NonBreaking)
		assert.eq(report.changes[2].severity, Severity.NonBreaking)
	end)

	suite:case("marks removing a fixed callback return into an incompatible variadic tail as breaking", function()
		local base = makeSurface("v1.17.0", {
			subscribe = "(callback: () -> (string, ...number)) -> ()",
		}, {})
		local head = makeSurface("HEAD", {
			subscribe = "(callback: () -> ...number) -> ()",
		}, {})

		local report = diffApiSurfaces(base, head)

		assert.eq(report.hasBreakingChanges, true)
		assert.eq(report.recommendedBump, BumpKind.Major)
	end)

	suite:case(
		"records a non-breaking change when removing a fixed callback return matching the variadic tail",
		function()
			local base = makeSurface("v1.17.0", {
				subscribe = "(callback: () -> (number, ...number)) -> ()",
			}, {})
			local head = makeSurface("HEAD", {
				subscribe = "(callback: () -> ...number) -> ()",
			}, {})

			local report = diffApiSurfaces(base, head)

			assert.eq(report.hasBreakingChanges, false)
			assert.eq(report.recommendedBump, BumpKind.Patch)
			assert.eq(#report.changes, 1)
			assert.eq(report.changes[1].severity, Severity.NonBreaking)
		end
	)
end)
