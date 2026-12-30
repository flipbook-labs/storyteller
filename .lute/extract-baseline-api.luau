local FlipbookBatteries = require("@lpm/flipbook-batteries@v0.14.0")
local cli = require("@lpm/batteries@v1.0.1-nightly.20261219/cli")
local fs = require("@std/fs")
local path = require("@std/path")
local process = require("@std/process")
local system = require("@std/system")

local logger = require("@repo/.lute/lib/logger")

local run = FlipbookBatteries.run

local args = cli.parser()
args:add("tag", "option", {
	help = "Git tag to extract from (defaults to the latest GitHub release)",
})
args:add("entry", "option", {
	help = "Entry module path relative to the repository root",
	default = "src/init.luau",
})
args:add("out", "option", {
	help = "Output JSON file path",
	default = "base-api.json",
})
args:parse({ ... })

local entryPath = args:get("entry") or "src/init.luau"
local outputPath = args:get("out") or "base-api.json"

local function resolveReleaseTag(): string
	local explicitTag = args:get("tag")
	if explicitTag and explicitTag ~= "" then
		return explicitTag
	end

	local raw = run("gh", {
		"release",
		"view",
		"--json",
		"tagName",
		"--jq",
		".tagName",
	}, {
		captureOutput = true,
	})
	local tag = if raw then raw:match("^%s*(.-)%s*$") else nil
	assert(tag and tag ~= "", "Could not resolve the latest GitHub release tag")
	return tag
end

local tag = resolveReleaseTag()
local hasTag = process.run({
	"git",
	"rev-parse",
	"--verify",
	"--quiet",
	`refs/tags/{tag}`,
}).ok
if not hasTag then
	logger.info(`fetching baseline tag {tag}`)
	run("git", {
		"fetch",
		"--no-tags",
		"--depth",
		"1",
		"origin",
		"tag",
		tag,
	})
end

local worktreeDir =
	path.format(path.join(system.tmpdir(), `storyteller-baseline-{os.time()}-{math.random(100000, 999999)}`))
run("git", {
	"worktree",
	"add",
	"--detach",
	worktreeDir,
	tag,
})

local ok, err = pcall(function()
	run("rokit", {
		"install",
		"--no-trust-check",
	}, {
		cwd = worktreeDir,
	})
	run("lute", {
		"run",
		"install",
	}, {
		cwd = worktreeDir,
	})
	run("lute", {
		"run",
		"extract-api",
		"--cwd",
		worktreeDir,
		"--entry",
		entryPath,
		"--ref",
		tag,
		"--out",
		outputPath,
	})
end)

process.run({
	"git",
	"worktree",
	"remove",
	"--force",
	worktreeDir,
})
if fs.exists(worktreeDir) then
	fs.removeDirectory(worktreeDir, {
		recursive = true,
	})
end

if not ok then
	error(err)
end
