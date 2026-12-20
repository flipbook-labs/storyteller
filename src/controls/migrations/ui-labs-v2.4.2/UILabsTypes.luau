local ControlTypes = require("@root/controls/ControlTypes")

type ControlType = "String" | "Number" | "Boolean" | "Color3" | "Object" | "RGBA" | "Choose" | "EnumList" | "Slider"

type BaseControl<T> = {
	ControlValue: T,
	EntryType: "Control",
}

export type NumberControl = BaseControl<number> & {
	Type: "Number",
	Min: number?,
	Max: number?,
	Step: number?,
	Dragger: boolean,
	Sensibility: number,
}

type StringFilterFn = (input: string, oldInput: string) -> string

export type StringControl = BaseControl<string> & {
	Type: "String",
	Filters: { StringFilterFn }?,
}

export type BooleanControl = BaseControl<boolean> & {
	Type: "Boolean",
}

export type Color3Control = BaseControl<Color3> & {
	Type: "Color3",
}

export type RGBAControl = BaseControl<{ Color: Color3, Transparency: number }> & {
	Type: "RGBA",
}

export type ObjectControl = BaseControl<Instance?> & {
	Type: "Object",
}

export type SliderControl = BaseControl<number> & {
	Type: "Slider",
	Max: number,
	Min: number,
	Step: number?,
}

export type ChooseControl<T> = BaseControl<T> & {
	Type: "Choose",
	List: { T },
	DefIndex: number,
}

export type EnumListControl<T> = BaseControl<T> & {
	Type: "EnumList",
	EntryType: "Control",
	List: { [string]: unknown },
	DefIndex: string,
}

export type Control =
	StringControl
	| NumberControl
	| BooleanControl
	| Color3Control
	| ObjectControl
	| RGBAControl
	| SliderControl
	| ChooseControl<unknown>
	| EnumListControl<unknown>

export type ControlGroup = {
	EntryType: "ControlGroup" | string,
	Controls: { [string]: Control },
}

export type StoryControlsSchema = {
	[string]: Control | ControlGroup | ControlTypes.StoryControlValue,
}

return nil
