local fs = require("@std/fs")
local path = require("@std/path")
local process = require("@std/process")
local system = require("@std/system")

local createTempDir = require("./createTempDir")
local extractExportNamesFromSource = require("./extractExportNamesFromSource")
local extractTypesFromSource = require("./extractTypesFromSource")
local parseAnnotatedExports = require("./parseAnnotatedExports")
local parseAnnotatedLocals = require("./parseAnnotatedLocals")
local probeValueExports = require("./probeValueExports")
local types = require("./types")

local GLOBAL_TYPES_URL = "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.lua"

local function downloadGlobalDefs(): string
	local defsPath = path.format(path.join(system.tmpdir(), "globalTypes.d.luau"))
	local result = process.run({
		"curl",
		"-fsSL",
		"-o",
		defsPath,
		GLOBAL_TYPES_URL,
	})
	if not result.ok then
		error(`Failed to download globalTypes.d.luau: {result.stderr}`)
	end
	return defsPath
end

local function resolveModuleFile(basePath: string): string?
	local direct = `{basePath}.luau`
	if fs.exists(direct) then
		return direct
	end
	local initFile = path.format(path.join(basePath, "init.luau"))
	if fs.exists(initFile) then
		return initFile
	end
	if fs.exists(basePath) then
		return basePath
	end
	return nil
end

local function resolveSpecifier(repoDir: string, specifier: string, fromFile: string): string?
	local srcDir = path.format(path.join(repoDir, "src"))

	if specifier:sub(1, 6) == "@self/" then
		local rest = specifier:sub(7)
		local baseDir = path.format(path.dirname(fromFile))
		return resolveModuleFile(path.format(path.join(baseDir, rest)))
	elseif specifier:sub(1, 6) == "@root/" then
		local rest = specifier:sub(7)
		return resolveModuleFile(path.format(path.join(srcDir, rest)))
	elseif specifier:sub(1, 6) == "@repo/" then
		local rest = specifier:sub(7)
		return resolveModuleFile(path.format(path.join(repoDir, rest)))
	elseif specifier:sub(1, 2) == "./" or specifier:sub(1, 3) == "../" then
		local baseDir = path.format(path.dirname(fromFile))
		return resolveModuleFile(path.format(path.join(baseDir, specifier)))
	end

	return nil
end

local function writeTempLuaurc(tmpDir: string, repoDir: string): string
	local luaurcPath = path.format(path.join(tmpDir, ".luaurc"))
	local pkgDir = path.format(path.join(repoDir, "Packages"))
	local srcDir = path.format(path.join(repoDir, "src"))

	local content =
		`\{\n  "languageMode": "strict",\n  "aliases": \{\n    "pkg": "{pkgDir}",\n    "repo": "{repoDir}",\n    "root": "{srcDir}"\n  \}\n\}\n`
	fs.writeStringToFile(luaurcPath, content)
	return luaurcPath
end

local function generateSourcemap(repoDir: string, tmpDir: string): string
	local sourcemapPath = path.format(path.join(tmpDir, "sourcemap.json"))
	local result = process.run({
		"rojo",
		"sourcemap",
		"build.project.json",
		"-o",
		sourcemapPath,
	}, {
		cwd = repoDir,
	})
	if not result.ok then
		error(`rojo sourcemap failed: {result.stderr}`)
	end
	return sourcemapPath
end

local function runLuauLspAnnotate(
	repoDir: string,
	targetFile: string,
	defsPath: string,
	luaurcPath: string,
	sourcemapPath: string
): string
	-- The sourcemap lists files relative to the project root, so luau-lsp has
	-- to run from there to match them.
	local result = process.run({
		"luau-lsp",
		"analyze",
		`--defs={defsPath}`,
		`--base-luaurc={luaurcPath}`,
		`--sourcemap={sourcemapPath}`,
		"--annotate",
		targetFile,
	}, {
		cwd = repoDir,
	})
	return result.stdout
end

--[[
	A module like ControlTypes defines a value with GreenTea, then exports its
	type with `export type X = typeof(X)`. luau-lsp prints the local `X` under
	that alias name, which says nothing about its fields. So the module is
	copied with those `export type` lines commented out, and luau-lsp prints
	the copy's locals with their full table types instead.

	The copy lives in a temporary folder, so a `./` or `@self` require inside
	it would point at the wrong place. ControlTypes requires through `@root`
	and `@pkg`, which the temporary `.luaurc` maps back into the checkout.
]]
local function stripTypeofExportAliases(source: string): string
	local lines = source:split("\n")
	for index, line in lines do
		if line:match("^%s*export%s+type%s+[%a_][%w_]*%s*=%s*typeof%s*%(") then
			lines[index] = `-- {line}`
		end
	end
	return table.concat(lines, "\n")
end

local function formatPropertyAccess(name: string): string
	if name:match("^[%a_][%w_]*$") then
		return `.{name}`
	end
	return `[{string.format("%q", name)}]`
end

local function buildEntryRequireSpecifier(entryRelPath: string): string
	local normalized = entryRelPath:gsub("^%./", ""):gsub("%.luau$", "")
	if normalized:sub(1, 4) == "src/" then
		return `@root/{normalized:sub(5)}`
	end
	return `@repo/{normalized}`
