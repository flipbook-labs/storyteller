local ControlTypes = require("@root/controls/ControlTypes")
local UILabsTypes = require("@root/controls/migrations/ui-labs-v2.4.2/UILabsTypes")
local migrateUILabsControl = require("@root/controls/migrations/ui-labs-v2.4.2/migrateUILabsControl")
local migrateUILabsControlGroup = require("@root/controls/migrations/ui-labs-v2.4.2/migrateUILabsControlGroup")
local toStoryControlValue = require("@root/controls/parsing/toStoryControlValue")

type UILabsControl = UILabsTypes.Control
type UILabsControlGroup = UILabsTypes.ControlGroup
type UILabsStoryControlsSchema = UILabsTypes.StoryControlsSchema
type StoryControlsSchema = ControlTypes.StoryControlsSchema

local function migrateUILabsControlsSchema(schema: UILabsStoryControlsSchema): StoryControlsSchema
	local newSchema: StoryControlsSchema = {}

	for key, value in schema do
		if typeof(value) == "table" then
			if value.EntryType == "Control" then
				local migrated = migrateUILabsControl(value :: UILabsControl)

				if migrated then
					newSchema[key] = migrated
				end
			elseif value.EntryType == "ControlGroup" then
				local migrated = migrateUILabsControlGroup(value :: UILabsControlGroup)

				if migrated then
					for groupKey, groupValue in migrated do
						newSchema[groupKey] = groupValue
					end
				end
			end
		else
			local controlValue = toStoryControlValue(value)

			if controlValue ~= nil then
				newSchema[key] = controlValue
			end
		end
	end

	return newSchema
end

return migrateUILabsControlsSchema
