local fs = require("@std/fs")
local path = require("@std/path")
local process = require("@std/process")

local createTempDir = require("./createTempDir")

local COMMENT_MARKER = "<!-- storyteller-api-diff -->"

local function runGh(args: { string }): string
	local command = { "gh" }
	table.move(args, 1, #args, 2, command)
	local result = process.run(command)
	if not result.ok then
		error(`gh {table.concat(args, " ")} failed: {result.stderr}`)
	end
	return result.stdout
end

--[[
	Posts `body` on a pull request, or edits the comment it posted before, so
	each pull request carries a single report that stays current. Each comment
	opens with a hidden HTML marker, which is how a later run finds the
	earlier one.
]]
local function postPullRequestComment(repo: string, pullRequest: string, body: string)
	local existingIds = runGh({
		"api",
		"--paginate",
		`repos/{repo}/issues/{pullRequest}/comments`,
		"--jq",
		`.[] | select(.body | startswith({string.format("%q", COMMENT_MARKER)})) | .id`,
	})
	local existingId = existingIds:match("^%s*(%d+)")

	-- `gh api` reads a field from a file with `@path`, which keeps a long
	-- Markdown body out of the argument list.
	local tmpDir = createTempDir("storyteller-api-comment")
	local bodyPath = path.format(path.join(tmpDir, "body.md"))
	fs.writeStringToFile(bodyPath, `{COMMENT_MARKER}\n{body}`)

	local ok, err = pcall(function()
		if existingId then
			runGh({
				"api",
				"--method",
				"PATCH",
				`repos/{repo}/issues/comments/{existingId}`,
				"-F",
				`body=@{bodyPath}`,
			})
		else
			runGh({
				"api",
				"--method",
				"POST",
				`repos/{repo}/issues/{pullRequest}/comments`,
				"-F",
				`body=@{bodyPath}`,
			})
		end
	end)

	fs.removeDirectory(tmpDir, {
		recursive = true,
	})
	if not ok then
		error(err)
	end
end

return postPullRequestComment
