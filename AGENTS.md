# Storyteller agent guide

Storyteller handles story discovery, loading, and rendering for Flipbook. It wraps [ModuleLoader](https://github.com/flipbook-labs/module-loader) to reload stories without Roblox's require cache, and is consumed by Flipbook as a Wally package. It is written in Luau and built with Lute. This file is the entry point for any agent working in the repo. It routes you to the shared skills library and the repo's own setup.

## Mandatory first steps

Complete every step below before you write any code, tests, changelog entries, or PR prose. This is a gate, and it does not depend on how you classify your task.

1. Install the toolchain and dependencies:

   ```sh
   rokit install && lute run install && npm ci
   ```

   `rokit install` puts `lute`, `luau-lsp`, and `stylua` on PATH. `lute run install` copies the Lute tooling dependencies declared in [`pkg.luau`](pkg.luau) into `.lpm/`, one `<key>@<rev>` folder each, and installs the Roblox runtime dependencies from Wally into `Packages/`. The shared skills library is a dev dependency, so it lands in `.lpm/` for you to read but is not shipped with the package. `npm ci` uses Node.js 24 to install the pinned Prettier development dependency. Without these steps the skills and formatter are not on disk.

2. Find the skills folder: it's `.lpm/agent-skills@<rev>`, where `<rev>` is the `agent-skills` rev in [`pkg.luau`](pkg.luau). `ls -d .lpm/agent-skills@*` prints it. Use that path wherever `<skills>` appears below.

3. Read the routing index at `<skills>/AGENTS.md` in full. Its **Project Skills** section lists every skill with a trigger-rich one-liner, so you know what exists before you start. This read is unconditional.

Deep reads of individual `<skills>/src/<scope>/<name>/SKILL.md` files stay on demand: when a task matches a trigger from the index, read that skill before doing the work it covers. Reading the index up front is what lets those triggers fire.

Reading a skill once does not mean you applied it when you wrote the code hours later. When you take a pass over a change and before you call a task done, follow the `org/review-pass` skill: it maps the diff to the skills that govern each file, has you re-open them at that point, runs the writing-style and code-comments critic passes over what you generated, and catches skill drift to feed back (see below).

## Forward this file to subagents

The Task tool spawns subagents in a fresh context that does not include this guide, so they never see the gate unless you hand it to them. Whenever you delegate to a subagent, you MUST include in its prompt:

1. The mandatory first steps above (the bootstrap command and the index read).
2. The concrete resolved path(s) to the specific `SKILL.md` files relevant to its task.

Never assume a subagent will discover the skills on its own.

## Keeping skills current

Skills are living documents. When your work here contradicts a skill (a renamed symbol, a changed value, a fixed bug it still calls known), fix it in the agent-skills repo with a `.changes/` entry in the same effort. The fix reaches this repo on its next `rev` bump. The `org/review-pass` skill folds this check into closing out a task, so it fires without you having to remember it.

## Repository skills

- `.agents/skills/test-storyteller-in-flipbook/SKILL.md`: Build the current Storyteller checkout into an exact Flipbook checkout and validate it through AgentGateway and Studio MCP. Use when a Storyteller change needs end-to-end Flipbook verification.

## Repo specifics

- Toolchain is managed with [Rokit](https://github.com/rojo-rbx/rokit). Run `rokit install` once to get `lute`, `luau-lsp`, and `stylua` on PATH.
- `lute run --list` shows the available scripts: `install`, `build` (`--channel dev`/`prod`), `lint`, `analyze`, `test`, and `serve-docs`.
- Markdown uses Prettier with soft wrapping. `npm run format:markdown` formats Markdown at the repository root and under `.agents`, `.changes`, `docs`, and `src`. `lute run lint` checks the same set.
- Tests are `*.spec.luau` files alongside the code they cover. Run the suite with `lute run test`.
- The build copies `src/` to `dist/` and runs [CodeQuality](https://github.com/flipbook-labs/code-quality)'s code mods over the copy with `lute transform`. `convertRequire` rewrites string requires into Roblox instance paths, and the rest fold constants and remove code that can never run. Wally publishes from `dist/`. Never edit `dist/` by hand.
- Releases are handled by the [Changewrite](https://github.com/flipbook-labs/changewrite) action. Unreleased entries live as partials in [`.changes/`](.changes) and are assembled into [`CHANGELOG.md`](CHANGELOG.md) at release time. Add a `.changes/` entry for any user-facing change.
- Follow the [API direction and deprecations guide](docs/docs/contributing/deprecations.md) before designing new exports or marking APIs deprecated. Storyteller stays UI-framework-agnostic at runtime, exposing reactive state through Charm getters and imperative lifecycle APIs instead of React hooks or components.
