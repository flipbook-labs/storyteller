local FlipbookBatteries = require("@lpm/flipbook-batteries@v0.14.0")
local fs = require("@std/fs")
local path = require("@std/path")

local project = require("@repo/project")
local stripDevDependencies = require("./stripDevDependencies")

local copyInto = FlipbookBatteries.copyInto

-- Mirrors the `include` list in `wally.toml` apart from `wally.toml` itself,
-- which is written separately after stripping dev packages.
local PACKAGE_PATHS = {
	project.BUILD_PATH,
	"LICENSE",
	"README.md",
	"default.project.json",
}

--[[
	Wally packages and publishes from a project folder, reading `wally.toml` from
	its root. Staging `PACKAGE_PATHS` alongside a trimmed `wally.toml` lets
	`wally package` and `wally publish` omit dev packages without editing the
	tracked `wally.toml` in place.
]]
local function stageWallyPackage(stagingDir: path.Pathlike, sourceDir: path.Pathlike?)
	local root = sourceDir or "."
	local buildPath = path.join(root, project.BUILD_PATH)
	assert(
		fs.exists(buildPath) and fs.type(buildPath) == "dir",
		`expected build directory at "{buildPath}". Run "lute run build --channel prod" first`
	)

	local manifest = fs.readFileToString(path.join(root, "wally.toml"))
	local trimmedManifest = stripDevDependencies(manifest)

	if fs.exists(stagingDir) then
		fs.removeDirectory(stagingDir, {
			recursive = true,
		})
	end
	fs.createDirectory(stagingDir, {
		makeParents = true,
	})

	for _, entry in PACKAGE_PATHS do
		copyInto(path.join(root, entry), path.join(stagingDir, entry))
	end

	fs.writeStringToFile(path.join(stagingDir, "wally.toml"), trimmedManifest)
end

return stageWallyPackage
