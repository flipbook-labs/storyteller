local path = require("@std/path")
local process = require("@std/process")
local system = require("@std/system")

local function trim(text: string): string
	return text:match("^%s*(.-)%s*$") or text
end

--[[
	Creates a temporary directory and returns its resolved path. On macOS, the
	temporary folder is under `/var`, which is a symlink to `/private/var`.
	When a project sits under the `/var` path, luau-lsp can't resolve the
	requires inside its Wally packages and types every package as `any`.

	The template ends in `XXXXXX` because GNU `mktemp` on Linux requires it,
	and BSD `mktemp` on macOS accepts it too.
]]
local function createTempDir(prefix: string): string
	local template = path.format(path.join(system.tmpdir(), `{prefix}.XXXXXX`))
	local mktemp = process.run({
		"mktemp",
		"-d",
		template,
	})
	if not mktemp.ok then
		error(`Failed to create temp directory: {mktemp.stderr}`)
	end

	local realpath = process.run({ "realpath", trim(mktemp.stdout) })
	if not realpath.ok then
		error(`Failed to resolve temp directory: {realpath.stderr}`)
	end
	return trim(realpath.stdout)
end

return createTempDir
