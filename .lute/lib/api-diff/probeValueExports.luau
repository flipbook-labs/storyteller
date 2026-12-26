local enums = require("./enums")
local formatType = require("./formatType")
local isUnresolvableType = require("./isUnresolvableType")
local types = require("./types")

local ExportKind = enums.ExportKind

type BatchAnnotator = (names: { string }) -> { [string]: types.TypeExpr }?

--[[
	When a single cyclic export causes `luau-lsp analyze --annotate` to fail
	without printing any output, binary splitting isolates only the failing
	exports while resolving the remaining exports in batched calls.
]]
local function probeValueExports(
	names: { string },
	annotateBatch: BatchAnnotator
): ({ [string]: types.ValueExport }, { types.ApiWarning })
	local exports: { [string]: types.ValueExport } = {}
	local warnings: { types.ApiWarning } = {}

	local function visit(batch: { string })
		if #batch == 0 then
			return
		end

		local resolved = annotateBatch(batch)
		if resolved then
			for _, name in batch do
				local resolvedType = resolved[name]
				if not resolvedType then
					table.insert(warnings, {
						exportKind = ExportKind.Value,
						exportName = name,
						message = `Skipped value export "{name}" because luau-lsp did not print a resolved type`,
					})
				elseif isUnresolvableType(resolvedType) then
					table.insert(warnings, {
						exportKind = ExportKind.Value,
						exportName = name,
						message = `Skipped value export "{name}" because luau-lsp resolved it to "{formatType(
							resolvedType
						)}"`,
					})
				else
					exports[name] = {
						name = name,
						type = resolvedType,
						signature = formatType(resolvedType),
					}
				end
			end
			return
		end

		if #batch == 1 then
			local name = batch[1]
			table.insert(warnings, {
				exportKind = ExportKind.Value,
				exportName = name,
				message = `Skipped value export "{name}" because luau-lsp --annotate failed to print its type`,
			})
			return
		end

		local mid = math.floor(#batch / 2)
		local left: { string } = {}
		local right: { string } = {}
		for index, name in batch do
			if index <= mid then
				table.insert(left, name)
			else
				table.insert(right, name)
			end
		end

		visit(left)
		visit(right)
	end

	visit(names)

	return exports, warnings
end

return probeValueExports
