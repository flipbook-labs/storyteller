local createTypeFormatter = require("./createTypeFormatter")

-- Writes a type as Luau, with generic parameters under the names the source gives
-- them. See `formatTypeKey` for comparing types.
return createTypeFormatter(false)
