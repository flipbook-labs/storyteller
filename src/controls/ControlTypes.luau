local ControlType = require("@root/controls/enums/ControlType")

export type ControlType = ControlType.ControlType

-- Keep controls/validation/controlValidators.luau in sync when adding or changing control types.
export type StoryControlValue = boolean | number | string | Color3 | DateTime | EnumItem | Instance

type TostringFn = (value: StoryControlValue) -> string
type SortFn = (a: StoryControlValue, b: StoryControlValue) -> boolean

type BaseControl<T> = {
	type: ControlType,
	default: T?,
}

type BaseNumberControl = {
	type: ControlType,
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

export type BooleanControl = BaseControl<boolean>
export type StringControl = BaseControl<string>
export type NumberControl = BaseNumberControl
export type SliderControl = BaseNumberControl
export type ColorControl = BaseControl<Color3>
export type ColourControl = ColorControl
export type DateControl = BaseControl<DateTime>
export type ObjectControl = BaseControl<Instance>

export type SelectOptions = SelectOneOptions
export type SelectControl = {
	type: ControlType,
	items: { StoryControlValue },
} & SelectOneOptions

export type RadioOptions = SelectOneOptions
export type RadioControl = {
	type: ControlType,
	items: { StoryControlValue },
} & SelectOneOptions

export type MultiSelectOptions = SelectManyOptions
export type MultiSelectControl = {
	type: ControlType,
	items: { StoryControlValue },
} & SelectManyOptions

export type CheckOptions = SelectManyOptions
export type CheckControl = {
	type: ControlType,
	items: { StoryControlValue },
} & SelectManyOptions

export type PrimitiveStoryControl = StringControl | BooleanControl | NumberControl
export type ListBasedStoryControl = SelectControl | MultiSelectControl | CheckControl | RadioControl
export type AdvancedStoryControl = SliderControl | ListBasedStoryControl
export type RobloxStoryControl = ColorControl | DateControl | ObjectControl
export type NumberBasedStoryControl = NumberControl | SliderControl

export type StoryControl = PrimitiveStoryControl | AdvancedStoryControl | RobloxStoryControl

export type StoryControlsSchema = {
	[string]: StoryControl | StoryControlValue,
}

export type InputStoryControlValue = StoryControlValue | { StoryControlValue }

export type StoryControls = {
	[string]: InputStoryControlValue,
}

return nil
