local assert = require("@std/test/assert")
local parser = require("@std/syntax/parser")
local test = require("@std/test")
local trivia = require("@std/syntax/utils/trivia")

local parseDocComment = require("./parseDocComment")

local function parseFirstStmtDoc(source: string, allowDetached: boolean?)
	local parsed = parser.parse(source)
	local stmt = parsed.root.statements[1]
	return parseDocComment(trivia.leftmostTrivia(stmt), allowDetached)
end

test.suite("parseDocComment", function(suite)
	suite:case("extracts Markdown and summary from triple-dash comments", function()
		local doc = parseFirstStmtDoc([[
--- Loads a Story module and validates its return value.
---
--- Throws when the module fails to compile.
local function loadStory() end
]])

		assert.that(doc ~= nil)
		if doc then
			assert.eq(doc.summary, "Loads a Story module and validates its return value.")
			assert.eq(
				doc.description,
				"Loads a Story module and validates its return value.\n\nThrows when the module fails to compile."
			)
			assert.eq(#doc.tags, 0)
		end
	end)

	suite:case("dedents block doc comments while preserving indentation in code fences", function()
		local doc = parseFirstStmtDoc([==[
--[=[
	Renders a Story into a container.

	```luau
	local lifecycle = render(container, story)
	if lifecycle then
		lifecycle.unmount()
	end
	```
]=]
local function render() end
]==])

		assert.that(doc ~= nil)
		if doc then
			assert.eq(doc.summary, "Renders a Story into a container.")
			assert.eq(
				doc.description,
				"Renders a Story into a container.\n\n```luau\nlocal lifecycle = render(container, story)\nif lifecycle then\n\tlifecycle.unmount()\nend\n```"
			)
		end
	end)

	suite:case("parses @tag, @deprecated, and @since while stripping @within and @class", function()
		local doc = parseFirstStmtDoc([==[
--[=[
	Checks whether an Instance is a Storybook module.

	@within Storyteller
	@tag Validation
	@tag Storybook
	@since 1.0.0
	@deprecated Use `isStorybook` instead.
]=]
local function isStorybookModule() end
]==])

		assert.that(doc ~= nil)
		if doc then
			assert.eq(doc.description, "Checks whether an Instance is a Storybook module.")
			assert.eq(doc.since, "1.0.0")
			assert.eq(doc.deprecated, "Use `isStorybook` instead.")
			assert.eq(#doc.tags, 4)
			assert.eq(doc.tags[1].name, "tag")
			assert.eq(doc.tags[1].value, "Validation")
			assert.eq(doc.tags[2].name, "tag")
			assert.eq(doc.tags[2].value, "Storybook")
		end
	end)

	suite:case("ignores plain double-dash and --[[ ]] implementation comments", function()
		local plainLine = parseFirstStmtDoc([[
-- Implementation note that should not appear in docs.
local function internalNote() end
]])
		local plainBlock = parseFirstStmtDoc([==[
--[[
	Rationale for a lint ignore, not public documentation.
]]
-- lute-lint-ignore(no_any)
export type StoryProps = { [string]: any }
]==])
		local docBlock = parseFirstStmtDoc([==[
--[=[
	Public doc block on the same shape.
]=]
export type StoryProps = { [string]: any }
]==])

		assert.eq(plainLine, nil)
		assert.eq(plainBlock, nil)
		assert.that(docBlock ~= nil)
		if docBlock then
			assert.eq(docBlock.description, "Public doc block on the same shape.")
		end
	end)

	suite:case("does not attach a doc comment separated by a blank line unless allowDetached is set", function()
		local source = [==[
--[=[
	Package-level overview comment.
]=]

export type Story = { name: string }
]==]

		assert.eq(parseFirstStmtDoc(source, false), nil)

		local detached = parseFirstStmtDoc(source, true)
		assert.that(detached ~= nil)
		if detached then
			assert.eq(detached.description, "Package-level overview comment.")
		end
	end)

	suite:case("ignores @ lines inside fenced code blocks", function()
		local doc = parseFirstStmtDoc([==[
--[=[
	Example with an attribute in code.

	```luau
	@deprecated
	local function old() end
	```
]=]
local function example() end
]==])

		assert.that(doc ~= nil)
		if doc then
			assert.eq(doc.deprecated, nil)
			assert.eq(#doc.tags, 0)
			assert.that(doc.description:find("@deprecated", 1, true) ~= nil)
		end
	end)

	suite:case("allows a lint-ignore comment between a doc comment and its declaration", function()
		local doc = parseFirstStmtDoc([==[
--- Public props passed to a Story.
-- lute-lint-ignore(no_any)
export type StoryProps = { [string]: any }
]==])

		assert.that(doc ~= nil)
		if doc then
			assert.eq(doc.description, "Public props passed to a Story.")
		end
	end)
end)
