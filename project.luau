-- All paths are relative to the root of the repo

return {
	SOURCE_PATH = "src",
	BUILD_PATH = "dist",
	WALLY_BUILD_PATH = ".build/wally",
	WALLY_STAGING_PATH = ".build/wally-staging",
	PACKAGES_PATH = "Packages",
	SCRIPTS_PATH = ".lute",

	MODEL_FILENAME = "Storyteller.rbxm",

	SOURCEMAP_PATH = "sourcemap.json",
	BUILD_SOURCEMAP_PATH = "sourcemap-build.json",

	ROJO_BUILD_PROJECT = "build.project.json",
	ROJO_TESTS_PROJECT = "tests.project.json",

	FOLDERS_TO_LINT = {
		"src",
		".lute",
	},

	ROBLOX_UNIT_TESTING_PLACE_ID = "123506190725771",
	ROBLOX_UNIT_TESTING_UNIVERSE_ID = "6599100156",
}
