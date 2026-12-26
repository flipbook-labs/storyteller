# API Direction and Deprecations

Storyteller is a UI-framework-agnostic runtime library for discovering, loading, and rendering stories. This guide describes the API shape Storyteller is moving toward for 2.0 and how to mark deprecated exports, types, and behaviors during 1.x.

## 2.0 API direction

Storyteller keeps its runtime free of UI-framework dependencies. By 2.0, the runtime dependency set is `Archivist`, `Charm`, `ModuleLoader`, and `Sift`.

Follow these rules when designing new exports or evolving existing ones:

- **Do not add React hooks or React components.** Existing React exports (`useStorybooks`, `useOrphanedStoryModules`, `useStory`, `StoryContainer`, and `StorytellerProvider`) stay only until 2.0. Removing the hooks drops `ReactCharm`, and removing the components moves `React` into development dependencies alongside the other UI frameworks used by the test suite.
- **Expose reactive state through Charm getters.** Hosts using React read Storyteller's Charm getters through `ReactCharm.useSignalState`. Hosts using another framework subscribe through Charm directly.
- **Keep discovery and mounting imperative.** Hosts control discovery roots, loading, and story mounting through plain Luau functions and returned handles rather than framework-specific wrapper components.
- **Enforce this through review, not a hook lint.** Contributors and agents follow this guide when adding exports. Storyteller does not add a CI lint rule rejecting new `use*` hooks, because that rule would become dead weight once the React surface leaves in 2.0.

## Marking deprecations

Every export, type, or runtime behavior scheduled for removal in 2.0 must be marked during 1.x so callers see warnings before the breaking release and automated cleanup can find every removal site.

### Functions

Mark deprecated functions with both Luau's `@deprecated` attribute and a Moonwave `@deprecated` doc tag:

```luau
--[=[
	Validates a given [Instance] is a Storybook module.

	@deprecated v1.20.0 -- Use `findStorybookModules` instead.
	@within Storyteller
]=]
@deprecated
local function isStorybookModule(instance: Instance): boolean
	-- ...
end
```

Luau's `@deprecated` attribute makes `luau-lsp` report a `DeprecatedApi` warning at every call site. Moonwave's `@deprecated` tag documents the replacement in the generated API reference, because Moonwave tags alone do not trigger editor or analyzer warnings.

When renaming an exported function, give the old name its own forwarding wrapper function that calls the new implementation. A second table key pointing at the same function value cannot carry `@deprecated` on its own.

### Types and runtime behaviors

Luau's `@deprecated` attribute applies only to functions. For deprecated exported types or runtime behaviors, such as a fallback prop default, place a plain `--[[ ... ]]` comment with Moonwave's `@deprecated` tag directly above the type or behavior and name the replacement. Avoid `--[=[ ... ]=]` without an explicit `@type` tag, because Moonwave treats `--[=[` blocks as doc entries and fails extraction when no kind tag is present:

```luau
--[[
	@deprecated v1.20.0 -- Internal type slated for removal in 2.0. No public export accepts it.
]]
export type StoryRenderer<T> = types.StoryRenderer<T>
```

### Keeping Storyteller warning-free

When you deprecate an API, update Storyteller's own non-deprecated source, specs, README, and docs to use the replacement. Run `lute run analyze` and check that `luau-lsp` reports no `DeprecatedApi` warnings outside deprecated implementations and dedicated compatibility specs.

### Changelog entries

Include `flags = { "Deprecated" }` in the `.changes/` entry whenever a pull request deprecates public API or behavior so Changewrite highlights the deprecation in release notes.

## Tracking 2.0 removals

Active 2.0 deprecations and breaking changes are tracked on GitHub rather than duplicated here:

- [Storyteller #223](https://github.com/flipbook-labs/storyteller/issues/223): checklist of 1.x exports and behaviors marked for removal in 2.0.
- [Storyteller #262](https://github.com/flipbook-labs/storyteller/issues/262): overall tracker for breaking changes planned for Storyteller 2.0.

Add new deprecation candidates to those issues when proposing a removal.
