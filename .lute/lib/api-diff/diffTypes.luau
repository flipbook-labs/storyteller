local enums = require("./enums")
local formatType = require("./formatType")
local formatTypeKey = require("./formatTypeKey")
local types = require("./types")

local ChangeKind = enums.ChangeKind
local Severity = enums.Severity
local TypePackTag = enums.TypePackTag
local TypeTag = enums.TypeTag
local Variance = enums.Variance

local diffTypeExprs: (
	before: types.TypeExpr,
	after: types.TypeExpr,
	variance: types.Variance,
	exportKind: types.ExportKind,
	path: string,
	changes: { types.ApiChange }
) -> ()

local function isOptionalExpr(expr: types.TypeExpr): boolean
	return expr.tag == TypeTag.Optional
end

local function unwrapOptional(expr: types.TypeExpr): types.TypeExpr
	if expr.tag == TypeTag.Optional and expr.inner then
		return expr.inner
	end
	return expr
end

local function getUnionMemberSet(expr: types.TypeExpr): { [string]: types.TypeExpr }
	local set: { [string]: types.TypeExpr } = {}
	if expr.tag == TypeTag.Union and expr.members then
		for _, member in expr.members do
			set[formatTypeKey(member)] = member
		end
	else
		set[formatTypeKey(expr)] = expr
	end
	return set
end

local function pushChange(
	changes: { types.ApiChange },
	exportKind: types.ExportKind,
	changeKind: types.ChangeKind,
	severity: types.Severity,
	path: string,
	message: string,
	before: string?,
	after: string?
)
	table.insert(changes, {
		exportKind = exportKind,
		changeKind = changeKind,
		severity = severity,
		path = path,
		message = message,
		before = before,
		after = after,
	})
end

local function getSortedKeys<T>(map: { [string]: T }?): { string }
	local keys: { string } = {}
	if map then
		for key in map do
			table.insert(keys, key)
		end
		table.sort(keys)
	end
	return keys
end

local function diffGenerics(
	beforeGenerics: { types.GenericParam }?,
	afterGenerics: { types.GenericParam }?,
	exportKind: types.ExportKind,
	path: string,
	changes: { types.ApiChange }
)
	local beforeList = beforeGenerics or {}
	local afterList = afterGenerics or {}

	if #afterList < #beforeList then
		pushChange(
			changes,
			exportKind,
			ChangeKind.Modified,
			Severity.Breaking,
			`{path}<>`,
			`Removed generic parameter ({#beforeList} -> {#afterList})`,
			nil,
			nil
		)
		return
	end

	-- A caller that leaves a parameter out gets its default, so removing or changing
	-- the default breaks that caller.
	for index, oldParam in beforeList do
		local newParam = afterList[index]
		local oldKey = if oldParam.default then formatTypeKey(oldParam.default) else nil
		local newKey = if newParam.default then formatTypeKey(newParam.default) else nil
		local oldDefault = if oldParam.default then formatType(oldParam.default) else nil
		local newDefault = if newParam.default then formatType(newParam.default) else nil
		local genericPath = `{path}<{newParam.displayName or newParam.name}>`
		if oldKey == newKey then
			continue
		elseif not newDefault then
			pushChange(
				changes,
				exportKind,
				ChangeKind.Removed,
				Severity.Breaking,
				genericPath,
				"Removed default",
				oldDefault,
				nil
			)
		elseif not oldDefault then
			pushChange(
				changes,
				exportKind,
				ChangeKind.Added,
				Severity.Additive,
				genericPath,
				"Added default",
				nil,
				newDefault
			)
		else
			pushChange(
				changes,
				exportKind,
				ChangeKind.Modified,
				Severity.Breaking,
				genericPath,
				"Changed default",
				oldDefault,
				newDefault
			)
		end
	end

	for index = #beforeList + 1, #afterList do
		local added = afterList[index]
		local severity = if added.default then Severity.Additive else Severity.Breaking
		local message = if added.default
			then `Added defaulted generic parameter "{added.displayName or added.name}"`
			else `Added required generic parameter "{added.displayName or added.name}"`
		pushChange(
			changes,
			exportKind,
			ChangeKind.Added,
			severity,
			`{path}<{added.displayName or added.name}>`,
			message,
			nil,
			nil
		)
	end
