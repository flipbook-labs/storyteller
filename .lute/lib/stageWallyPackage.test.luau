local expect = require("@std/test/assert")
local fs = require("@std/fs")
local path = require("@std/path")
local process = require("@std/process")
local system = require("@std/system")
local test = require("@std/test")

local stageWallyPackage = require("./stageWallyPackage")

local function createFixture(withDist: boolean): (path.Path, string)
	local root = path.join(system.tmpdir(), `storyteller-stage-wally-{os.time()}-{math.random(1e6)}`)
	fs.createDirectory(root, {
		makeParents = true,
	})

	local manifest = table.concat({
		"[package]",
		'name = "flipbook-labs/storyteller"',
		'version = "1.0.0"',
		'license = "MIT"',
		'registry = "https://github.com/UpliftGames/wally-index"',
		'realm = "shared"',
		"include = [",
		'\t"dist",',
		'\t"dist/**/*",',
		'\t"LICENSE",',
		'\t"README.md",',
		'\t"default.project.json",',
		'\t"wally.toml",',
		"]",
		'exclude = ["*"]',
		"",
		"[dependencies]",
		'Sift = "csqrl/sift@0.0.8"',
		"",
		"# [dev-dependencies]",
		'Jest = "roblox/jest@3.21.0"',
		'UILabs = "pepeeltoro41/ui-labs@2.4.2"',
	}, "\n") .. "\n"

	fs.writeStringToFile(path.join(root, "wally.toml"), manifest)
	fs.writeStringToFile(path.join(root, "LICENSE"), "MIT\n")
	fs.writeStringToFile(path.join(root, "README.md"), "# Storyteller\n")
	fs.writeStringToFile(path.join(root, "default.project.json"), '{"name":"storyteller","tree":{"$path":"dist"}}')

	if withDist then
		local distDir = path.join(root, "dist")
		fs.createDirectory(distDir, {
			makeParents = true,
		})
		fs.writeStringToFile(path.join(distDir, "init.luau"), "return {}\n")
	end

	return root, manifest
end

test.case("stages packaged files with a trimmed manifest and packages cleanly with wally", function()
	local fixtureRoot, originalManifest = createFixture(true)
	local stagingDir = path.join(fixtureRoot, "staging")
	local archivePath = path.join(fixtureRoot, "package.zip")
	local unpackDir = path.join(fixtureRoot, "unpacked")

	local ok, err = pcall(function()
		stageWallyPackage(stagingDir, fixtureRoot)

		expect.eq(fs.readFileToString(path.join(fixtureRoot, "wally.toml")), originalManifest)

		local stagedManifest = fs.readFileToString(path.join(stagingDir, "wally.toml"))
		expect.eq(stagedManifest:find("Sift", 1, true) ~= nil, true)
		expect.eq(stagedManifest:find("Jest", 1, true), nil)
		expect.eq(stagedManifest:find("UILabs", 1, true), nil)

		local packResult = process.run({
			"wally",
			"package",
			"--project-path",
			tostring(stagingDir),
			"--output",
			tostring(archivePath),
		})
		expect.eq(packResult.ok, true)

		fs.createDirectory(unpackDir, {
			makeParents = true,
		})
		local unzipResult = process.run({
			"unzip",
			tostring(archivePath),
			"-d",
			tostring(unpackDir),
		})
		expect.eq(unzipResult.ok, true)

		expect.eq(fs.exists(path.join(unpackDir, "dist", "init.luau")), true)
		expect.eq(fs.exists(path.join(unpackDir, "LICENSE")), true)
		expect.eq(fs.exists(path.join(unpackDir, "README.md")), true)
		expect.eq(fs.exists(path.join(unpackDir, "default.project.json")), true)
		expect.eq(fs.exists(path.join(unpackDir, "wally.toml")), true)

		local packagedManifest = fs.readFileToString(path.join(unpackDir, "wally.toml"))
		expect.eq(packagedManifest, stagedManifest)
	end)

	fs.removeDirectory(fixtureRoot, {
		recursive = true,
	})

	if not ok then
		error(err)
	end
end)

test.case("errors when dist does not exist in the source directory", function()
	local fixtureRoot = createFixture(false)
	local stagingDir = path.join(fixtureRoot, "staging")

	local ok, err = pcall(function()
		expect.throws(function()
			stageWallyPackage(stagingDir, fixtureRoot)
		end)
	end)

	fs.removeDirectory(fixtureRoot, {
		recursive = true,
	})

	if not ok then
		error(err)
	end
end)
