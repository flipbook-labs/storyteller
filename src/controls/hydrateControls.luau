local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local toStoryControl = require("@root/controls/parsing/toStoryControl")
local toStoryControlValue = require("@root/controls/parsing/toStoryControlValue")
local transformControlValue = require("@root/controls/parsing/transformControlValue")
local validateInputStoryControlValue = require("@root/controls/validation/validateInputStoryControlValue")
local validateListControlHasControlValue = require("@root/controls/parsing/validateListControlHasControlValue")
local validateStoryControl = require("@root/controls/validation/validateStoryControl")

type StoryControlsSchema = ControlTypes.StoryControlsSchema
type StoryControls = ControlTypes.StoryControls
type StoryControl = ControlTypes.StoryControl
type ListBasedControlSchema = ControlTypes.ListBasedStoryControl
type StoryControlValue = ControlTypes.StoryControlValue
type InputStoryControlValue = ControlTypes.InputStoryControlValue

--[[
	As a principle:
	1. Throw when there's an issue with the schema
	2. Constrain when there's an issue with a control

	For example, if a Number control's schema defined the default value as out
	of range then that should cause an error. But if a user supplies a value out
	of range, we constrain the value that gets passed off to the story to make
	sure its within the range.
]]

local function hydrateControls(schema: StoryControlsSchema, controls: StoryControls): StoryControls
	local hydrated: StoryControls = {}

	for controlName, controlSchemaOrValue in schema do
		local controlSchema = toStoryControl(controlSchemaOrValue)

		if controlSchema then
			local schemaError = validateStoryControl(controlSchema, controlName)
			if schemaError then
				error(`Invalid controls schema: {schemaError}`, 0)
			end

			local controlValue = controls[controlName]

			if
				controlSchema.type == ControlType.Check
				or controlSchema.type == ControlType.MultiSelect
				or controlSchema.type == ControlType.Radio
				or controlSchema.type == ControlType.Select
			then
				validateListControlHasControlValue(controlSchema :: ListBasedControlSchema, controlValue)
			end

			local transformed = transformControlValue(controlSchema, controlValue)

			if transformed ~= nil then
				local valueError = validateInputStoryControlValue(transformed)
				if valueError then
					error(`Invalid value for control "{controlName}": {valueError}`, 0)
				end
				hydrated[controlName] = transformed
			end
		else
			local controlValue: InputStoryControlValue?

			if controls[controlName] ~= nil then
				controlValue = controls[controlName]
			else
				controlValue = toStoryControlValue(controlSchemaOrValue)
			end

			if controlValue ~= nil then
				hydrated[controlName] = controlValue
			end
		end
	end

	return hydrated
end

return hydrateControls