end

local function classifyAccessChange(
	beforeAccess: string?,
	afterAccess: string?,
	variance: types.Variance
): types.Severity
	if variance == Variance.Contravariant then
		return if beforeAccess == nil and afterAccess ~= nil then Severity.NonBreaking else Severity.Breaking
	end
	return if afterAccess == nil then Severity.NonBreaking else Severity.Breaking
end

local function diffTables(
	before: types.TypeExpr,
	after: types.TypeExpr,
	variance: types.Variance,
	exportKind: types.ExportKind,
	path: string,
	changes: { types.ApiChange }
)
	local beforeProps = before.properties or {}
	local afterProps = after.properties or {}

	for _, key in getSortedKeys(beforeProps) do
		local oldProp: types.TableProperty = beforeProps[key]
		local newProp: types.TableProperty? = afterProps[key]
		local propPath = `{path}.{key}`
		if not newProp then
			pushChange(
				changes,
				exportKind,
				ChangeKind.Removed,
				Severity.Breaking,
				propPath,
				`Removed property "{key}"`,
				formatType(oldProp.type),
				nil
			)
		else
			if oldProp.access ~= newProp.access then
				local severity = classifyAccessChange(oldProp.access, newProp.access, variance)
				pushChange(
					changes,
					exportKind,
					ChangeKind.Modified,
					severity,
					propPath,
					`Changed property access from "{oldProp.access or "read/write"}" to "{newProp.access or "read/write"}"`,
					formatType(oldProp.type),
					formatType(newProp.type)
				)
			end
			diffTypeExprs(oldProp.type, newProp.type, variance, exportKind, propPath, changes)
		end
	end

	for _, key in getSortedKeys(afterProps) do
		if not beforeProps[key] then
			local newProp = afterProps[key]
			local propPath = `{path}.{key}`
			local isOptional = isOptionalExpr(newProp.type)
			local severity = if isOptional or variance == Variance.Covariant
				then Severity.Additive
				else Severity.Breaking
			local message = if isOptional then `Added optional property "{key}"` else `Added required property "{key}"`
			pushChange(
				changes,
				exportKind,
				ChangeKind.Added,
				severity,
				propPath,
				message,
				nil,
				formatType(newProp.type)
			)
		end
	end

	if before.indexer and not after.indexer then
		pushChange(
			changes,
			exportKind,
			ChangeKind.Removed,
			Severity.Breaking,
			`{path}[]`,
			"Removed table indexer",
			`[{formatType(before.indexer.key)}]: {formatType(before.indexer.value)}`,
			nil
		)
	elseif not before.indexer and after.indexer then
		local severity = if variance == Variance.Contravariant then Severity.Additive else Severity.Breaking
		pushChange(
			changes,
			exportKind,
			ChangeKind.Added,
			severity,
			`{path}[]`,
			"Added table indexer",
			nil,
			`[{formatType(after.indexer.key)}]: {formatType(after.indexer.value)}`
		)
	elseif before.indexer and after.indexer then
		if before.indexer.access ~= after.indexer.access then
			local severity = classifyAccessChange(before.indexer.access, after.indexer.access, variance)
			pushChange(
				changes,
				exportKind,
				ChangeKind.Modified,
				severity,
				`{path}[]`,
				`Changed indexer access from "{before.indexer.access or "read/write"}" to "{after.indexer.access or "read/write"}"`,
				formatType(before),
				formatType(after)
			)
		end
		diffTypeExprs(before.indexer.key, after.indexer.key, Variance.Invariant, exportKind, `{path}[key]`, changes)
		diffTypeExprs(before.indexer.value, after.indexer.value, variance, exportKind, `{path}[]`, changes)
	end
end

-- The part of a pack that takes any number of values, such as `...string` or a
-- generic pack like `T...`. In a pack that starts with values in fixed
-- positions, such as `(string, ...number)`, this part comes last.
local function getPackTail(pack: types.TypePackExpr?): types.TypePackExpr?
	if pack and pack.tag == TypePackTag.Explicit then
		return pack.tail
	end
	return pack
end

