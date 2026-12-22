local ControlType = require("@root/controls/enums/ControlType")

export type ControlType = ControlType.ControlType

-- Runtime validation for this type lives in src/controls/validation/storyControlValueTypes.luau.
-- Update it when changing this type.
export type StoryControlValue = boolean | number | string | Color3 | DateTime | EnumItem | Instance

type TostringFn = (value: StoryControlValue) -> string
type SortFn = (a: StoryControlValue, b: StoryControlValue) -> boolean

type BaseControl<Type, Value> = {
	type: Type,
	default: Value?,
}

type BaseNumberControl<Type> = {
	type: Type,
	default: number?,
	step: number?,
	range: NumberRange?,
}

type SelectOneOptions = {
	default: StoryControlValue?,
	tostring: TostringFn?,
	sort: SortFn?,
}

type SelectManyOptions = {
	default: { StoryControlValue }?,
	tostring: TostringFn?,
	sort: SortFn?,
}

export type BooleanControl = BaseControl<"Boolean", boolean>
export type StringControl = BaseControl<"String", string>
export type NumberControl = BaseNumberControl<"Number">
export type SliderControl = BaseNumberControl<"Slider">
export type ColorControl = BaseControl<"Color", Color3>
export type ColourControl = ColorControl
export type DateControl = BaseControl<"Date", DateTime>
export type ObjectControl = BaseControl<"Object", Instance>

export type SelectOptions = SelectOneOptions
export type SelectControl = {
	type: "Select",
	items: { StoryControlValue },
} & SelectOneOptions

export type RadioOptions = SelectOneOptions
export type RadioControl = {
	type: "Radio",
	items: { StoryControlValue },
} & SelectOneOptions

export type MultiSelectOptions = SelectManyOptions
export type MultiSelectControl = {
	type: "MultiSelect",
	items: { StoryControlValue },
} & SelectManyOptions

export type CheckOptions = SelectManyOptions
export type CheckControl = {
	type: "Check",
	items: { StoryControlValue },
} & SelectManyOptions

export type PrimitiveStoryControl = StringControl | BooleanControl | NumberControl
export type ListBasedStoryControl = SelectControl | MultiSelectControl | CheckControl | RadioControl
export type AdvancedStoryControl = SliderControl | ListBasedStoryControl
export type RobloxStoryControl = ColorControl | DateControl | ObjectControl
export type NumberBasedStoryControl = NumberControl | SliderControl

-- Runtime validation for this type lives in src/controls/validation/controlValidators.luau,
-- keyed by src/controls/enums/ControlType.luau. Update both when adding or changing control types or options.
export type StoryControl = PrimitiveStoryControl | AdvancedStoryControl | RobloxStoryControl

-- Runtime validation for this type lives in src/controls/validation/validateControlsSchema.luau.
-- Update it when changing what entries a schema accepts.
export type StoryControlsSchema = {
	[string]: StoryControl | StoryControlValue,
}

-- Runtime validation for this type lives in src/controls/validation/validateInputStoryControlValue.luau.
-- Update it when changing this type.
export type InputStoryControlValue = StoryControlValue | { StoryControlValue }

export type StoryControls = {
	[string]: InputStoryControlValue,
}

return nil
