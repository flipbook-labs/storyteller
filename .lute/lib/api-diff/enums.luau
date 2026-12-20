local Severity = table.freeze({
	Breaking = "breaking" :: "breaking",
	Additive = "additive" :: "additive",
	NonBreaking = "non_breaking" :: "non_breaking",
})

local BumpKind = table.freeze({
	Major = "major" :: "major",
	Minor = "minor" :: "minor",
	Patch = "patch" :: "patch",
	None = "none" :: "none",
})

local ChangeKind = table.freeze({
	Added = "added" :: "added",
	Removed = "removed" :: "removed",
	Modified = "modified" :: "modified",
})

local ExportKind = table.freeze({
	Value = "value" :: "value",
	Type = "type" :: "type",
})

local TypeTag = table.freeze({
	Reference = "reference" :: "reference",
	Singleton = "singleton" :: "singleton",
	Optional = "optional" :: "optional",
	Union = "union" :: "union",
	Intersection = "intersection" :: "intersection",
	Array = "array" :: "array",
	Table = "table" :: "table",
	Function = "function" :: "function",
	Typeof = "typeof" :: "typeof",
})

local TypePackTag = table.freeze({
	Explicit = "explicit" :: "explicit",
	Variadic = "variadic" :: "variadic",
	Generic = "generic" :: "generic",
})

local Variance = table.freeze({
	Covariant = "covariant" :: "covariant",
	Contravariant = "contravariant" :: "contravariant",
	Invariant = "invariant" :: "invariant",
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
