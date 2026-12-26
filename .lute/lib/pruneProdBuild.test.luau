local expect = require("@std/test/assert")
local fs = require("@std/fs")
local path = require("@std/path")
local system = require("@std/system")
local test = require("@std/test")

local pruneProdBuild = require("./pruneProdBuild")

test.case("removes test, story, benchmark, and fixture files while keeping runtime modules", function()
	local buildDir = path.join(system.tmpdir(), `storyteller-prune-prod-{os.time()}-{math.random(1e6)}`)
	local storesDir = path.join(buildDir, "stores")
	local testUtilsDir = path.join(buildDir, "test-utils")
	local e2eDir = path.join(buildDir, "e2e")
	local journeysDir = path.join(buildDir, "user-journeys")

	local directories = {
		storesDir,
		testUtilsDir,
		e2eDir,
		journeysDir,
	}
	for _, dir in directories do
		fs.createDirectory(dir, {
			makeParents = true,
		})
	end

	fs.writeStringToFile(path.join(buildDir, "init.luau"), "return {}\n")
	fs.writeStringToFile(path.join(storesDir, "StorytellerStore.luau"), "return {}\n")
	fs.writeStringToFile(path.join(storesDir, "StorytellerStore.spec.luau"), "return {}\n")
	fs.writeStringToFile(path.join(storesDir, "StorytellerStore.bench.luau"), "return {}\n")
	fs.writeStringToFile(path.join(buildDir, "Example.story.luau"), "return {}\n")
	fs.writeStringToFile(path.join(buildDir, "Example.storybook.luau"), "return {}\n")
	fs.writeStringToFile(path.join(buildDir, "jest.config.luau"), "return {}\n")
	fs.writeStringToFile(path.join(testUtilsDir, "createStory.luau"), "return {}\n")
	fs.writeStringToFile(path.join(e2eDir, "e2e.spec.luau"), "return {}\n")
	fs.writeStringToFile(path.join(journeysDir, "liveEditing.spec.luau"), "return {}\n")

	local ok, err = pcall(function()
		pruneProdBuild(tostring(buildDir))

		expect.eq(fs.exists(path.join(buildDir, "init.luau")), true)
		expect.eq(fs.exists(path.join(storesDir, "StorytellerStore.luau")), true)

		expect.eq(fs.exists(path.join(storesDir, "StorytellerStore.spec.luau")), false)
		expect.eq(fs.exists(path.join(storesDir, "StorytellerStore.bench.luau")), false)
		expect.eq(fs.exists(path.join(buildDir, "Example.story.luau")), false)
		expect.eq(fs.exists(path.join(buildDir, "Example.storybook.luau")), false)
		expect.eq(fs.exists(path.join(buildDir, "jest.config.luau")), false)
		expect.eq(fs.exists(testUtilsDir), false)
		expect.eq(fs.exists(e2eDir), false)
		expect.eq(fs.exists(journeysDir), false)
	end)

	fs.removeDirectory(buildDir, {
		recursive = true,
	})

	if not ok then
		error(err)
	end
end)
