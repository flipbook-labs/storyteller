local gt = require("@pkg/GreenTea")

local UILabsControl = gt.struct({
	EntryType = gt.literal("Control"),
	Type = gt.string(),
})

-- UI Labs converts plain primitives and Color3 values alongside explicit
-- `UILabs.*` controls in the same `controls` table.
local PlainControlValue = gt.union(gt.boolean(), gt.number(), gt.string(), gt.Color3())

local UILabsControlsDict = gt.dictionary(gt.string(), gt.union(UILabsControl, PlainControlValue))

local UILabsControlsSchema = gt.withCustom(UILabsControlsDict, function(input: typeof(UILabsControlsDict))
	for _, entry in input do
		if typeof(entry) == "table" and entry.EntryType == "Control" then
			return true, nil
		end
	end

	return false, "expected at least one UI Labs control"
end, "UILabsControlsSchema")

local function isUILabsControlsSchema(schema: unknown): (boolean, gt.Cause?)
	return gt.build(UILabsControlsSchema):matches(schema)
end

return isUILabsControlsSchema
