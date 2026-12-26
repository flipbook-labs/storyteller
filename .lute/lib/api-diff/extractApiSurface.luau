local fs = require("@std/fs")
local path = require("@std/path")
local process = require("@std/process")
local system = require("@std/system")

local createTempDir = require("./createTempDir")
local extractDocsFromSource = require("./extractDocsFromSource")
local extractTypesFromSource = require("./extractTypesFromSource")
local parseAnnotatedExports = require("./parseAnnotatedExports")
local parseAnnotatedLocals = require("./parseAnnotatedLocals")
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
		`\{\n  "languageMode": "strict",\n  "aliases": \{\n    "pkg": "{pkgDir}",\n    "root": "{srcDir}"\n  \}\n\}\n`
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

local function buildEntryRequireSpecifier(entryRelPath: string): string
	local normalized = entryRelPath:gsub("^%./", ""):gsub("%.luau$", "")
	if normalized:sub(1, 4) == "src/" then
		return `@root/{normalized:sub(5)}`
	end
	return `./{normalized}`
end

local function extractApiSurface(repoDir: string, entryRelPath: string, refLabel: string): types.ApiSurface
	local defsPath = downloadGlobalDefs()
	local tmpDir = createTempDir("storyteller-api-diff")

	local ok, surfaceOrErr = pcall(function(): types.ApiSurface
		local luaurcPath = writeTempLuaurc(tmpDir, repoDir)
		local sourcemapPath = generateSourcemap(repoDir, tmpDir)

		local probePath = path.format(path.join(tmpDir, "probe.luau"))
		local requireSpecifier = buildEntryRequireSpecifier(entryRelPath)
		fs.writeStringToFile(probePath, `local API = require("{requireSpecifier}")\nreturn API\n`)

		local annotatedEntry = runLuauLspAnnotate(repoDir, probePath, defsPath, luaurcPath, sourcemapPath)
		local values, valueWarnings = parseAnnotatedExports(annotatedEntry, "API")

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

		local entryFullPath = path.format(path.join(repoDir, entryRelPath))
		local sourceLookup: types.SourceLookup = {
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
		}

		local exportedTypes, typeWarnings = extractTypesFromSource(entryFullPath, sourceLookup)
		local extractedDocs = extractDocsFromSource(entryFullPath, sourceLookup)

		local repoPrefix = `{repoDir}/`
		local function normalizeLocation(location: types.SourceLocation?): types.SourceLocation?
			if not location then
				return nil
			end
			local prefixAt, prefixEnd = location.file:find(repoPrefix, 1, true)
			return {
				file = if prefixAt == 1 and prefixEnd then location.file:sub(prefixEnd + 1) else location.file,
				line = location.line,
			}
		end

		for name, valueExport in values do
			local valueDoc = extractedDocs.values[name]
			if valueDoc then
				valueExport.doc = valueDoc.doc
				valueExport.location = normalizeLocation(valueDoc.location)
				valueExport.category = valueDoc.category
			end
		end

		for name, typeExport in exportedTypes do
			local typeDoc = extractedDocs.types[name]
			if typeDoc then
				typeExport.doc = typeDoc.doc
				typeExport.location = normalizeLocation(typeDoc.location)
			end
		end

		-- Warnings name files relative to the checkout, so the baseline and the
		-- working tree word the same problem the same way.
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
			doc = extractedDocs.moduleDoc,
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
