local Sift = require("@pkg/Sift")

local ControlType = require("@root/controls/enums/ControlType")
local ControlTypes = require("@root/controls/ControlTypes")
local UILabsTypes = require("@root/controls/migrations/ui-labs-v2.4.2/UILabsTypes")

type UILabsControl = UILabsTypes.Control

type StoryControl = ControlTypes.StoryControl
type StoryControlValue = ControlTypes.StoryControlValue
type StringControl = ControlTypes.StringControl
type NumberControl = ControlTypes.NumberControl
type BooleanControl = ControlTypes.BooleanControl
type SelectControl = ControlTypes.SelectControl
type SliderControl = ControlTypes.SliderControl
type ColorControl = ControlTypes.ColorControl
type ObjectControl = ControlTypes.ObjectControl

local function migrateUILabsControl(control: UILabsControl): StoryControl?
	if control.Type == "String" then
		local migrated: StringControl = {
			type = ControlType.String,
			default = control.ControlValue,
		}
		return migrated
	elseif control.Type == "Number" then
		local migrated: NumberControl = {
			type = ControlType.Number,
			default = control.ControlValue,
			range = if control.Min and control.Max then NumberRange.new(control.Min, control.Max) else nil,
			step = control.Step,
		}
		return migrated
	elseif control.Type == "Boolean" then
		local migrated: BooleanControl = {
			type = ControlType.Boolean,
			default = control.ControlValue,
		}
		return migrated
	elseif control.Type == "Choose" then
		local migrated: SelectControl = {
			type = ControlType.Select,
			items = control.List :: { StoryControlValue },
			default = control.List[control.DefIndex] :: StoryControlValue,
		}
		return migrated
	elseif control.Type == "EnumList" then
		local items: { StoryControlValue } = {}
		for _, key in Sift.List.sort(Sift.Dictionary.keys(control.List)) do
			table.insert(items, key)
		end

		local migrated: SelectControl = {
			type = ControlType.Select,
			items = items,
			default = control.DefIndex,
		}
		return migrated
	elseif control.Type == "Slider" then
		local migrated: SliderControl = {
			type = ControlType.Slider,
			default = control.ControlValue,
			range = NumberRange.new(control.Min, control.Max),
			step = control.Step,
		}
		return migrated
	elseif control.Type == "Color3" then
		local migrated: ColorControl = {
			type = ControlType.Color,
			default = control.ControlValue,
		}
		return migrated
	elseif control.Type == "RGBA" then
		local migrated: ColorControl = {
			type = ControlType.Color,
			default = control.ControlValue.Color,
		}
		return migrated
	elseif control.Type == "Object" then
		local migrated: ObjectControl = {
			type = ControlType.Object,
			default = control.ControlValue,
		}
		return migrated
	end
	return nil
end

return migrateUILabsControl
