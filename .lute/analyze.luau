local FlipbookBatteries = require("@lpm/flipbook-batteries@v0.14.0")
local cli = require("@lpm/batteries@v1.0.1-nightly.20261219/cli")
local path = require("@std/path")
local system = require("@std/system")

local logger = require("@repo/.lute/lib/logger")
local project = require("@repo/project")

local dotenv = FlipbookBatteries.dotenv
local run = FlipbookBatteries.run

dotenv()

local args = cli.parser()

args:add("include-build", "flag", {
	help = "Include the local build in analysis",
})

args:parse({ ... })

local globalDefsPath = path.join(system.tmpdir(), "globalTypes.d.luau")

logger.debug("fetching Luau global type definitions")
run("curl", {
	"-s",
	"-o",
	globalDefsPath,
	"-O",
	"https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/master/scripts/globalTypes.d.lua",
})

local function analyzeLuauSource()
	logger.info("analyzing Lute scripts")
	run("luau-lsp", {
		"analyze",
		`--defs={globalDefsPath}`,
		"--settings=./.vscode/settings.json",
		"--platform=standard",
		"--flag:LuauSolverV2=true",
		project.SCRIPTS_PATH,
	})
end

local function analyzeRobloxSource()
	logger.info("analyzing Roblox source")
	run("rojo", {
		"sourcemap",
		project.ROJO_TESTS_PROJECT,
		"-o",
		project.SOURCEMAP_PATH,
	})

	-- Storyteller's Roblox source and its React 17 and Jest dependencies do not
	-- check under Luau's new type solver, which luau-lsp enables by default.
	run("luau-lsp", {
		"analyze",
		`--sourcemap={project.SOURCEMAP_PATH}`,
		`--defs={globalDefsPath}`,
		"--settings=./.vscode/settings.json",
		"--flag:LuauSolverV2=false",
		project.SOURCE_PATH,
	})

	if args:has("include-build") then
		logger.debug("including the local build in analysis")
		run("luau-lsp", {
			"analyze",
			`--sourcemap={project.SOURCEMAP_PATH}`,
			`--defs={globalDefsPath}`,
			`--ignore="**/_Index/**"`,
			"--flag:LuauSolverV2=false",
			project.BUILD_PATH,
		})
	end
end

analyzeLuauSource()
analyzeRobloxSource()

logger.info("analysis complete")
