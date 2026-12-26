local FlipbookBatteries = require("@lpm/flipbook-batteries@v0.14.0")
local fs = require("@std/fs")

local find = FlipbookBatteries.find
local rmdir = FlipbookBatteries.rmdir

local PRUNED_DIRECTORIES = {
	"test-utils",
	"e2e",
	"user-journeys",
}

local PRUNED_FILE_PATTERNS = {
	"%.spec%.luau$",
	"%.story%.luau$",
	"%.storybook%.luau$",
	"%.bench%.luau$",
	"jest%.config%.luau$",
}

local function pruneProdBuild(buildDir: string)
	for _, directory in PRUNED_DIRECTORIES do
		local dirPath = `{buildDir}/{directory}`
		if fs.exists(dirPath) then
			rmdir(dirPath)
		end
	end

	for _, pattern in PRUNED_FILE_PATTERNS do
		for _, matchedFile in find(buildDir, pattern) do
			fs.remove(matchedFile)
		end
	end
end

return pruneProdBuild
