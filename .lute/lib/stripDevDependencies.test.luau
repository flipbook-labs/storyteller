local expect = require("@std/test/assert")
local test = require("@std/test")

local stripDevDependencies = require("./stripDevDependencies")

test.case("strips the commented dev-dependencies block at the end of the manifest", function()
	local manifest = table.concat({
		"[package]",
		'name = "flipbook-labs/storyteller"',
		'version = "1.0.0"',
		"",
		"[dependencies]",
		'Archivist = "flipbook-labs/archivist@0.3.1"',
		'Sift = "csqrl/sift@0.0.8"',
		"",
		"# [dev-dependencies]",
		'Fusion = "elttob/fusion@0.2.0"',
		'Jest = "roblox/jest@3.21.0"',
		'UILabs = "pepeeltoro41/ui-labs@2.4.2"',
	}, "\n")

	local expected = table.concat({
		"[package]",
		'name = "flipbook-labs/storyteller"',
		'version = "1.0.0"',
		"",
		"[dependencies]",
		'Archivist = "flipbook-labs/archivist@0.3.1"',
		'Sift = "csqrl/sift@0.0.8"',
	}, "\n") .. "\n"

	expect.eq(stripDevDependencies(manifest), expected)
end)

test.case("keeps later TOML sections and drops comments inside dev-dependencies", function()
	local manifest = table.concat({
		"[dependencies]",
		'Sift = "csqrl/sift@0.0.8"',
		"",
		"# [dev-dependencies]",
		"# Test-only libraries",
		'Jest = "roblox/jest@3.21.0"',
		"",
		"[server-dependencies]",
		'ServerPkg = "scope/server@1.0.0"',
	}, "\n")

	local expected = table.concat({
		"[dependencies]",
		'Sift = "csqrl/sift@0.0.8"',
		"",
		"[server-dependencies]",
		'ServerPkg = "scope/server@1.0.0"',
	}, "\n") .. "\n"

	expect.eq(stripDevDependencies(manifest), expected)
end)

test.case("handles CRLF line endings", function()
	local manifest = table.concat({
		"[dependencies]",
		'Sift = "csqrl/sift@0.0.8"',
		"",
		"# [dev-dependencies]",
		'Jest = "roblox/jest@3.21.0"',
	}, "\r\n")

	local expected = table.concat({
		"[dependencies]",
		'Sift = "csqrl/sift@0.0.8"',
	}, "\n") .. "\n"

	expect.eq(stripDevDependencies(manifest), expected)
end)

test.case("errors when the dev-dependencies marker is missing", function()
	local manifest = table.concat({
		"[package]",
		'name = "flipbook-labs/storyteller"',
		"",
		"[dependencies]",
		'Sift = "csqrl/sift@0.0.8"',
	}, "\n")

	expect.throws(function()
		stripDevDependencies(manifest)
	end)
end)
