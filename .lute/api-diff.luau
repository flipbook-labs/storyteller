local cli = require("@lpm/batteries@v1.0.1-nightly.20261115/cli")
local fs = require("@std/fs")
local path = require("@std/path")
local process = require("@std/process")

local checkChangewriteGate = require("@repo/.lute/lib/api-diff/checkChangewriteGate")
local diffApiSurfaces = require("@repo/.lute/lib/api-diff/diffApiSurfaces")
local extractApiSurface = require("@repo/.lute/lib/api-diff/extractApiSurface")
local extractRefApiSurface = require("@repo/.lute/lib/api-diff/extractRefApiSurface")
local formatMarkdownReport = require("@repo/.lute/lib/api-diff/formatMarkdownReport")
local logger = require("@repo/.lute/lib/logger")
local postPullRequestComment = require("@repo/.lute/lib/api-diff/postPullRequestComment")
local serializeJson = require("@repo/.lute/lib/api-diff/serializeJson")

local args = cli.parser()

args:add("base", "option", {
	help = "Git ref to compare against. Defaults to the latest release tag",
})
args:add("entry", "option", {
	help = "Entry module path relative to the repo root",
	default = "src/init.luau",
})
args:add("gate", "flag", {
	help = "Exit with an error on breaking or no longer resolvable exports unless a pending Changewrite entry is major or flagged Breaking",
})
args:add("markdown-out", "option", {
	help = "Write the Markdown report to this file",
})
args:add("json-out", "option", {
	help = "Write the JSON diff report to this file",
})
args:add("ir-out", "option", {
	help = "Write the working tree's extracted API to this file as JSON",
})
args:add("sha", "option", {
	help = "Commit to name in the report. Without it, the report says `working tree`",
})
args:add("run-url", "option", {
	help = "Link to the CI run that made the report, for its footer",
})
args:add("repo", "option", {
	help = "GitHub repository (owner/name) for --pr",
})
args:add("pr", "option", {
	help = "Post the Markdown report as a comment on this pull request number, or update the earlier one",
})
args:add("head-repo", "option", {
	help = "Repository (owner/name) the pull request's branch is in. When it isn't --repo, the report isn't posted",
})

args:parse({ ... })

local CHANGES_DIR = ".changes"

local function getLatestReleaseTag(): string
	local result = process.run({
		"git",
		"describe",
		"--tags",
		"--abbrev=0",
	})
	if not result.ok then
		error(`Could not find a release tag to compare against: {result.stderr}`)
	end
	return result.stdout:match("^%s*(.-)%s*$") or result.stdout
end

local function readChangewriteEntries(): { [string]: string }
	local entries: { [string]: string } = {}
	if not fs.exists(CHANGES_DIR) then
		return entries
	end

	for _, entry in fs.listDirectory(CHANGES_DIR) do
		if entry.type == "file" then
			entries[entry.name] = fs.readFileToString(path.join(CHANGES_DIR, entry.name))
		end
	end
	return entries
end

local repoRoot = path.format(process.cwd())
local baseRef = args:get("base") or getLatestReleaseTag()
local entryPath = args:get("entry") or "src/init.luau"
local sha = args:get("sha")
local currentRef = if sha then sha:sub(1, 7) else "working tree"

logger.info(`extracting the API at {baseRef}`)
local baselineSurface = extractRefApiSurface(repoRoot, baseRef, entryPath)

logger.info("extracting the API in the working tree")
local currentSurface = extractApiSurface(repoRoot, entryPath, currentRef)

local report = diffApiSurfaces(baselineSurface, currentSurface)
local markdown = formatMarkdownReport(report, {
	runUrl = args:get("run-url"),
})
print(markdown)

local markdownOut = args:get("markdown-out")
if markdownOut then
	fs.writeStringToFile(markdownOut, markdown)
end

local jsonOut = args:get("json-out")
if jsonOut then
	fs.writeStringToFile(jsonOut, `{serializeJson(report, true)}\n`)
end

local irOut = args:get("ir-out")
if irOut then
	fs.writeStringToFile(irOut, `{serializeJson(currentSurface, true)}\n`)
end

local pullRequest = args:get("pr")
if pullRequest then
	local repo = args:get("repo")
	if not repo then
		error("--pr needs --repo to know which repository the pull request is in")
	end
	-- A pull request from a fork gets a read-only token in CI, so the comment
	-- can't be posted. CI also passes --markdown-out, so the report still shows
	-- in the job summary.
	local headRepo = args:get("head-repo")
	if headRepo and headRepo ~= repo then
		logger.info(`not posting the report, because the pull request comes from the fork {headRepo}`)
	else
		logger.info(`posting the report on {repo}#{pullRequest}`)
		postPullRequestComment(repo, pullRequest, markdown)
	end
end

if args:has("gate") and (report.hasBreakingChanges or #report.noLongerResolved > 0) then
	local gate = checkChangewriteGate(readChangewriteEntries())
	if gate.isAllowed then
		logger.info(`breaking changes are declared by {table.concat(gate.matchingEntries, ", ")}`)
	else
		if #report.noLongerResolved > 0 then
			local names: { string } = {}
			for _, export in report.noLongerResolved do
				table.insert(names, `{export.name} ({export.exportKind})`)
			end
			logger.err(
				`can't check these exports, which resolved at {baseRef} but no longer do: {table.concat(names, ", ")}`
			)
		end
		logger.err(
			`breaking or unresolved changes to the public API need a {CHANGES_DIR} entry with bump = "major" or flags = \{ "Breaking" \}`
		)
		process.exit(1)
	end
end
