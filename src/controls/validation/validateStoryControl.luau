local validateControlTable = require("@root/controls/validation/validateControlTable")

local function validateStoryControl(entry: unknown, controlName: string?): string?
	local label = if controlName then `control "{controlName}"` else "control"

	if typeof(entry) ~= "table" then
		return `{label} must be a control table, got {typeof(entry)}`
	end

	return validateControlTable(entry :: { [unknown]: unknown }, label)
end

return validateStoryControl