local function formatPackTail(pack: types.TypePackExpr, isKey: boolean?): string
	if pack.tag == TypePackTag.Variadic then
		local format = if isKey then formatTypeKey else formatType
		return `...{if pack.type then format(pack.type) else "unknown"}`
	end
	local name = if isKey then pack.name else pack.displayName or pack.name
	return `{name or "T"}...`
end

local function diffPackTails(
	beforeTail: types.TypePackExpr?,
	afterTail: types.TypePackExpr?,
	variance: types.Variance,
	exportKind: types.ExportKind,
	path: string,
	changes: { types.ApiChange }
)
	if not beforeTail and not afterTail then
		return
	elseif not beforeTail and afterTail then
		pushChange(
			changes,
			exportKind,
			ChangeKind.Added,
			Severity.Additive,
			path,
			"Added variadic values",
			nil,
			formatPackTail(afterTail)
		)
	elseif beforeTail and not afterTail then
		pushChange(
			changes,
			exportKind,
			ChangeKind.Removed,
			Severity.Breaking,
			path,
			"Removed variadic values",
			formatPackTail(beforeTail),
			nil
		)
	elseif beforeTail and afterTail then
		local isBothVariadic = beforeTail.tag == TypePackTag.Variadic and afterTail.tag == TypePackTag.Variadic
		if isBothVariadic and beforeTail.type and afterTail.type then
			diffTypeExprs(beforeTail.type, afterTail.type, variance, exportKind, path, changes)
		elseif formatPackTail(beforeTail, true) ~= formatPackTail(afterTail, true) then
			pushChange(
				changes,
				exportKind,
				ChangeKind.Modified,
				Severity.Breaking,
				path,
				"Changed variadic values",
				formatPackTail(beforeTail),
				formatPackTail(afterTail)
			)
		end
	end
end

