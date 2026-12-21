local enums = require("./enums")
local formatType = require("./formatType")
local isUnresolvableType = require("./isUnresolvableType")
local parseAnnotatedLocals = require("./parseAnnotatedLocals")
local types = require("./types")

local ExportKind = enums.ExportKind
local TypeTag = enums.TypeTag

local function parseAnnotatedExports(
	annotatedSource: string,
	bindingName: string
): ({ [string]: types.ValueExport }, { types.ApiWarning })
	local exports: { [string]: types.ValueExport } = {}
	local warnings: { types.ApiWarning } = {}

	local rootType = parseAnnotatedLocals(annotatedSource)[bindingName]
	if not rootType then
		table.insert(warnings, {
			exportKind = ExportKind.Value,
			message = `Could not find a resolved type for "{bindingName}" in luau-lsp output`,
		})
		return exports, warnings
	end

	if rootType.tag ~= TypeTag.Table or not rootType.properties then
		table.insert(warnings, {
			exportKind = ExportKind.Value,
			message = `Entry module return type "{formatType(rootType)}" is not a resolvable export table`,
		})
		return exports, warnings
	end

	for name, prop in rootType.properties do
		if isUnresolvableType(prop.type) then
			table.insert(warnings, {
				exportKind = ExportKind.Value,
				exportName = name,
				message = `Skipped value export "{name}" because luau-lsp resolved it to "{formatType(prop.type)}"`,
			})
		else
			exports[name] = {
				name = name,
				type = prop.type,
				signature = formatType(prop.type),
			}
		end
	end

	return exports, warnings
end

return parseAnnotatedExports
