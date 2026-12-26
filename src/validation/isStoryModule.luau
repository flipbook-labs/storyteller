local canAccess = require("@root/roblox-internal/canAccess")
local constants = require("@root/constants")

local function isStoryModule(instance: Instance): boolean
	return canAccess(instance)
		and instance:IsA("ModuleScript")
		and instance.Name:match(constants.STORY_NAME_PATTERN) ~= nil
end

return isStoryModule
