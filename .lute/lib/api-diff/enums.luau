local Severity = table.freeze({
	Breaking = "Breaking" :: "Breaking",
	Additive = "Additive" :: "Additive",
	NonBreaking = "NonBreaking" :: "NonBreaking",
})

local BumpKind = table.freeze({
	Major = "Major" :: "Major",
	Minor = "Minor" :: "Minor",
	Patch = "Patch" :: "Patch",
	None = "None" :: "None",
})

local ChangeKind = table.freeze({
	Added = "Added" :: "Added",
	Removed = "Removed" :: "Removed",
	Modified = "Modified" :: "Modified",
})

local ExportKind = table.freeze({
	Value = "Value" :: "Value",
	Type = "Type" :: "Type",
})

local TypeTag = table.freeze({
	Reference = "Reference" :: "Reference",
	Singleton = "Singleton" :: "Singleton",
	Optional = "Optional" :: "Optional",
	Union = "Union" :: "Union",
	Intersection = "Intersection" :: "Intersection",
	Array = "Array" :: "Array",
	Table = "Table" :: "Table",
	Function = "Function" :: "Function",
	Typeof = "Typeof" :: "Typeof",
})

local TypePackTag = table.freeze({
	Explicit = "Explicit" :: "Explicit",
	Variadic = "Variadic" :: "Variadic",
	Generic = "Generic" :: "Generic",
})

local Variance = table.freeze({
	Covariant = "Covariant" :: "Covariant",
	Contravariant = "Contravariant" :: "Contravariant",
	Invariant = "Invariant" :: "Invariant",
})

export type Severity = typeof(Severity.Breaking) | typeof(Severity.Additive) | typeof(Severity.NonBreaking)
export type BumpKind =
	| typeof(BumpKind.Major)
	| typeof(BumpKind.Minor)
	| typeof(BumpKind.Patch)
	| typeof(BumpKind.None)
export type ChangeKind = typeof(ChangeKind.Added) | typeof(ChangeKind.Removed) | typeof(ChangeKind.Modified)
export type ExportKind = typeof(ExportKind.Value) | typeof(ExportKind.Type)
export type TypeTag =
	| typeof(TypeTag.Reference)
	| typeof(TypeTag.Singleton)
	| typeof(TypeTag.Optional)
	| typeof(TypeTag.Union)
	| typeof(TypeTag.Intersection)
	| typeof(TypeTag.Array)
	| typeof(TypeTag.Table)
	| typeof(TypeTag.Function)
	| typeof(TypeTag.Typeof)
export type TypePackTag = typeof(TypePackTag.Explicit) | typeof(TypePackTag.Variadic) | typeof(TypePackTag.Generic)
export type Variance = typeof(Variance.Covariant) | typeof(Variance.Contravariant) | typeof(Variance.Invariant)

return table.freeze({
	Severity = Severity,
	BumpKind = BumpKind,
	ChangeKind = ChangeKind,
	ExportKind = ExportKind,
	TypeTag = TypeTag,
	TypePackTag = TypePackTag,
	Variance = Variance,
})