end

local function extractApiSurface(repoDir: string, entryRelPath: string, refLabel: string): types.ApiSurface
	local defsPath = downloadGlobalDefs()
	local tmpDir = createTempDir("storyteller-api-diff")

	local ok, surfaceOrErr = pcall(function(): types.ApiSurface
		local luaurcPath = writeTempLuaurc(tmpDir, repoDir)
		local sourcemapPath = generateSourcemap(repoDir, tmpDir)

		local entryFullPath = path.format(path.join(repoDir, entryRelPath))
		local probePath = path.format(path.join(tmpDir, "probe.luau"))
		local requireSpecifier = buildEntryRequireSpecifier(entryRelPath)
		fs.writeStringToFile(probePath, `local API = require("{requireSpecifier}")\nreturn API\n`)

		local annotatedEntry = runLuauLspAnnotate(repoDir, probePath, defsPath, luaurcPath, sourcemapPath)
		local values, valueWarnings = parseAnnotatedExports(annotatedEntry, "API")

		--[[
			When any exported member has a recursive type that `luau-lsp --annotate`
			cannot print (such as `React.ReactNode`), annotating the whole `API`
			table aborts with empty stdout. Fall back to probing individual members
			without binding the full export table to a local.
		]]
		if annotatedEntry:match("%S") == nil and fs.exists(entryFullPath) then
			local exportNames = extractExportNamesFromSource(fs.readFileToString(entryFullPath))
			if exportNames and #exportNames > 0 then
				local batchCounter = 0
				values, valueWarnings = probeValueExports(exportNames, function(batch: { string })
					batchCounter += 1
					local lines: { string } = {}
					local returns: { string } = {}
					for index, name in batch do
						local binding = `__export_{index}`
						table.insert(
							lines,
							`local {binding} = require("{requireSpecifier}"){formatPropertyAccess(name)}`
						)
						table.insert(returns, binding)
					end
					table.insert(lines, `return {table.concat(returns, ", ")}`)

					local batchProbePath = path.format(path.join(tmpDir, `probe_batch_{batchCounter}.luau`))
					fs.writeStringToFile(batchProbePath, `{table.concat(lines, "\n")}\n`)

					local annotatedBatch =
						runLuauLspAnnotate(repoDir, batchProbePath, defsPath, luaurcPath, sourcemapPath)
					if annotatedBatch:match("%S") == nil then
						return nil
					end

					local parsedLocals = parseAnnotatedLocals(annotatedBatch)
					local resolved: { [string]: types.TypeExpr } = {}
					for index, name in batch do
						local parsedType = parsedLocals[`__export_{index}`]
						if parsedType then
							resolved[name] = parsedType
						end
					end
					return resolved
				end)
			end
		end

		local typeofCache: { [string]: { [string]: types.TypeExpr } } = {}
		local shadowCounter = 0

		local function resolveTypeof(modulePath: string, expressionName: string): types.TypeExpr?
			local cached = typeofCache[modulePath]
			if not cached then
				local source = fs.readFileToString(modulePath)
				shadowCounter += 1
				local shadowPath = path.format(path.join(tmpDir, `typeof_shadow_{shadowCounter}.luau`))
				fs.writeStringToFile(shadowPath, stripTypeofExportAliases(source))

				local annotatedShadow = runLuauLspAnnotate(repoDir, shadowPath, defsPath, luaurcPath, sourcemapPath)
				cached = parseAnnotatedLocals(annotatedShadow)
				typeofCache[modulePath] = cached
			end
			return cached[expressionName]
		end

		local exportedTypes, typeWarnings = extractTypesFromSource(entryFullPath, {
			readFile = function(filePath: string): string?
				if not fs.exists(filePath) then
					return nil
				end
				return fs.readFileToString(filePath)
			end,
			resolveModule = function(specifier: string, fromPath: string): string?
				return resolveSpecifier(repoDir, specifier, fromPath)
			end,
			resolveTypeof = resolveTypeof,
		})

		-- Warnings name files relative to the checkout, so the baseline and the
		-- working tree word the same problem the same way.
		local repoPrefix = `{repoDir}/`
		local warnings: { types.ApiWarning } = {}
		for _, warningList in { valueWarnings, typeWarnings } do
			for _, warning in warningList do
				local prefixAt, prefixEnd = warning.message:find(repoPrefix, 1, true)
				table.insert(warnings, {
					exportKind = warning.exportKind,
					exportName = warning.exportName,
					message = if prefixAt and prefixEnd
						then warning.message:sub(1, prefixAt - 1) .. warning.message:sub(prefixEnd + 1)
						else warning.message,
				})
			end
		end

		return {
			schemaVersion = 1,
			entryModule = entryRelPath,
			ref = refLabel,
			values = values,
			types = exportedTypes,
			warnings = warnings,
		}
	end)

	fs.removeDirectory(tmpDir, {
		recursive = true,
	})

	if not ok then
		error(surfaceOrErr)
	end
	return surfaceOrErr :: types.ApiSurface
end

return extractApiSurface
