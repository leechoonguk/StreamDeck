---
description: Tooling language — Swift for the app and its tools, TypeScript for the harness, no Python/Ruby/shell scripts; checks run as node .omp/hooks/... behind make targets
globs:
      - .omp/hooks/**/*.ts
      - .omp/extensions/**/*.ts
      - Makefile
      - app/macos/**/*.swift
alwaysApply: false
---

# Tooling Language

**The app is Swift, the harness is TypeScript under `.omp/`, and everything runs
through a `make` target.** Machine-checked by `strict-tooling.ts` (write time),
`check-tooling.ts` (tree scan) and `check-omp-types.ts` (the harness type-checks).

## Placement

| Kind | Location | Executed by |
|---|---|---|
| App and widget | `app/macos/**/*.swift` | Xcode, `make swift-check` |
| App tools (icon, snapshots) | `app/macos/CoreTests/` | `make app-icon`, `make snapshots` |
| Automatic check | `.omp/hooks/post/check-<name>.ts` | `make check-<name>` (and `make verify`) |
| Write-time block | `.omp/hooks/pre/strict-<name>.ts` | `tool_call` event |
| Shared logic | `.omp/hooks/lib/<scope>-<name>.ts` | its hook |
| Session-lifetime behaviour | `.omp/extensions/<name>/*.ts` | the extension runner — **auto-loaded** |

- **No Python, Ruby or shell scripts.** `node` already runs the harness and strips
  TypeScript types natively.
- **Native sources live under `app/macos/`.** Anywhere else no target compiles them.
- **`.omp/hooks/` and `.omp/extensions/` are TypeScript only**, except the data
  file `.omp/hooks/probes.json`.
- **No project-root `scripts/`, `tools/`, `bin/`, `utils/`** — nothing runs them.
- **No throwaway scripts.** Land a check as a hook with a make target.
- **The write guard judges this project only** (rule://omp-hooks, Project root).

## Execution

- Every `check-*` target runs `node .omp/hooks/...`.
- The project has no `package.json` and no `node_modules`. `check-omp-types` runs
  the pinned TypeScript compiler through `npx`, which keeps it in npm's own cache;
  its first run on a machine needs the network.
- Register a new target in the `Makefile` and `root-makefile.md`, and a new hook in
  `omp-hooks.md`.

## Hooks vs Extensions

- **`.omp/hooks/`** — a check or a block tied to one tool call, which
  `make check-<name>` can run from the CLI. Every hook maps to a rule.
- **`.omp/extensions/`** — behaviour that needs the *session*: lifecycle events,
  persisted state. Loaded automatically; disabled by name with
  `disabledExtensions` (omp://extension-loading.md).

## Never Do These

- Write a Python, Ruby or shell script for a check, a runner or a fixture
- Put Swift or Objective-C outside `app/macos/`
- Put a `.js`/`.mjs` file under `.omp/hooks/` or `.omp/extensions/`
- Add a `package.json` or `node_modules` to the project
