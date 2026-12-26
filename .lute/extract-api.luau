local cli = require("@lpm/batteries@v1.0.1-nightly.20261115/cli")
local fs = require("@std/fs")
local path = require("@std/path")
local process = require("@std/process")

local extractApiSurface = require("@repo/.lute/lib/api-diff/extractApiSurface")
local logger = require("@repo/.lute/lib/logger")
local serializeJson = require("@repo/.lute/lib/api-diff/serializeJson")

local args = cli.parser()

args:add("entry", "option", {
	help = "Entry module path relative to the repo root",
	default = "src/init.luau",
})
args:add("out", "option", {
	help = "Output JSON file path",
	default = "docs/src/data/api.json",
})
args:add("ref", "option", {
	help = "Ref label stored in the extracted API JSON",
	default = "main",
})

args:parse({ ... })

local repoRoot = path.format(process.cwd())
local entryPath = args:get("entry") or "src/init.luau"
local outputPath = args:get("out") or "docs/src/data/api.json"
local refLabel = args:get("ref") or "main"

logger.info(`extracting public API from {entryPath}`)
local surface = extractApiSurface(repoRoot, entryPath, refLabel)

local outputDir = path.dirname(outputPath)
if outputDir then
	fs.createDirectory(outputDir, {
		makeParents = true,
	})
end

fs.writeStringToFile(outputPath, `{serializeJson(surface, true)}\n`)
logger.info(`wrote API JSON to {outputPath}`)
