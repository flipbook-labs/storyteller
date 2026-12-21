local enums = require("./enums")
local types = require("./types")

local Severity = enums.Severity

local function formatChangeBullet(change: types.ApiChange): string
	local kindLabel = if change.exportKind == "type" then "type" else "value"
	local header = `- \`{change.path}\` ({kindLabel}): {change.message}`

	if change.before and change.after then
		return `{header}\n  - Before: \`{change.before}\`\n  - After: \`{change.after}\``
	elseif change.before then
		return `{header}\n  - Before: \`{change.before}\``
	elseif change.after then
		return `{header}\n  - After: \`{change.after}\``
	end

	return header
end

local function appendSection(lines: { string }, heading: string, items: { types.ApiChange })
	if #items == 0 then
		return
	end
	table.insert(lines, "")
	table.insert(lines, `### {heading}`)
	table.insert(lines, "")
	for _, change in items do
		table.insert(lines, formatChangeBullet(change))
	end
end

local function formatMarkdownReport(report: types.ApiDiffReport): string
	local lines: { string } = {
		`## Public API diff (\`{report.baselineRef}\` -> \`{report.currentRef}\`)`,
		"",
	}

	if #report.changes == 0 and #report.warnings > 0 then
		table.insert(
			lines,
			`No changes found in \`{report.entryModule}\`, but some exports could not be compared. See the warnings below.`
		)
	elseif #report.changes == 0 then
		table.insert(lines, `No public API changes detected in \`{report.entryModule}\`.`)
	else
		table.insert(lines, `Recommended version bump: \`{report.recommendedBump}\``)

		local breaking: { types.ApiChange } = {}
		local additions: { types.ApiChange } = {}
		local nonBreaking: { types.ApiChange } = {}

		for _, change in report.changes do
			if change.severity == Severity.Breaking then
				table.insert(breaking, change)
			elseif change.severity == Severity.Additive then
				table.insert(additions, change)
			else
				table.insert(nonBreaking, change)
			end
		end

		appendSection(lines, "Breaking changes", breaking)
		appendSection(lines, "Additions", additions)
		appendSection(lines, "Non-breaking changes", nonBreaking)
	end

	if #report.warnings > 0 then
		table.insert(lines, "")
		table.insert(lines, "### Warnings")
		table.insert(lines, "")
		for _, warning in report.warnings do
			if warning.exportName then
				table.insert(lines, `- \`{warning.exportName}\`: {warning.message}`)
			else
				table.insert(lines, `- {warning.message}`)
			end
		end
	end

	return table.concat(lines, "\n") .. "\n"
end

return formatMarkdownReport