local function diffReturnPacks(
	beforePack: types.TypePackExpr?,
	afterPack: types.TypePackExpr?,
	variance: types.Variance,
	exportKind: types.ExportKind,
	path: string,
	changes: { types.ApiChange }
)
	local beforeTypes = if beforePack
			and beforePack.tag == TypePackTag.Explicit
			and beforePack.types
		then beforePack.types
		else {}
	local afterTypes = if afterPack
			and afterPack.tag == TypePackTag.Explicit
			and afterPack.types
		then afterPack.types
		else {}

	local beforeTail = getPackTail(beforePack)
	local afterTail = getPackTail(afterPack)

	if #afterTypes < #beforeTypes then
		if variance == Variance.Contravariant and afterTail then
			local countBefore = #changes
			for index = #afterTypes + 1, #beforeTypes do
				if afterTail.tag == TypePackTag.Variadic and afterTail.type then
					diffTypeExprs(beforeTypes[index], afterTail.type, variance, exportKind, `{path}()#{index}`, changes)
				else
					pushChange(
						changes,
						exportKind,
						ChangeKind.Removed,
						Severity.Breaking,
						`{path}()#{index}`,
						`Removed fixed return value #{index} into {formatPackTail(afterTail)}`,
						formatType(beforeTypes[index]),
						formatPackTail(afterTail)
					)
				end
			end
			if #changes == countBefore then
				pushChange(
					changes,
					exportKind,
					ChangeKind.Removed,
					Severity.NonBreaking,
					`{path}()`,
					`Return value count decreased from {#beforeTypes} to {#afterTypes}`,
					nil,
					nil
				)
			end
		else
			local severity = if variance == Variance.Contravariant then Severity.NonBreaking else Severity.Breaking
			pushChange(
				changes,
				exportKind,
				ChangeKind.Removed,
				severity,
				`{path}()`,
				`Return value count decreased from {#beforeTypes} to {#afterTypes}`,
				nil,
				nil
			)
		end
	end

	local sharedCount = math.min(#beforeTypes, #afterTypes)
	for index = 1, sharedCount do
		local retPath = if sharedCount == 1 then `{path}()` else `{path}()#{index}`
		diffTypeExprs(beforeTypes[index], afterTypes[index], variance, exportKind, retPath, changes)
	end

	for index = #beforeTypes + 1, #afterTypes do
		local addedType = afterTypes[index]
		local severity = if variance == Variance.Contravariant and not isOptionalExpr(addedType)
			then Severity.Breaking
			else Severity.Additive
		pushChange(
			changes,
			exportKind,
			ChangeKind.Added,
			severity,
			`{path}()#{index}`,
			`Added return value #{index}`,
			nil,
			formatType(addedType)
		)
	end

	diffPackTails(beforeTail, afterTail, variance, exportKind, `{path}()...`, changes)
end

local function diffFunctions(
	before: types.TypeExpr,
	after: types.TypeExpr,
	variance: types.Variance,
	exportKind: types.ExportKind,
	path: string,
	changes: { types.ApiChange }
)
	diffGenerics(before.generics, after.generics, exportKind, path, changes)

	local paramVariance = if variance == Variance.Contravariant then Variance.Covariant else Variance.Contravariant
	local returnVariance = if variance == Variance.Contravariant then Variance.Contravariant else Variance.Covariant

	local beforeParams = before.params or {}
	local afterParams = after.params or {}
	local sharedCount = math.min(#beforeParams, #afterParams)

	for index = 1, sharedCount do
		local oldParam = beforeParams[index]
		local newParam = afterParams[index]
		local label = newParam.name or oldParam.name or `arg{index}`
		diffTypeExprs(oldParam.type, newParam.type, paramVariance, exportKind, `{path}({label})`, changes)
	end

	for index = #beforeParams + 1, #afterParams do
		local added = afterParams[index]
		local label = added.name or `arg{index}`
		local isOptional = isOptionalExpr(added.type)
		local severity = if isOptional then Severity.Additive else Severity.Breaking
		local message = if isOptional
			then `Added optional parameter "{label}"`
			else `Added required parameter "{label}"`
		pushChange(
			changes,
			exportKind,
			ChangeKind.Added,
			severity,
			`{path}({label})`,
			message,
			nil,
			formatType(added.type)
		)
	end

	for index = #afterParams + 1, #beforeParams do
		local removed = beforeParams[index]
		local label = removed.name or `arg{index}`
		pushChange(
			changes,
			exportKind,
			ChangeKind.Removed,
			Severity.Breaking,
			`{path}({label})`,
			`Removed parameter "{label}"`,
			formatType(removed.type),
			nil
		)
	end

	diffPackTails(before.vararg, after.vararg, paramVariance, exportKind, `{path}(...)`, changes)
	diffReturnPacks(before.returns, after.returns, returnVariance, exportKind, path, changes)
end

local function diffUnions(
	before: types.TypeExpr,
	after: types.TypeExpr,
	variance: types.Variance,
	exportKind: types.ExportKind,
	path: string,
	changes: { types.ApiChange }
): boolean
	local beforeSet = getUnionMemberSet(before)
	local afterSet = getUnionMemberSet(after)

	local added: { string } = {}
	local removed: { string } = {}
	local shared = 0

	for key, member in afterSet do
		if beforeSet[key] then
			shared += 1
		else
			table.insert(added, formatType(member))
		end
	end
	for key, member in beforeSet do
		if not afterSet[key] then
			table.insert(removed, formatType(member))
		end
	end

	-- Members can come out in another order, such as after an alias's generic
	-- parameters are filled in. The same members in any order are the same union.
	if #added == 0 and #removed == 0 then
		return true
	end

	if shared == 0 then
		return false
	end

	table.sort(added)
	table.sort(removed)

	local beforeSig = formatType(before)
	local afterSig = formatType(after)

	if #removed > 0 and #added == 0 then
		local severity = if variance == Variance.Covariant then Severity.NonBreaking else Severity.Breaking
		local message = if variance == Variance.Covariant
			then `Narrowed union by removing {table.concat(removed, ", ")}`
			else `Removed union member(s): {table.concat(removed, ", ")}`
		pushChange(changes, exportKind, ChangeKind.Modified, severity, path, message, beforeSig, afterSig)
		return true
	elseif #added > 0 and #removed == 0 then
		local severity = if variance == Variance.Covariant then Severity.Breaking else Severity.Additive
		local message = if variance == Variance.Covariant
			then `Widened return union with {table.concat(added, ", ")}`
			else `Added union member(s): {table.concat(added, ", ")}`
		pushChange(changes, exportKind, ChangeKind.Modified, severity, path, message, beforeSig, afterSig)
		return true
	end

	pushChange(
		changes,
		exportKind,
		ChangeKind.Modified,
		Severity.Breaking,
		path,
		`Changed union members (removed {table.concat(removed, ", ")}; added {table.concat(added, ", ")})`,
		beforeSig,
		afterSig
	)
	return true
end

diffTypeExprs = function(
	before: types.TypeExpr,
	after: types.TypeExpr,
	variance: types.Variance,
	exportKind: types.ExportKind,
	path: string,
	changes: { types.ApiChange }
)
	if formatTypeKey(before) == formatTypeKey(after) then
		return
	end
	local beforeSig = formatType(before)
	local afterSig = formatType(after)

	local wasOptional = isOptionalExpr(before)
	local isOptional = isOptionalExpr(after)
	if wasOptional ~= isOptional then
		local beforeInner = unwrapOptional(before)
		local afterInner = unwrapOptional(after)
		if formatTypeKey(beforeInner) == formatTypeKey(afterInner) then
			if wasOptional and not isOptional then
				local severity = if variance == Variance.Covariant then Severity.NonBreaking else Severity.Breaking
				local message = if variance == Variance.Covariant
					then "Narrowed return from optional to non-optional"
					else "Changed from optional to required"
				pushChange(changes, exportKind, ChangeKind.Modified, severity, path, message, beforeSig, afterSig)
			else
				local severity = if variance == Variance.Contravariant then Severity.Additive else Severity.Breaking
				local message = if variance == Variance.Contravariant
					then "Made parameter optional"
					else "Changed from required to optional"
				pushChange(changes, exportKind, ChangeKind.Modified, severity, path, message, beforeSig, afterSig)
			end
			return
		end
		pushChange(
			changes,
			exportKind,
			ChangeKind.Modified,
			Severity.Breaking,
			path,
			"Changed optionality and type",
			beforeSig,
			afterSig
		)
		return
	end

	if wasOptional and isOptional then
		diffTypeExprs(unwrapOptional(before), unwrapOptional(after), variance, exportKind, path, changes)
		return
	end

	if before.tag == TypeTag.Table and after.tag == TypeTag.Table then
		diffTables(before, after, variance, exportKind, path, changes)
		return
	end

	if before.tag == TypeTag.Function and after.tag == TypeTag.Function then
		diffFunctions(before, after, variance, exportKind, path, changes)
		return
	end

	if before.tag == TypeTag.Array and after.tag == TypeTag.Array and before.inner and after.inner then
		if before.access ~= after.access then
			local severity = classifyAccessChange(before.access, after.access, variance)
			pushChange(
				changes,
				exportKind,
				ChangeKind.Modified,
				severity,
				path,
				`Changed array access from "{before.access or "read/write"}" to "{after.access or "read/write"}"`,
				beforeSig,
				afterSig
			)
		end
		diffTypeExprs(before.inner, after.inner, variance, exportKind, `{path}[]`, changes)
		return
	end

	if before.tag == TypeTag.Union or after.tag == TypeTag.Union then
		if diffUnions(before, after, variance, exportKind, path, changes) then
			return
		end
	end

	if before.tag == TypeTag.Reference and after.tag == TypeTag.Reference then
		if before.name == "unknown" and after.name ~= "unknown" then
			local severity = if variance == Variance.Covariant then Severity.NonBreaking else Severity.Breaking
			pushChange(
				changes,
				exportKind,
				ChangeKind.Modified,
				severity,
				path,
				"Narrowed from unknown",
				beforeSig,
				afterSig
			)
			return
		elseif before.name ~= "unknown" and after.name == "unknown" then
			local severity = if variance == Variance.Contravariant then Severity.Additive else Severity.Breaking
			pushChange(
				changes,
				exportKind,
				ChangeKind.Modified,
				severity,
				path,
				"Widened to unknown",
				beforeSig,
				afterSig
			)
			return
		end
	end

	pushChange(changes, exportKind, ChangeKind.Modified, Severity.Breaking, path, "Changed type", beforeSig, afterSig)
end

return table.freeze({
	diffTypeExprs = diffTypeExprs,
	diffGenerics = diffGenerics,
})
