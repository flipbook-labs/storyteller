local createTypeFormatter = require("./createTypeFormatter")

--[[
	Writes a type for comparing it with another, not for reading. After
	`canonicalizeGenerics`, a generic parameter is written by its position, so
	`<T>(value: T) -> T` and `<U>(value: U) -> U` come out the same.
]]
return createTypeFormatter(true)
