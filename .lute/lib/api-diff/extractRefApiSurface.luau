local process = require("@std/process")

local createTempDir = require("./createTempDir")
local extractApiSurface = require("./extractApiSurface")
local types = require("./types")

local function runOrError(args: { string }, cwd: string)
	local result = process.run(args, {
		cwd = cwd,
	})
	if not result.ok then
		error(`{table.concat(args, " ")} failed: {result.stderr}`)
	end
end

--[[
	luau-lsp needs the baseline's Wally packages, with their types, to resolve
	its exports the same way it resolves the working tree's. Without them every
	package type comes out as `any`, and the diff reports changes that aren't
	real.
]]
local function installPackages(checkoutDir: string)
	runOrError({
		"wally",
		"install",
	}, checkoutDir)
	runOrError({
		"rojo",
		"sourcemap",
		"build.project.json",
		"-o",
		"sourcemap.json",
	}, checkoutDir)
	runOrError({
		"wally-package-types",
		"--sourcemap",
		"sourcemap.json",
		"Packages",
	}, checkoutDir)
end

local function extractRefApiSurface(repoRoot: string, ref: string, entryRelPath: string): types.ApiSurface
	local checkoutDir = createTempDir("storyteller-api-base")
	runOrError({
		"git",
		"worktree",
		"add",
		"--detach",
		checkoutDir,
		ref,
	}, repoRoot)

	local ok, surfaceOrErr = pcall(function(): types.ApiSurface
		installPackages(checkoutDir)
		return extractApiSurface(checkoutDir, entryRelPath, ref)
	end)

	process.run({
		"git",
		"worktree",
		"remove",
		"--force",
		checkoutDir,
	}, {
		cwd = repoRoot,
	})

	if not ok then
		error(surfaceOrErr)
	end
	return surfaceOrErr :: types.ApiSurface
end

return extractRefApiSurface
