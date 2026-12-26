local canonicalizeGenerics = require("./canonicalizeGenerics")
local diffTypes = require("./diffTypes")
local enums = require("./enums")
local formatDeclaration = require("./formatDeclaration")
local types = require("./types")

local BumpKind = enums.BumpKind
local ChangeKind = enums.ChangeKind
local ExportKind = enums.ExportKind
local Severity = enums.Severity
local Variance = enums.Variance

local function getSortedKeys<T>(map: { [string]: T }): { string }
	local keys: { string } = {}
	for key in map do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end

local function isResolved(surface: types.ApiSurface, exportKind: types.ExportKind, name: string): boolean
	for _, warning in surface.warnings do
		if warning.exportKind == exportKind and (warning.exportName == nil or warning.exportName == name) then
			return false
		end
	end
	return true
end

--[[
	Comparing an export needs its type from both sides. When one side couldn't
	resolve it, the export would look removed, added, or changed even if nobody
	touched it. So an export with a warning on either side isn't compared.
]]
local function isComparable(
	baseline: types.ApiSurface,
	current: types.ApiSurface,
	exportKind: types.ExportKind,
	name: string
): boolean
	return isResolved(baseline, exportKind, name) and isResolved(current, exportKind, name)
end

local function computeBump(changes: { types.ApiChange }): (types.BumpKind, boolean, boolean)
	local hasBreakingValue = false
	local hasBreakingType = false
	local hasAdditive = false
	local hasNonBreaking = false

	for _, change in changes do
		if change.severity == Severity.Breaking then
			if change.exportKind == ExportKind.Type then
				hasBreakingType = true
			else
				hasBreakingValue = true
			end
		elseif change.severity == Severity.Additive then
			hasAdditive = true
		else
			hasNonBreaking = true
		end
	end

	if hasBreakingValue then
		return BumpKind.Major, true, hasBreakingType
	elseif hasBreakingType or hasAdditive then
		return BumpKind.Minor, false, hasBreakingType
	elseif hasNonBreaking then
		return BumpKind.Patch, false, false
	end
	return BumpKind.None, false, false
end

local function diffApiSurfaces(baseline: types.ApiSurface, current: types.ApiSurface): types.ApiDiffReport
	local changes: { types.ApiChange } = {}
	local noLongerResolved: { types.ExportRef } = {}

	for _, name in getSortedKeys(baseline.values) do
		if not isComparable(baseline, current, ExportKind.Value, name) then
			if isResolved(baseline, ExportKind.Value, name) then
				table.insert(noLongerResolved, {
					exportKind = ExportKind.Value,
					name = name,
				})
			end
			continue
		end
		local oldExport = baseline.values[name]
		local newExport = current.values[name]
		if not newExport then
			table.insert(changes, {
				exportKind = ExportKind.Value,
				changeKind = ChangeKind.Removed,
				severity = Severity.Breaking,
				path = name,
				message = `Removed value export "{name}"`,
				before = oldExport.signature,
				declaration = formatDeclaration(ExportKind.Value, name, oldExport.type),
			})
		else
			local oldValue = canonicalizeGenerics(oldExport.type)
			local newValue = canonicalizeGenerics(newExport.type)
			diffTypes.diffTypeExprs(oldValue, newValue, Variance.Covariant, ExportKind.Value, name, changes)
		end
	end

	for _, name in getSortedKeys(current.values) do
		if not isComparable(baseline, current, ExportKind.Value, name) then
			continue
		end
		if not baseline.values[name] then
			local newExport = current.values[name]
			table.insert(changes, {
				exportKind = ExportKind.Value,
				changeKind = ChangeKind.Added,
				severity = Severity.Additive,
				path = name,
				message = `Added value export "{name}"`,
				after = newExport.signature,
				declaration = formatDeclaration(ExportKind.Value, name, newExport.type),
			})
		end
	end

	for _, name in getSortedKeys(baseline.types) do
		if not isComparable(baseline, current, ExportKind.Type, name) then
			if isResolved(baseline, ExportKind.Type, name) then
				table.insert(noLongerResolved, {
					exportKind = ExportKind.Type,
					name = name,
				})
			end
			continue
		end
		local oldType = baseline.types[name]
		local newType = current.types[name]
		if not newType then
			table.insert(changes, {
				exportKind = ExportKind.Type,
				changeKind = ChangeKind.Removed,
				severity = Severity.Breaking,
				path = name,
				message = `Removed exported type "{name}"`,
				before = oldType.signature,
				declaration = formatDeclaration(ExportKind.Type, name, oldType.type, oldType.generics),
			})
		else
			local oldBody, oldGenerics = canonicalizeGenerics(oldType.type, oldType.generics)
			local newBody, newGenerics = canonicalizeGenerics(newType.type, newType.generics)
			diffTypes.diffGenerics(oldGenerics, newGenerics, ExportKind.Type, name, changes)
			diffTypes.diffTypeExprs(oldBody, newBody, Variance.Invariant, ExportKind.Type, name, changes)
		end
	end

	for _, name in getSortedKeys(current.types) do
		if not isComparable(baseline, current, ExportKind.Type, name) then
			continue
		end
		if not baseline.types[name] then
			local newType = current.types[name]
			table.insert(changes, {
				exportKind = ExportKind.Type,
				changeKind = ChangeKind.Added,
				severity = Severity.Additive,
				path = name,
				message = `Added exported type "{name}"`,
				after = newType.signature,
				declaration = formatDeclaration(ExportKind.Type, name, newType.type, newType.generics),
			})
		end
	end

	local warnings: { types.ApiWarning } = {}
	local seenWarnings: { [string]: boolean } = {}
	for _, warningList in { baseline.warnings, current.warnings } do
		for _, warning in warningList do
			local key = `{warning.exportName or ""}\0{warning.message}`
			if not seenWarnings[key] then
				seenWarnings[key] = true
				table.insert(warnings, warning)
			end
		end
	end

	local bump, hasBreaking, hasBreakingTypes = computeBump(changes)

	return {
		schemaVersion = 1,
		baselineRef = baseline.ref or "baseline",
		currentRef = current.ref or "current",
		entryModule = current.entryModule,
		recommendedBump = bump,
		hasBreakingChanges = hasBreaking,
		hasBreakingTypeChanges = hasBreakingTypes,
		changes = changes,
		noLongerResolved = noLongerResolved,
		warnings = warnings,
	}
end

return diffApiSurfaces
