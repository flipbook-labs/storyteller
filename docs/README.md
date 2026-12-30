# Storyteller Docs

This site is built with [Astro](https://astro.build/) and [Starlight](https://starlight.astro.build/). API reference pages are generated from the Luau source using `lute run extract-api`, which writes `src/data/api.json`.

## Local development

From the repository root, run:

```sh
lute run serve-docs
```

This extracts the public API JSON, installs Node dependencies if needed, and starts the Astro dev server.

## Build

```sh
lute run extract-api --out docs/src/data/api.json
npm run build --prefix docs
```
