local enums = require("./enums")
local types = require("./types")

local TypeTag = enums.TypeTag

--[[
	luau-lsp prints `any`, `Unifiable<...>`, or `*error-type*` for a type it
	couldn't work out. A diff over those would report changes that are really
	luau-lsp failing on one side, so callers leave them out of the surface.
]]
local function isUnresolvableType(expr: types.TypeExpr): boolean
	if expr.tag ~= TypeTag.Reference then
		return false
	end
	return expr.name == "Unifiable" or expr.name == "any" or expr.name == "*error-type*"
end

return isUnresolvableType
