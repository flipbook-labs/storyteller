local enums = require("./enums")
local types = require("./types")

local BumpKind = enums.BumpKind
local ChangeKind = enums.ChangeKind
local ExportKind = enums.ExportKind
local Severity = enums.Severity

export type Options = {
	-- The CI run that made the report, which the footer links to.
	runUrl: string?,
}

local function pluralize(count: number, noun: string): string
	return `{count} {noun}{if count == 1 then "" else "s"}`
end

-- Types are full of `<` and `|`. Outside of code, GitHub reads `<T>` as an HTML
-- tag and drops it, and a `|` starts a new table cell.
local function escapeText(text: string): string
	local escaped = text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub("|", "\\|")
	return escaped
end

-- Writes a table cell of code. A `|` ends the cell even inside backticks, so it
-- has to be escaped.
local function formatCodeCell(code: string?): string
	if not code then
		return "–"
	end
	local escaped = code:gsub("|", "\\|")
	return `\`{escaped}\``
end

--[[
	Builds a table of changes. One edit to a type often shows up in several exports,
	so changes that read the same share a row, which lists every place they
	happened.
]]
local function formatChangeTable(report: types.ApiDiffReport, changes: { types.ApiChange }): string
	local rows: { { places: { string }, change: types.ApiChange } } = {}
	local rowIndexes: { [string]: number } = {}

	for _, change in changes do
		local key = `{change.message}\0{change.before or ""}\0{change.after or ""}`
		local place = formatCodeCell(change.path)
		local rowIndex = rowIndexes[key]
		if rowIndex then
			table.insert(rows[rowIndex].places, place)
		else
			table.insert(rows, {
				places = { place },
				change = change,
			})
			rowIndexes[key] = #rows
		end
	end

	local lines = {
		`| Where | Change | \`{report.baselineRef}\` | \`{report.currentRef}\` |`,
		"| --- | --- | --- | --- |",
	}
	for _, row in rows do
		local change = row.change
		table.insert(
			lines,
			`| {table.concat(row.places, "<br>")} | {escapeText(change.message)} | {formatCodeCell(change.before)} | {formatCodeCell(
				change.after
			)} |`
		)
	end
	return table.concat(lines, "\n")
end

-- Lists whole exports in a code block, with a blank line around each one that
-- takes up several lines.
local function formatDeclarations(changes: { types.ApiChange }): string
	local source = ""
	local wasMultiline = false
	for index, change in changes do
		local declaration = change.declaration or change.path
		local isMultiline = declaration:find("\n", 1, true) ~= nil
		if index > 1 then
			source ..= if isMultiline or wasMultiline then "\n\n" else "\n"
		end
		source ..= declaration
		wasMultiline = isMultiline
	end
	return `\`\`\`luau\n{source}\n\`\`\``
end

local function formatDetails(summary: string, body: string, isOpen: boolean): string
	return `<details{if isOpen then " open" else ""}>\n<summary>{summary}</summary>\n\n{body}\n\n</details>`
end

local function formatWarningTable(warnings: { types.ApiWarning }): string
	local lines = {
		"| Export | Why |",
		"| --- | --- |",
	}
	for _, warning in warnings do
		local export = if warning.exportName
			then formatCodeCell(warning.exportName)
			elseif warning.exportKind == ExportKind.Value then "Every value"
			elseif warning.exportKind == ExportKind.Type then "Every type"
			else "–"
		table.insert(lines, `| {export} | {escapeText(warning.message)} |`)
	end
	return table.concat(lines, "\n")
end

local function formatVerdict(
	breakingCount: number,
	breakingTypeCount: number,
	compatibleCount: number,
	warningCount: number
): string
	local parts: { string } = {}
	if breakingCount > 0 then
		table.insert(parts, pluralize(breakingCount, "breaking change"))
	end
	if breakingTypeCount > 0 then
		table.insert(parts, pluralize(breakingTypeCount, "breaking type change"))
	end
	if compatibleCount > 0 then
		table.insert(parts, pluralize(compatibleCount, "compatible change"))
	end

	local verdict = if #parts > 0 then table.concat(parts, ", ") else "no changes"
	if warningCount > 0 then
		return `{verdict}, but some exports couldn't be compared`
	end
	return verdict
end

