local JestGlobals = require("@pkg/JestGlobals")

local isStoryModule = require("@root/validation/isStoryModule")
local isStorybookModule = require("@root/validation/isStorybookModule")
local new = require("@root/test-utils/new")
local types = require("@root/types")
local waitFor = require("@root/test-utils/waitFor")

local query = require("./query")

local describe = JestGlobals.describe
local expect = JestGlobals.expect
local test = JestGlobals.test

type LoadedStorybook = types.LoadedStorybook

describe("DataModel behavior", function()
	test("updates when adding a matching Instance", function()
		local root = Instance.new("Folder")
		local moduleScript = Instance.new("ModuleScript")

		local modulesQuery = query({
			selector = "ModuleScript",
			root = root,
		})

		modulesQuery.start()

		expect(modulesQuery.get()).toEqual({})

		moduleScript.Parent = root

		waitFor(function()
			expect(modulesQuery.get()).toEqual({ moduleScript })
		end)
	end)

	test("updates when removing a matching Instance", function()
		local root = Instance.new("Folder")
		local moduleScript = Instance.new("ModuleScript")

		moduleScript.Parent = root

		local modulesQuery = query({
			selector = "ModuleScript",
			root = root,
		})

		modulesQuery.start()

		waitFor(function()
			expect(modulesQuery.get()).toEqual({ moduleScript })
		end)

		moduleScript.Parent = nil

		waitFor(function()
			expect(modulesQuery.get()).toEqual({})
		end)
	end)

	test("updates when destroying a matching Instance", function()
		local root = Instance.new("Folder")
		local moduleScript = Instance.new("ModuleScript")

		moduleScript.Parent = root

		local modulesQuery = query({
			selector = "ModuleScript",
			root = root,
		})

		modulesQuery.start()

		waitFor(function()
			expect(modulesQuery.get()).toEqual({ moduleScript })
		end)

		moduleScript:Destroy()

		waitFor(function()
			expect(modulesQuery.get()).toEqual({})
		end)
	end)

	test("updates when a non-matching Instance becomes a match", function()
		local root = Instance.new("Folder")
		local moduleScript = Instance.new("ModuleScript")

		moduleScript.Parent = root

		local storybookModulesQuery = query({
			selector = "ModuleScript",
			matcher = isStorybookModule,
			root = root,
		})

		storybookModulesQuery.start()

		expect(storybookModulesQuery.get()).toEqual({})

		moduleScript.Name = "Foo.storybook"
		moduleScript.Source = [[
			return {
				storyRoot }
			}
		]]

		waitFor(function()
			expect(storybookModulesQuery.get()).toEqual({ moduleScript })
		end)
	end)

	test("updates when a matching Instance no longer matches", function()
		local root = Instance.new("Folder")

		local moduleScript = Instance.new("ModuleScript")
		moduleScript.Name = "Foo.storybook"
		moduleScript.Source = [[
			return {
				storyRoot }
			}
		]]
		moduleScript.Parent = root

		local storybookModulesQuery = query({
			selector = "ModuleScript",
			matcher = isStorybookModule,
			root = root,
		})

		storybookModulesQuery.start()

		waitFor(function()
			expect(storybookModulesQuery.get()).toEqual({ moduleScript })
		end)

		moduleScript.Name = "Foo"

		waitFor(function()
			expect(storybookModulesQuery.get()).toEqual({})
		end)
	end)
end)

