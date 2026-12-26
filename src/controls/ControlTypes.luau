local ControlType = require("@root/controls/enums/ControlType")

export type ControlType = ControlType.ControlType

-- Runtime validation for this type lives in src/controls/validation/storyControlValueTypes.luau.
-- Update it when changing this type.
export type StoryControlValue = boolean | number | string | Color3 | DateTime | EnumItem | Instance

type TostringFn<T = StoryControlValue> = (value: T) -> string
type SortFn<T = StoryControlValue> = (a: T, b: T) -> boolean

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

type SelectOneOptions<T = StoryControlValue> = {
	default: T?,
	tostring: TostringFn<T>?,
	sort: SortFn<T>?,
}

type SelectManyOptions<T = StoryControlValue> = {
	default: { T }?,
	tostring: TostringFn<T>?,
	sort: SortFn<T>?,
}

export type BooleanControl = BaseControl<"Boolean", boolean>
export type StringControl = BaseControl<"String", string>
export type NumberControl = BaseNumberControl<"Number">
export type SliderControl = BaseNumberControl<"Slider">
export type ColorControl = BaseControl<"Color", Color3>
export type ColourControl = ColorControl
export type DateControl = BaseControl<"Date", DateTime>
export type ObjectControl = BaseControl<"Object", Instance>

--[[
	List controls carry invariant `items: { T }` tables and contravariant
	`tostring`/`sort` callbacks, so Luau rejects `SelectControl<string>` where
	`SelectControl<StoryControlValue>` is expected. Defaulting `T` to `any` lets
	unparameterized `SelectControl`, `RadioControl`, `MultiSelectControl`,
	`CheckControl`, and `StoryControl` accept any typed list control without
	casts while `createSelectControl({ "A", "B" })` still infers `SelectControl<string>`.
]]
-- lute-lint-ignore(no_any)
export type DefaultListControlItem = any

export type SelectOptions<T = StoryControlValue> = SelectOneOptions<T>
export type SelectControl<T = DefaultListControlItem> = {
	type: "Select",
	items: { T },
	default: T?,
	tostring: TostringFn<T>?,
	sort: SortFn<T>?,
}

export type RadioOptions<T = StoryControlValue> = SelectOneOptions<T>
export type RadioControl<T = DefaultListControlItem> = {
	type: "Radio",
	items: { T },
	default: T?,
	tostring: TostringFn<T>?,
	sort: SortFn<T>?,
}

export type MultiSelectOptions<T = StoryControlValue> = SelectManyOptions<T>
export type MultiSelectControl<T = DefaultListControlItem> = {
	type: "MultiSelect",
	items: { T },
	default: { T }?,
	tostring: TostringFn<T>?,
	sort: SortFn<T>?,
}

export type CheckOptions<T = StoryControlValue> = SelectManyOptions<T>
export type CheckControl<T = DefaultListControlItem> = {
	type: "Check",
	items: { T },
	default: { T }?,
	tostring: TostringFn<T>?,
	sort: SortFn<T>?,
}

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
