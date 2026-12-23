local Charm = require("@pkg/Charm")
local JestGlobals = require("@pkg/JestGlobals")

local loadStoriesFromModule = require("./loadStoriesFromModule")
local loadStoryModule = require("./loadStoryModule")
local render = require("@root/render")
local types = require("@root/types")

local describe = JestGlobals.describe
local jest = JestGlobals.jest
local test = JestGlobals.test
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local mockPlainStorybook: types.LoadedStorybook
local mockRoactStorybook: types.LoadedStorybook
local mockReactStorybook: types.LoadedStorybook

beforeEach(function()
	mockPlainStorybook = {
		name = "Plain Storybook",
		storyRoots = {},
		source = Instance.new("ModuleScript"),
	}

	mockRoactStorybook = {
		name = "Roact Storybook",
		storyRoots = {},
		source = Instance.new("ModuleScript"),
		packages = {
			Roact = {
				createElement = jest.fn(),
				mount = jest.fn(),
				unmount = jest.fn(),
			},
		} :: types.StoryPackages,
	}

	mockReactStorybook = {
		name = "React Storybook",
		storyRoots = {},
		source = Instance.new("ModuleScript"),
		packages = {
			React = {
				createElement = jest.fn(),
			},
			ReactRoblox = {
				createRoot = jest.fn(),
			},
		} :: types.StoryPackages,
	}
end)

afterEach(function()
	jest.resetAllMocks()
end)

local function createMockStoryModule(source: string): ModuleScript
	local storyModule = Instance.new("ModuleScript")
	storyModule.Name = "Foo.story"
	storyModule.Source = source

	return storyModule
end

test("load a story module as a table", function()
	local storyModule = createMockStoryModule([[
		return {
			name = "Sample",
			story = function() end
		}
	]])

	local story = loadStoryModule(storyModule, mockPlainStorybook)

	expect(story).toEqual({
		id = "Sample",
		name = "Sample",
		source = expect.anything(),
		story = expect.any("function"),
		storybook = mockPlainStorybook,
	})
end)