-- Turns a report into the Markdown that CI posts on a pull request.
local function formatMarkdownReport(report: types.ApiDiffReport, options: Options?): string
	local breaking: { types.ApiChange } = {}
	local removedExports: { types.ApiChange } = {}
	local breakingTypes: { types.ApiChange } = {}
	local removedTypes: { types.ApiChange } = {}
	local compatible: { types.ApiChange } = {}
	local newExports: { types.ApiChange } = {}
	local breakingCount = 0
	local breakingTypeCount = 0

	for _, change in report.changes do
		local isBreaking = change.severity == Severity.Breaking
		local isTypeExport = change.exportKind == ExportKind.Type
		if isBreaking then
			if isTypeExport then
				breakingTypeCount += 1
			else
				breakingCount += 1
			end
		end

		-- Only a change to a whole export has a declaration.
		if change.declaration and change.changeKind == ChangeKind.Removed then
			if isTypeExport then
				table.insert(removedTypes, change)
			else
				table.insert(removedExports, change)
			end
		elseif change.declaration and change.changeKind == ChangeKind.Added then
			table.insert(newExports, change)
		elseif isBreaking then
			if isTypeExport then
				table.insert(breakingTypes, change)
			else
				table.insert(breaking, change)
			end
		else
			table.insert(compatible, change)
		end
	end

	local hasBreaking = breakingCount > 0
	local hasBreakingTypes = breakingTypeCount > 0
	local hasAnyBreaking = hasBreaking or hasBreakingTypes
	local compatibleCount = #report.changes - breakingCount - breakingTypeCount
	local verdict = formatVerdict(breakingCount, breakingTypeCount, compatibleCount, #report.warnings)
	local blocks = {
		"## 🧬 Public API",
		`Comparing \`{report.currentRef}\` with \`{report.baselineRef}\`: {verdict}.`,
	}

	if hasBreaking then
		table.insert(
			blocks,
			`> [!CAUTION]\n> 💥 **{pluralize(breakingCount, "breaking change")}.** Releasing this needs a **{report.recommendedBump:lower()}** version bump.`
		)
	elseif hasBreakingTypes then
		table.insert(
			blocks,
			`> [!WARNING]\n> ⚠️ **{pluralize(breakingTypeCount, "breaking type change")}.** Breaking type changes don't require a major bump. Releasing this needs a **{report.recommendedBump:lower()}** version bump.`
		)
	elseif report.recommendedBump ~= BumpKind.None then
		table.insert(
			blocks,
			`> [!TIP]\n> ✅ **No breaking changes found.** Releasing this needs a **{report.recommendedBump:lower()}** version bump.`
		)
	end

	if #report.noLongerResolved > 0 then
		local names: { string } = {}
		for _, export in report.noLongerResolved do
			table.insert(names, `\`{export.name}\``)
		end
		table.insert(
			blocks,
			`> [!WARNING]\n> 🙈 **{pluralize(#names, "export")} can't be checked anymore:** {table.concat(names, ", ")}. The type was clear in \`{report.baselineRef}\` but isn't now, so a breaking change could be hiding there.`
		)
	end

	if hasBreaking then
		table.insert(blocks, "### 💥 Breaking changes")
		if #breaking > 0 then
			table.insert(blocks, formatChangeTable(report, breaking))
		end
		if #removedExports > 0 then
			table.insert(blocks, `**{pluralize(#removedExports, "removed export")}**`)
			table.insert(blocks, formatDeclarations(removedExports))
		end
	end

	if hasBreakingTypes then
		table.insert(blocks, "### ⚠️ Breaking type changes")
		if #breakingTypes > 0 then
			table.insert(blocks, formatChangeTable(report, breakingTypes))
		end
		if #removedTypes > 0 then
			table.insert(blocks, `**{pluralize(#removedTypes, "removed type export")}**`)
			table.insert(blocks, formatDeclarations(removedTypes))
		end
	end

	-- Breaking changes are what a reviewer has to look at first. When there are any,
	-- the new exports and compatible changes start out closed.
	if #newExports > 0 then
		table.insert(
			blocks,
			formatDetails(
				`✨ <b>{pluralize(#newExports, "new export")}</b>`,
				formatDeclarations(newExports),
				not hasAnyBreaking
			)
		)
	end
	if #compatible > 0 then
		table.insert(
			blocks,
			formatDetails(
				`🌱 <b>{pluralize(#compatible, "compatible change")} to existing exports</b>`,
				formatChangeTable(report, compatible),
				not hasAnyBreaking
			)
		)
	end
	if #report.warnings > 0 then
		table.insert(
			blocks,
			formatDetails(
				"🙈 <b>Exports that couldn't be compared</b>",
				formatWarningTable(report.warnings),
				#report.changes == 0
			)
		)
	end

	local footer = {
		`The public API is every value and type that \`{report.entryModule}\` exports.`,
	}
	local runUrl = if options then options.runUrl else nil
	if runUrl then
		table.insert(footer, `Checked in [this CI run]({runUrl}). Each push replaces this comment.`)
	end
	table.insert(blocks, `<sub>{table.concat(footer, " ")}</sub>`)

	return table.concat(blocks, "\n\n") .. "\n"
end

return formatMarkdownReport
