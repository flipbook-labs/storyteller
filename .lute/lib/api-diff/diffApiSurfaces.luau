local diffTypes = require("./diffTypes")
local enums = require("./enums")
local formatDeclaration = require("./formatDeclaration")
local formatType = require("./formatType")
local mapTypeReferences = require("./mapTypeReferences")
local substituteGenerics = require("./substituteGenerics")
local types = require("./types")

local BumpKind = enums.BumpKind
local ChangeKind = enums.ChangeKind
local ExportKind = enums.ExportKind
local Severity = enums.Severity
local TypeTag = enums.TypeTag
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

--[[
	Callers pass a type's generic arguments by position, so renaming a parameter
	doesn't change anything for them. This gives the baseline's parameters the
	names they have now, so that `Box<T> = { value: T }` and `Box<U> = { value: U }`
	compare as equal.

	A new name can clash with a generic that a function type inside declares. In
	`Box<T> = { make: <U>() -> T }`, renaming `T` to `U` would make `make` return
	its own `U`. When that would happen, the baseline keeps its names, and the
	rename shows up as a change.
]]
local function matchGenericNames(old: types.TypeExport, new: types.TypeExport): types.TypeExport
	local bindings: { [string]: types.TypeExpr } = {}
	local hasRenames = false
	for index, param in old.generics do
		local newParam = new.generics[index]
		if newParam and not param.isPack and not newParam.isPack and newParam.name ~= param.name then
			bindings[param.name] = {
				tag = TypeTag.Reference,
				name = newParam.name,
			}
			hasRenames = true
		end
	end
	if not hasRenames then
		return old
	end

	local hasClash = false
	mapTypeReferences(old.type, function(node: types.TypeExpr, functionGenerics): types.TypeExpr?
		local name = if node.prefix == nil then node.name else nil
		local binding = if name then bindings[name] else nil
		if name and binding and binding.name and functionGenerics[binding.name] and not functionGenerics[name] then
			hasClash = true
		end
		return nil
	end)
	if hasClash then
		return old
	end

	local generics: { types.GenericParam } = {}
	for _, param in old.generics do
		local binding = bindings[param.name]
		table.insert(generics, {
			name = if binding and binding.name then binding.name else param.name,
			isPack = param.isPack,
			default = if param.default then substituteGenerics(param.default, bindings) else nil,
		})
	end

	local renamedType = substituteGenerics(old.type, bindings)
	return {
		name = old.name,
		generics = generics,
		type = renamedType,
		signature = formatType(renamedType),
	}
end

local function computeBump(changes: { types.ApiChange }): (types.BumpKind, boolean)
	local hasBreaking = false
	local hasAdditive = false
	local hasNonBreaking = false

	for _, change in changes do
		if change.severity == Severity.Breaking then
			hasBreaking = true
		elseif change.severity == Severity.Additive then
			hasAdditive = true
		else
			hasNonBreaking = true
		end
	end

	if hasBreaking then
		return BumpKind.Major, true
	elseif hasAdditive then
		return BumpKind.Minor, false
	elseif hasNonBreaking then
		return BumpKind.Patch, false
	end
	return BumpKind.None, false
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
			diffTypes.diffTypeExprs(oldExport.type, newExport.type, Variance.Covariant, ExportKind.Value, name, changes)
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
		if newType then
			oldType = matchGenericNames(oldType, newType)
		end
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
			diffTypes.diffGenerics(oldType.generics, newType.generics, ExportKind.Type, name, changes)
			diffTypes.diffTypeExprs(oldType.type, newType.type, Variance.Invariant, ExportKind.Type, name, changes)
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

	local bump, hasBreaking = computeBump(changes)

	return {
		schemaVersion = 1,
		baselineRef = baseline.ref or "baseline",
		currentRef = current.ref or "current",
		entryModule = current.entryModule,
		recommendedBump = bump,
		hasBreakingChanges = hasBreaking,
		changes = changes,
		noLongerResolved = noLongerResolved,
		warnings = warnings,
	}
end

return diffApiSurfaces
