local canAccess = require("@root/roblox-internal/canAccess")
local constants = require("@root/constants")

local function isStorybookModule(instance: Instance): boolean
	return canAccess(instance)
		and instance:IsA("ModuleScript")
		and instance.Name:match(constants.STORYBOOK_NAME_PATTERN) ~= nil
end

return isStorybookModule