describe("user journeys", function()
	-- This captures a common user journey where a blank ModuleScript is
	-- inserted by the user, renamed to "Foo.storybook," and then filled out
	-- the contents so it becomes a valid storybook
	test("creating a new Storybook in Studio", function()
		local root = Instance.new("Folder")

		local storybookModulesQuery = query({
			root = root,
			selector = "ModuleScript",
			matcher = isStorybookModule,
		})
		storybookModulesQuery.start()

		expect(#storybookModulesQuery.get()).toEqual(0)

		local storybookModule = Instance.new("ModuleScript")

		storybookModule.Parent = root

		waitFor(function()
			expect(#storybookModulesQuery.get()).toEqual(0)
		end)

		-- Rename now correctly enqueues via the Changed connection set up on
		-- the first flush.
		storybookModule.Name = "Foo.storybook"

		waitFor(function()
			expect(#storybookModulesQuery.get()).toEqual(1)
		end)

		storybookModule.Source = [[
			return {
				storyRoot=
					script.Parent
				}
			}
		]]

		expect(#storybookModulesQuery.get()).toEqual(1)

		storybookModule.Parent = nil

		waitFor(function()
			expect(#storybookModulesQuery.get()).toEqual(0)
		end)
	end)
end)

test("collects all relevant ModuleScripts under the root", function()
	local storyA = new("ModuleScript")
	local storyB = new("ModuleScript")
	local storyC = new("ModuleScript")
	local storyD = new("ModuleScript")

	local storybookA = new("ModuleScript")
	local storybookB = new("ModuleScript")

	local root = new("Folder", nil, {
		Folder = new("Folder", nil, {
			Folder = new("Folder", nil, {
				Folder = new("Folder", nil, {
					["A.story"] = storyA,
				}),
				AnotherFolder = new("Folder", nil, {
					["B.story"] = storyB,
				}),
				AndOneMoreFolder = new("Folder", nil, {
					Folder = new("Folder", nil, {
						Folder = new("Folder", nil, {
							Folder = new("Folder", nil, {
								["C.story"] = storyC,
							}),
						}),
					}),
					ModuleScriptA = new("ModuleScript"),
					ModuleScriptB = new("ModuleScript"),
					ModuleScriptC = new("ModuleScript"),
				}),
				["D.story"] = storyD,
				ModuleScript = new("ModuleScript"),
			}),
			["A.storybook"] = storybookA,
			ModuleScriptA = new("ModuleScript"),
			ModuleScriptB = new("ModuleScript"),
			ModuleScriptC = new("ModuleScript"),
		}),
		["B.storybook"] = storybookB,
	})

	local storyModulesQuery = query({
		root = root,
		selector = "ModuleScript",
		matcher = isStoryModule,
	})

	local storybookModulesQuery = query({
		root = root,
		selector = "ModuleScript",
		matcher = isStorybookModule,
	})

	storyModulesQuery.start()
	storybookModulesQuery.start()

	waitFor(function()
		expect(storyModulesQuery.get()).toEqual(expect.arrayContaining({
			storyA,
			storyB,
			storyC,
			storyD,
		}))
		expect(storybookModulesQuery.get()).toEqual(expect.arrayContaining({ storybookA, storybookB }))
	end)
end)

describe("multiple roots", function()
	test("queries every configured root and ignores instances outside them", function()
		local includedA = new("Folder")
		local includedB = new("Folder")
		local excluded = new("Folder")

		local moduleA = new("ModuleScript", { Name = "A.story", Parent = includedA })
		local moduleB = new("ModuleScript", { Name = "B.story", Parent = includedB })
		local moduleOutside = new("ModuleScript", { Name = "Outside.story", Parent = excluded })

		local modulesQuery = query({
			roots = { includedA, includedB },
			selector = "ModuleScript",
		})
		modulesQuery.start()

		waitFor(function()
			expect(modulesQuery.get()).toEqual({ moduleA, moduleB })
		end)
		expect(table.find(modulesQuery.get(), moduleOutside)).toBeNil()

		modulesQuery.destroy()
		includedA:Destroy()
		includedB:Destroy()
		excluded:Destroy()
	end)

	test("deduplicates instances when roots overlap or repeat", function()
		local parentRoot = new("Folder")
		local nestedRoot = new("Folder", { Parent = parentRoot })
		local nestedModule = new("ModuleScript", { Name = "Nested.story", Parent = nestedRoot })

		local modulesQuery = query({
			roots = { parentRoot, nestedRoot, parentRoot },
			selector = "ModuleScript",
		})
		modulesQuery.start()

		waitFor(function()
			expect(modulesQuery.get()).toEqual({ nestedModule })
		end)

		-- Moving a previously covered root outside its ancestor resumes scanning it.
		local outsideContainer = new("Folder")
		nestedRoot.Parent = outsideContainer

		waitFor(function()
			expect(modulesQuery.get()).toEqual({ nestedModule })
		end)

		modulesQuery.destroy()
		parentRoot:Destroy()
		outsideContainer:Destroy()
	end)

	test("skips repeated roots and roots already covered by an ancestor when scanning", function()
		local parentFolder = new("Folder")
		local nestedFolder = new("Folder", { Parent = parentFolder })
		local nestedModule = new("ModuleScript", { Name = "Nested.story", Parent = nestedFolder })

		local parentScans = 0
		local nestedScans = 0
		local nestedRootProxy: Instance

		local parentRoot = (
			{
				IsA = function(_self, selector: string)
					return parentFolder:IsA(selector)
				end,
				IsAncestorOf = function(_self, other: Instance)
					return other == nestedRootProxy
				end,
				QueryDescendants = function(_self, selector: string)
					parentScans += 1
					return parentFolder:QueryDescendants(selector)
				end,
			} :: unknown
		) :: Instance

		nestedRootProxy = (
			{
				IsA = function(_self, selector: string)
					return nestedFolder:IsA(selector)
				end,
				IsAncestorOf = function(_self, _other: unknown)
					return false
				end,
				QueryDescendants = function(_self, selector: string)
					nestedScans += 1
					return nestedFolder:QueryDescendants(selector)
				end,
			} :: unknown
		) :: Instance

		local configuredRoots = { parentRoot, nestedRootProxy, parentRoot }
		local modulesQuery = query({
			roots = configuredRoots,
			selector = "ModuleScript",
		})
		modulesQuery.start()

		expect(parentScans).toBe(1)
		expect(nestedScans).toBe(0)
		expect(modulesQuery.get()).toEqual({ nestedModule })
		expect(modulesQuery.getRoots()).toEqual(configuredRoots)

		modulesQuery.destroy()
		parentFolder:Destroy()
	end)

	test("updates matches immediately when setRoots changes the active roots", function()
		local rootA = new("Folder")
		local rootB = new("Folder")
		local moduleA = new("ModuleScript", { Name = "A.story", Parent = rootA })
		local moduleB = new("ModuleScript", { Name = "B.story", Parent = rootB })

		local modulesQuery = query({
			roots = { rootA },
			selector = "ModuleScript",
		})
		modulesQuery.start()

		expect(modulesQuery.get()).toEqual({ moduleA })

		modulesQuery.setRoots({ rootB })
		expect(modulesQuery.get()).toEqual({ moduleB })

		modulesQuery.setRoots({})
		expect(modulesQuery.get()).toEqual({})

		modulesQuery.destroy()
		rootA:Destroy()
		rootB:Destroy()
	end)
end)