test("handle Hoarcekat stories", function()
	local storyModule = createMockStoryModule([[
		return function(target)
			local gui = Instance.new("TextLabel")
			gui.Parent = target

			return function()
				gui:Destroy()
			end
		end
	]])

	local story = loadStoryModule(storyModule, mockPlainStorybook)

	expect(story).toBeDefined()
	expect(story.id).toBe("default")
	expect(story.name).toBe("Foo")

	local container = Instance.new("Folder")
	local lifecycle = render(container, story)
	expect(container:FindFirstChildWhichIsA("TextLabel")).toBeDefined()

	lifecycle.unmount()
	expect(#container:GetChildren()).toBe(0)
end)

test("legacy function stories never inherit storybook packages", function()
	local storybook: types.LoadedStorybook = {
		name = "Storybook",
		storyRoots = {},
		source = Instance.new("ModuleScript"),
		packages = {
			React = {},
		} :: types.StoryPackages,
	}

	local storyModule = createMockStoryModule([[
		return function() end
	]])

	local story = loadStoryModule(storyModule, storybook)

	expect(story.packages).toEqual({})
end)

test("use the name of the story module for the story name", function()
	local storyModule = createMockStoryModule([[
			return {
				story = function() end
			}
		]])
	storyModule.Name = "SampleName.story"

	local story = loadStoryModule(storyModule, mockPlainStorybook)

	assert(story ~= nil, "story not defined")
	expect(story.name).toEqual("SampleName")
end)

test("pass the storybook's renderer packages to the story", function()
	local storyModule = createMockStoryModule([[
		return {
			story = function() end
		}
	]])

	local story = loadStoryModule(storyModule, mockReactStorybook)
	local reactPackages = mockReactStorybook.packages :: types.StoryPackages
	local packages = story.packages :: types.StoryPackages

	expect(packages).never.toBe(reactPackages)
	expect(packages.React).toBe(reactPackages.React)
	expect(packages.ReactRoblox).toBe(reactPackages.ReactRoblox)

	story = loadStoryModule(storyModule, mockRoactStorybook)
	local roactPackages = mockRoactStorybook.packages :: types.StoryPackages
	packages = story.packages :: types.StoryPackages

	expect(packages).never.toBe(roactPackages)
	expect(packages.Roact).toBe(roactPackages.Roact)
end)

test("generic failures for stories", function()
	local storyModule = createMockStoryModule([[
			syntax error
			return {

			}
		]])

	expect(function()
		loadStoryModule(storyModule, mockPlainStorybook)
	end).toThrow("Failed to load story")
end)

test("a failed story's error includes the stack through its dependencies", function()
	local root = Instance.new("Folder")

	local inner = Instance.new("ModuleScript")
	inner.Name = "Inner"
	inner.Source = [[error("boom")]]
	inner.Parent = root

	local middle = Instance.new("ModuleScript")
	middle.Name = "Middle"
	middle.Source = [[return require(script.Parent.Inner)]]
	middle.Parent = root

	local storyModule = createMockStoryModule([[
		require(script.Parent.Middle)
		return { story = function() end }
	]])
	storyModule.Parent = root

	local success, result = pcall(function()
		return loadStoryModule(storyModule, mockPlainStorybook)
	end)

	expect(success).toBeFalsy()
	-- Inner raises the error, and Middle is the module that required it. The
	-- message names only Inner, so Middle appears only through the stack.
	expect(result).toMatch("boom")
	expect(result).toMatch("Middle")

	root:Destroy()
end)

test("malformed stories", function()
	local storyModule = createMockStoryModule([[
		return {
			name = false,
			story = "should be a function"
		}
	]])

	expect(function()
		loadStoryModule(storyModule, mockPlainStorybook)
	end).toThrow("Story is malformed")
end)

describe("legacy support", function()
	test("packages attached to the story get grouped in `packages` object", function()
		local storybook: types.LoadedStorybook = {
			name = "Storybook",
			storyRoots = {},
			source = Instance.new("ModuleScript"),
		}

		local storyModule = createMockStoryModule([[
			return {
				story = function() end,
				react = {},
				reactRoblox = {},
			}
		]])

		local story = loadStoryModule(storyModule, storybook)

		expect(story).toMatchObject({
			story = expect.anything(),
			packages = {
				React = expect.anything(),
				ReactRoblox = expect.anything(),
			},
		})
	end)

	test("packages attached to the story take precedence over the storybook", function()
		local storybook: types.LoadedStorybook = {
			name = "Storybook",
			storyRoots = {},
			source = Instance.new("ModuleScript"),
			packages = {
				Roact = {},
			} :: types.StoryPackages,
		}

		local storyModule = createMockStoryModule([[
			return {
				story = function() end,
				react = {},
				reactRoblox = {},
			}
		]])

		local story = loadStoryModule(storyModule, storybook)

		expect(story).toMatchObject({
			story = expect.anything(),

			-- Don't inherit Roact from the storybook since the story is
			-- explicitly using React, despite not grouping it in the
			-- `packages` object
			packages = {
				React = expect.anything(),
				ReactRoblox = expect.anything(),
			},
		})
	end)
end)

describe("multiple stories", function()
	test("loads an ordered array and inherits module defaults", function()
		local storyModule = createMockStoryModule([[
			return {
				name = "Buttons",
				summary = "Shared summary",
				props = {
					size = "Medium",
					variant = "Default",
				},
				stories = {
					{
						id = "primary",
						name = "Primary",
						story = function() end,
					},
					{
						name = "Secondary",
						props = {
							variant = "Secondary",
						},
						story = function() end,
					},
				}
			}
		]])

		local stories = loadStoriesFromModule(storyModule, mockPlainStorybook)

		expect(#stories).toBe(2)
		expect(stories[1]).toMatchObject({
			id = "primary",
			name = "Primary",
			summary = "Shared summary",
			props = {
				size = "Medium",
				variant = "Default",
			},
		})
		expect(stories[2]).toMatchObject({
			id = "Secondary",
			name = "Secondary",
			summary = "Shared summary",
			props = {
				size = "Medium",
				variant = "Secondary",
			},
		})
	end)

	test("sorts dictionary stories alphabetically by key", function()
		local storyModule = createMockStoryModule([[
			return {
				stories = {
					Zebra = function() end,
					apple = function() end,
					Banana = {
						name = "Custom banana",
						story = function() end,
					},
				}
			}
		]])

		local stories = loadStoriesFromModule(storyModule, mockPlainStorybook)

		expect(stories[1]).toMatchObject({
			id = "apple",
			name = "apple",
		})
		expect(stories[2]).toMatchObject({
			id = "Banana",
			name = "Custom banana",
		})
		expect(stories[3]).toMatchObject({
			id = "Zebra",
			name = "Zebra",
		})
	end)

	test("keeps loadStoryModule compatible by returning the first story", function()
		local storyModule = createMockStoryModule([[
			return {
				stories = {
					{ name = "First", story = function() end },
					{ name = "Second", story = function() end },
				}
			}
		]])

		local story = loadStoryModule(storyModule, mockPlainStorybook)

		expect(story.id).toBe("First")
		expect(story.name).toBe("First")
	end)

	test("rejects duplicate explicit story ids", function()
		local storyModule = createMockStoryModule([[
			return {
				stories = {
					{ id = "duplicate", story = function() end },
					{ id = "duplicate", story = function() end },
				}
			}
		]])

		expect(function()
			loadStoriesFromModule(storyModule, mockPlainStorybook)
		end).toThrow('Story id "duplicate" is duplicated')
	end)

	test("explains when array story names collide", function()
		local storyModule = createMockStoryModule([[
			return {
				stories = {
					{ name = "Duplicate", story = function() end },
					{ name = "Duplicate", story = function() end },
				}
			}
		]])

		expect(function()
			loadStoriesFromModule(storyModule, mockPlainStorybook)
		end).toThrow('Two Stories named "Duplicate" collide. Rename one Story or give them distinct `id` values.')
	end)

	test("allows dictionary stories with distinct keys to share a name", function()
		local storyModule = createMockStoryModule([[
			return {
				stories = {
					first = { name = "Shared", story = function() end },
					second = { name = "Shared", story = function() end },
				}
			}
		]])

		local stories = loadStoriesFromModule(storyModule, mockPlainStorybook)
		expect(stories[1]).toMatchObject({ id = "first", name = "Shared" })
		expect(stories[2]).toMatchObject({ id = "second", name = "Shared" })
	end)

	test("rejects modules that define both story and stories", function()
		local storyModule = createMockStoryModule([[
			return {
				story = function() end,
				stories = {
					{ story = function() end },
				},
			}
		]])

		expect(function()
			loadStoriesFromModule(storyModule, mockPlainStorybook)
		end).toThrow("both `story` and `stories`")
	end)

	test("rejects empty story groups", function()
		local storyModule = createMockStoryModule([[
			return {
				stories = {},
			}
		]])

		expect(function()
			loadStoriesFromModule(storyModule, mockPlainStorybook)
		end).toThrow("at least one story")
	end)

	test("rejects story entries without content", function()
		local storyModule = createMockStoryModule([[
			return {
				stories = {
					{ name = "Missing" },
				},
			}
		]])

		expect(function()
			loadStoriesFromModule(storyModule, mockPlainStorybook)
		end).toThrow('Story "Missing" is malformed')
	end)

	test("assigns index-based ids to bare function entries in an array", function()
		local storyModule = createMockStoryModule([[
			return {
				stories = {
					function() end,
					function() end,
				},
			}
		]])

		local stories = loadStoriesFromModule(storyModule, mockPlainStorybook)

		expect(#stories).toBe(2)
		expect(stories[1]).toMatchObject({
			id = "1",
			name = "1",
			story = expect.any("function"),
		})
		expect(stories[2]).toMatchObject({
			id = "2",
			name = "2",
			story = expect.any("function"),
		})
	end)

	test("merges module-level controls into each story with per-story overrides", function()
		local storyModule = createMockStoryModule([[
			return {
				controls = {
					isDisabled = false,
					size = "Medium",
				},
				stories = {
					{
						name = "Inherits",
						story = function() end,
					},
					{
						name = "Overrides",
						controls = {
							size = "Large",
						},
						story = function() end,
					},
				},
			}
		]])

		local stories = loadStoriesFromModule(storyModule, mockPlainStorybook)

		expect(stories[1].controls).toEqual({
			isDisabled = false,
			size = "Medium",
		})
		expect(stories[2].controls).toEqual({
			isDisabled = false,
			size = "Large",
		})
	end)

	test("story packages merge with module defaults and fall back to the storybook's", function()
		-- Real packages are libraries such as React. These marker tables only
		-- make the merge result easy to inspect.
		local storybook: types.LoadedStorybook = {
			name = "Storybook",
			storyRoots = {},
			source = Instance.new("ModuleScript"),
			packages = {
				React = { fromStorybook = true },
			} :: types.StoryPackages,
		}

		local storyModule = createMockStoryModule([[
			return {
				packages = {
					Shared = { fromModule = true },
				},
				stories = {
					{
						name = "MergesModuleDefaults",
						packages = {
							Extra = { fromStory = true },
						},
						story = function() end,
					},
				},
			}
		]])

		local stories = loadStoriesFromModule(storyModule, storybook)

		expect(stories[1].packages).toEqual({
			Shared = { fromModule = true },
			Extra = { fromStory = true },
		})

		local plainModule = createMockStoryModule([[
			return {
				stories = {
					{ name = "UsesStorybook", story = function() end },
				},
			}
		]])

		local plainStories = loadStoriesFromModule(plainModule, storybook)

		expect(plainStories[1].packages).toEqual({
			React = { fromStorybook = true },
		})
	end)

	test("rejects non-string story ids", function()
		local storyModule = createMockStoryModule([[
			return {
				stories = {
					{ id = 123, story = function() end },
				},
			}
		]])

		expect(function()
			loadStoriesFromModule(storyModule, mockPlainStorybook)
		end).toThrow("Story at index 1 is malformed")
	end)

	test("rejects stories tables with non-string keys", function()
		local storyModule = createMockStoryModule([[
			return {
				stories = {
					[1] = function() end,
					Named = function() end,
				},
			}
		]])

		expect(function()
			loadStoriesFromModule(storyModule, mockPlainStorybook)
		end).toThrow("`stories` must be an array or a dictionary with string keys")
	end)
end)

describe("legacy passthrough", function()
	-- Loaded Stories carry every field their source defines. That passthrough
	-- is not a supported contract and may be removed. Update or delete these
	-- tests if it is.
	test("keeps custom fields from a single Story's source", function()
		local storyModule = createMockStoryModule([[
				return {
					customField = "single",
					story = function() end,
				}
			]])

		local story = loadStoryModule(storyModule, mockPlainStorybook)

		expect(story).toMatchObject({ customField = "single" })
	end)

	test("keeps custom fields from grouped Stories and their module defaults", function()
		local storyModule = createMockStoryModule([[
				return {
					groupField = "group",
					stories = {
						{ name = "First", entryField = "entry", story = function() end },
						{ name = "Second", groupField = "override", story = function() end },
					},
				}
			]])

		local stories = loadStoriesFromModule(storyModule, mockPlainStorybook)

		expect(stories[1]).toMatchObject({ groupField = "group", entryField = "entry" })
		expect(stories[1]).never.toHaveProperty("stories")
		expect(stories[2]).toMatchObject({ groupField = "override" })
	end)
end)

describe("storybook middleware", function()
	test("mapDefinition receives the loaded Story", function()
		local receivedStory: unknown
		mockPlainStorybook.mapDefinition = function(storyDefinition)
			receivedStory = storyDefinition
			return storyDefinition
		end

		local storyModule = createMockStoryModule([[
			return {
				summary = "From the source",
				story = function(props)
					local label = Instance.new("TextLabel")
					label.Parent = props.container
				end,
			}
		]])

		local story = loadStoryModule(storyModule, mockPlainStorybook)
		local container = Instance.new("Folder")
		local lifecycle = render(container, story)

		expect(receivedStory).toMatchObject({ summary = "From the source" })
		expect(container:FindFirstChildWhichIsA("TextLabel")).toBeDefined()

		lifecycle.unmount()
	end)

	test("mapStory wraps the loaded Story", function()
		local receivedStory: unknown
		mockPlainStorybook.mapStory = function(originalStory)
			receivedStory = originalStory
			local storyFn = originalStory :: (props: types.StoryProps) -> ()
			return function(props)
				local wrapper = Instance.new("Frame")
				wrapper.Name = "Wrapper"
				wrapper.Parent = props.container
				storyFn(props)
				return nil
			end
		end

		local storyModule = createMockStoryModule([[
			return {
				story = function(props)
					local label = Instance.new("TextLabel")
					label.Parent = props.container
				end,
			}
		]])

		local story = loadStoryModule(storyModule, mockPlainStorybook)
		local container = Instance.new("Folder")
		local lifecycle = render(container, story)

		expect(receivedStory).toBe(story.story)
		expect(container:FindFirstChild("Wrapper")).toBeDefined()
		expect(container:FindFirstChildWhichIsA("TextLabel")).toBeDefined()

		lifecycle.unmount()
	end)
end)

describe("storybook freshness", function()
	test("prefers the storybook reloaded from source over the provided copy", function()
		local storybookModule = Instance.new("ModuleScript")
		storybookModule.Name = "Fresh.storybook"
		storybookModule.Source = [[
			return {
				name = "Fresh",
				storyRoots = {},
			}
		]]

		local staleStorybook: types.LoadedStorybook = {
			name = "Stale",
			storyRoots = {},
			source = storybookModule,
		}

		local storyModule = createMockStoryModule([[
			return {
				story = function() end,
			}
		]])

		local story = loadStoryModule(storyModule, staleStorybook)

		expect(story.storybook.name).toBe("Fresh")
	end)

	test("falls back to the provided storybook when its source cannot load", function()
		local storybookModule = Instance.new("ModuleScript")
		storybookModule.Name = "Broken.storybook"
		storybookModule.Source = "syntax error"

		local staleStorybook: types.LoadedStorybook = {
			name = "Stale",
			storyRoots = {},
			source = storybookModule,
		}

		local storyModule = createMockStoryModule([[
			return {
				story = function() end,
			}
		]])

		local story = loadStoryModule(storyModule, staleStorybook)

		expect(story.storybook).toBe(staleStorybook)
	end)
end)

test("rejects malformed props", function()
	local storyModule = createMockStoryModule([[
		return {
			story = function() end,
			props = "not a dictionary",
		}
	]])

	expect(function()
		loadStoryModule(storyModule, mockPlainStorybook)
	end).toThrow("Story is malformed")
end)

describe("journeys", function()
	test("loads journeys onto a single LoadedStory", function()
		local storyModule = createMockStoryModule([[
			return {
				story = function() end,
				journeys = {
					smoke = function() end,
					detailed = {
						startTime = 0.5,
						play = function() end,
					},
				},
			}
		]])

		local story = loadStoryModule(storyModule, mockPlainStorybook)

		expect(story.journeys).toEqual({
			smoke = expect.any("function"),
			detailed = {
				startTime = 0.5,
				play = expect.any("function"),
			},
		})
	end)

	test("merges group-level journeys with per-story journeys", function()
		local storyModule = createMockStoryModule([[
			local sharedJourney = function()
				return "group-shared"
			end
			local defaultOverride = function()
				return "group-default"
			end
			local storyOverride = function()
				return "story-override"
			end
			local storyOnly = function()
				return "story-only"
			end

			return {
				journeys = {
					shared = sharedJourney,
					overridden = defaultOverride,
				},
				stories = {
					{
						name = "First",
						story = function() end,
						journeys = {
							overridden = storyOverride,
							localOnly = storyOnly,
						},
					},
					{
						name = "Second",
						story = function() end,
					},
				},
			}
		]])

		local stories = loadStoriesFromModule(storyModule, mockPlainStorybook)

		local firstJourneys = stories[1].journeys :: { [string]: () -> string }
		local secondJourneys = stories[2].journeys :: { [string]: () -> string }
		expect(firstJourneys.shared()).toBe("group-shared")
		expect(firstJourneys.overridden()).toBe("story-override")
		expect(firstJourneys.localOnly()).toBe("story-only")
		expect(secondJourneys.shared()).toBe("group-shared")
		expect(secondJourneys.overridden()).toBe("group-default")
		expect(secondJourneys.localOnly).toBeNil()
	end)

	test("rejects malformed journeys on a single story", function()
		local nonTable = createMockStoryModule([[
			return {
				story = function() end,
				journeys = "not a dictionary",
			}
		]])
		expect(function()
			loadStoryModule(nonTable, mockPlainStorybook)
		end).toThrow(`"journeys" must be a dictionary with string keys, got string`)

		local arrayJourneys = createMockStoryModule([[
			return {
				story = function() end,
				journeys = { function() end },
			}
		]])
		expect(function()
			loadStoryModule(arrayJourneys, mockPlainStorybook)
		end).toThrow(`"journeys" keys must be string, got number`)
	end)

	test("rejects malformed journeys on a story group and story entry", function()
		local badGroup = createMockStoryModule([[
			return {
				journeys = 123,
				stories = {
					{ story = function() end },
				},
			}
		]])
		expect(function()
			loadStoriesFromModule(badGroup, mockPlainStorybook)
		end).toThrow(`"journeys" must be a dictionary with string keys, got number`)

		local badEntry = createMockStoryModule([[
			return {
				stories = {
					{
						name = "BadJourneys",
						story = function() end,
						journeys = { function() end },
					},
				},
			}
		]])
		expect(function()
			loadStoriesFromModule(badEntry, mockPlainStorybook)
		end).toThrow(`"journeys" keys must be string, got number`)
	end)
end)

describe("frozen Charm state (Studio behavior)", function()
	local prevFrozen: boolean = Charm.flags.frozen

	beforeEach(function()
		-- Charm only freezes state below optimization level 2, so tests run
		-- with freezing off. Force it on to reproduce what Studio does.
		prevFrozen = Charm.flags.frozen
		Charm.flags.frozen = true
	end)

	afterEach(function()
		Charm.flags.frozen = prevFrozen
	end)

	test("a loaded story's packages survive being stored in Charm state", function()
		local storyModule = createMockStoryModule([[
			return {
				story = function() end,
				packages = {
					FakeUILibrary = {
						internalState = {},
					},
				},
			}
		]])

		local story = loadStoryModule(storyModule, mockPlainStorybook)

		--[[
			Hosts like Flipbook keep the loaded story in Charm state, which
			deep-freezes everything it can reach. UI libraries mutate their
			module-level state while rendering, so the story's packages must
			stay mutable even after being stored.
		]]
		local getStory, setStory = Charm.signal<<types.LoadedStory<unknown>?>>(nil)
		setStory(story)

		local stored = getStory()
		assert(stored, "story was not stored in Charm state")
		local packages = stored.packages
		assert(packages, "loaded story has no packages")
		expect(table.isfrozen(packages.FakeUILibrary)).toBe(false)
		expect(table.isfrozen(packages.FakeUILibrary.internalState)).toBe(false)
	end)

	test("a legacy story's library survives being stored in Charm state", function()
		local storyModule = createMockStoryModule([[
			return {
				story = function() end,
				react = {
					internalState = {},
				},
				reactRoblox = {},
			}
		]])

		local story = loadStoryModule(storyModule, mockPlainStorybook)

		local getStory, setStory = Charm.signal<<types.LoadedStory<unknown>?>>(nil)
		setStory(story)

		local stored = getStory()
		assert(stored, "story was not stored in Charm state")
		local packages = stored.packages
		assert(packages, "loaded story has no packages")
		local React = packages.React :: { internalState: {} }
		expect(table.isfrozen(React)).toBe(false)
		expect(table.isfrozen(React.internalState)).toBe(false)
	end)
end)

describe("readable validation errors", function()
	local function loadExpectingError(source: string): string
		local storyModule = createMockStoryModule(source)
		local ok, err = pcall(function()
			loadStoriesFromModule(storyModule, mockPlainStorybook)
		end)

		expect(ok).toBe(false)

		local message = tostring(err)
		expect(message).never.toContain("<cyclic>")
		expect(message).never.toContain("input did not match")
		expect(message).never.toContain("^^^")
		return message
	end

	test("reports a concise field mismatch on a single story module", function()
		local message = loadExpectingError([[
			return {
				name = false,
				story = function() end,
			}
		]])

		expect(message).toContain("Story is malformed")
		expect(message).toContain(`"name" must be string, got boolean`)
	end)

	test("reports a concise mismatch when a story module returns a non-table value", function()
		local message = loadExpectingError([[
			return "not a story"
		]])

		expect(message).toContain("Story is malformed")
		expect(message).toContain("expected a story table or function, got string")
	end)

	test("reports when a story module is missing both story and stories", function()
		local message = loadExpectingError([[
			return {
				name = "ForgotStory",
			}
		]])

		expect(message).toContain("Story is malformed")
		expect(message).toContain(`missing required field "story"`)
	end)

	test("reports a concise field mismatch on a story group", function()
		local message = loadExpectingError([[
			return {
				name = 123,
				stories = {
					{ story = function() end },
				},
			}
		]])

		expect(message).toContain("Story is malformed")
		expect(message).toContain(`"name" must be string, got number`)
	end)

	test("reports a concise field mismatch on a story entry inside stories", function()
		local missingMessage = loadExpectingError([[
			return {
				stories = {
					{ name = "Missing" },
				},
			}
		]])
		expect(missingMessage).toContain(`Story "Missing" is malformed`)
		expect(missingMessage).toContain(`missing required field "story"`)

		local badPropsMessage = loadExpectingError([[
			return {
				stories = {
					{
						name = "BadProps",
						story = function() end,
						props = "not a dict",
					},
				},
			}
		]])
		expect(badPropsMessage).toContain(`Story "BadProps" is malformed`)
		expect(badPropsMessage).toContain(`"props" must be a dictionary with string keys, got string`)
	end)

	test("surfaces readable controls schema errors when loading a story", function()
		local message = loadExpectingError([[
			return {
				story = function() end,
				controls = {
					speed = {
						type = "Number",
						default = "fast",
					},
				},
			}
		]])

		expect(message).toContain(`control "speed" (Number)`)
		expect(message).toContain(`"default" must be number, got string`)
	end)
end)
