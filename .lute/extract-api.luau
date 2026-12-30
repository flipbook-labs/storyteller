local FlipbookBatteries = require("@lpm/flipbook-batteries@v0.14.0")
local cli = require("@lpm/batteries@v1.0.1-nightly.20261219/cli")
local path = require("@std/path")
local system = require("@std/system")

local logger = require("@repo/.lute/lib/logger")
local project = require("@repo/project")

local run = FlipbookBatteries.run

local args = cli.parser()
args:add("entry", "option", {
	help = "Entry module path relative to the repository root",
	default = "src/init.luau",
})
args:add("out", "option", {
	help = "Output JSON file path",
	default = "api.json",
})
args:add("ref", "option", {
	help = "Ref label stored in the extracted API JSON",
	default = "working tree",
})
args:add("cwd", "option", {
	help = "Repository root directory to extract from",
})
args:parse({ ... })

local entryPath = args:get("entry") or "src/init.luau"
local outputPath = args:get("out") or "api.json"
local refLabel = args:get("ref") or "working tree"
local cwdPath = args:get("cwd")

local globalDefsPath = path.format(path.join(system.tmpdir(), "globalTypes.d.luau"))
logger.debug("fetching Luau global type definitions")
run("curl", {
	"-fsSL",
	"-o",
	globalDefsPath,
	"https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.lua",
})

local extractArgs: { string | number | boolean | path.Pathlike } = {
	"extract",
	"--entry",
	entryPath,
	"--ref",
	refLabel,
	"--sourcemap",
	project.SOURCEMAP_PATH,
	"--defs",
	globalDefsPath,
	"--settings",
	"./.vscode/settings.json",
	"--platform",
	"roblox",
	"--out",
	outputPath,
}
if cwdPath then
	table.insert(extractArgs, "--cwd")
	table.insert(extractArgs, cwdPath)
end

run("luau-api", extractArgs)
