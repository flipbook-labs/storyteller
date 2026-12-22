local ControlType = require("@root/controls/enums/ControlType")

export type ControlType = ControlType.ControlType

-- Runtime validation for this type lives in src/controls/validation/storyControlValueTypes.luau.
-- Update it when changing this type.
export type StoryControlValue = boolean | number | string | Color3 | DateTime | EnumItem | Instance

type TostringFn<T = StoryControlValue> = (value: T) -> string
type SortFn<T = StoryControlValue> = (a: T, b: T) -> boolean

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

export type BooleanControl = BaseControl<boolean>
export type StringControl = BaseControl<string>
export type NumberControl = BaseNumberControl
export type SliderControl = BaseNumberControl
export type ColorControl = BaseControl<Color3>
export type ColourControl = ColorControl
export type DateControl = BaseControl<DateTime>
export type ObjectControl = BaseControl<Instance>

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
	type: ControlType,
	items: { T },
	default: T?,
	tostring: TostringFn<T>?,
	sort: SortFn<T>?,
}

export type RadioOptions<T = StoryControlValue> = SelectOneOptions<T>
export type RadioControl<T = DefaultListControlItem> = {
	type: ControlType,
	items: { T },
	default: T?,
	tostring: TostringFn<T>?,
	sort: SortFn<T>?,
}

export type MultiSelectOptions<T = StoryControlValue> = SelectManyOptions<T>
export type MultiSelectControl<T = DefaultListControlItem> = {
	type: ControlType,
	items: { T },
	default: { T }?,
	tostring: TostringFn<T>?,
	sort: SortFn<T>?,
}

export type CheckOptions<T = StoryControlValue> = SelectManyOptions<T>
export type CheckControl<T = DefaultListControlItem> = {
	type: ControlType,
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
