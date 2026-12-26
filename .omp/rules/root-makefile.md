---
description: Project Makefile — the one entry point for build, run, the gates, the harness checks and publishing
globs:
      - Makefile
alwaysApply: false
---

# Project Makefile Usage

## Overview

`Makefile` at the repository root is the only way commands run in this project. It
owns the Xcode build, the two Swift gates (`swift-check`, `swift-test`), the app's tools, one
`check-*` target per harness post hook, and the publish path. Run it from the repository root, which is the
project directory.

`strict-command-routing` blocks the direct tool invocations these targets own
(`tsc`, `swiftc -typecheck`, `swift test`/`run`/`build`, `xcodebuild`), so every run uses the flags the gate uses.

## Self-Documenting Targets

Every target carries a `## <description>` on its header line. `make help` greps
those descriptions, so a target without one exists but cannot be found - and an
undiscoverable target is re-invented as a raw command. `check-makefiles`
enforces it.

## Verify Membership

`make verify` is the gate: `make commit` and `make push` depend on it, and
`strict-verified-git` reruns it before any raw `git commit`/`git push`. A
`check-*` target that exists but is not a prerequisite of `verify` passes when
run by hand and is never run by the gate. The contract, enforced by
`check-makefiles`:

- Every `check-<name>` target whose recipe runs `node .omp/hooks/post/...`
  **must** be a prerequisite of `verify` — except `check-verify`, which runs
  `make verify` itself and would recurse. That exemption is named in
  `check-makefiles` (`GATE_RUNNER`), not inferred.
- The `make verify` row in the table below lists **exactly** the Makefile's
  prerequisites, joined by ` + `. The doc is the reviewable contract, the
  Makefile is the executed one — `check-makefiles` diffs them in both
  directions, so editing one without the other fails the gate.

Adding a post hook therefore touches four places: the hook file, its
`check-<name>` target, the `verify:` prerequisite list, and this table (its own
row plus the `make verify` row).

## Makefile Targets

| Target | Command | Purpose |
|---|---|---|
| `make help` | `grep -E '^[a-zA-Z_-]+:.*?## .*'` | Show this help |
| `make build` | `xcodebuild … -derivedDataPath <temporary folder> build` | Build and sign StreamDeck.app at the project root (requires Xcode). Release, in a temporary folder that is unregistered and removed; only the signed app reaches the project (`rule://app-macos-project`) |
| `make run` | `make build, quit, unregister others, pluginkit -a, open, killall chronod` | Build, quit the running app, drop every other registered copy, re-register the widget and launch the build. A menu bar app keeps the old build alive and the widget host caches the old extension, so both are replaced |
| `make dist` | `node .omp/hooks/lib/app-release.ts dist` | Build, package and sign the app for an update without publishing. Disk image, feed and checksums go to the system's temporary folder (`rule://release`) |
| `make release` | `node .omp/hooks/lib/app-release.ts release $(if $(DRY_RUN),--dry-run)` | Tag, sign and publish the project's version as a GitHub release (usage: make release [DRY_RUN=1]). Behind `verify` and `build`; only when the user asks |
| `make unrelease` | `node .omp/hooks/lib/app-release.ts unrelease $(v)` | Delete a GitHub release and its tag (usage: make unrelease v=vX.Y.Z) |
| `make app-logs` | `log stream --style compact --info --predicate 'process == "$(APP_NAME)" OR process == "$(APP_NAME)Widget"'` | Stream the log lines of the running app and its widget extension |
| `make swift-check` | `swiftc -typecheck -parse-as-library -swift-version 5 -sdk "$(SDK)" -target $(SWIFT_TARGET) $(SHARED_SWIFT) $(APP_SWIFT)` | Type-check the app and the widget sources. Two passes, `Shared/` with each target's tree; needs no project file |
| `make swift-test` | `swift test $(SWIFT_PACKAGE)` | Run the Swift Testing suite over Shared/ and Core/ (SwiftPM). The cache stays in the system's temporary folder, never in the project |
| `make app-icon` | `swift run $(SWIFT_PACKAGE) streamdeck-icon $(MACOS)/StreamDeck-macOS/Assets.xcassets/AppIcon.appiconset` | Render the app icon from its Swift drawing into the asset catalog (CoreTests/Icon). The icon is code: regenerate it, never edit a PNG |
| `make snapshots` | `swift run $(SWIFT_PACKAGE) streamdeck-snapshots docs` | Render the widget and the window from their own views into docs/. `docs/window.png`, `docs/widgets-light.png`, `docs/widgets-dark.png` (`rule://root-readme`) |
| `make verify` | `swift-check + swift-test + check-app-duplicate-blocks + check-app-macos-project + check-app-native-boundary + check-code-layout + check-makefiles + check-omp-hooks + check-omp-probes + check-omp-rules + check-omp-skills + check-omp-types + check-readme + check-tooling` | Run every gate |
| `make clean` | `rm -rf "$(SWIFT_CACHE)"` | Remove the SwiftPM cache |
| `make commit` | `git commit -- . behind verify` | Commit this project's verified changes (usage: make commit m="type(scope): subject"). `git add -A -- .` and one commit behind `verify`; the message travels through the environment, so quotes and `$` arrive as typed |
| `make push` | `git push origin <current branch> behind verify` | Push the current branch after the gate passes |
| `make app-smoke` | `node .omp/hooks/lib/app-smoke.ts` | Drive the running app's window through Accessibility: open from the menu bar item, close and reopen three times, check the sizes. Prints PASS/FAIL per step; needs a GUI session and Accessibility, so it is not in `verify` |
| `make doctor` | `node .omp/hooks/lib/app-doctor.ts` | Report, read-only, every registered copy, the widget registration, the keypad, the signing chain and the toolchain (exit 1 on a finding) |
| `make hook-report` | `node .omp/hooks/lib/hook-metrics.ts` | Report what the hooks cost, which warnings were acted on and which pre hooks blocked how often (from .omp/state/hook-metrics.jsonl) |
| `make check-app-duplicate-blocks` | `node .omp/hooks/post/check-app-duplicate-blocks.ts` | Check app/ sources for duplicated block runs (stale rewrite + partial edits) |
| `make check-app-macos-project` | `node .omp/hooks/post/check-app-macos-project.ts` | Check the Xcode project (target membership, team signing, App Group, names, menu bar residency, build location) |
| `make check-app-native-boundary` | `node .omp/hooks/post/check-app-native-boundary.ts` | Check the layer boundaries (logic without SwiftUI, keys stored on the keypad, nothing listens to or posts keys) |
| `make check-code-layout` | `node .omp/hooks/post/check-code-layout.ts` | Check code layout (comments, TS file layout, member order, whitespace) |
| `make check-makefiles` | `node .omp/hooks/post/check-makefiles.ts` | Check Makefile targets against root-makefile.md and the post hooks |
| `make check-omp-hooks` | `node .omp/hooks/post/check-omp-hooks.ts` | Check .omp/hooks/ against omp-hooks.md and the hook contract |
| `make check-omp-probes` | `node .omp/hooks/post/check-omp-probes.ts` | Run the pre hooks' probe table (.omp/hooks/probes.json) and compare every verdict |
| `make check-omp-rules` | `node .omp/hooks/post/check-omp-rules.ts` | Check .omp/rules/ frontmatter, naming and TTSR triggers |
| `make check-omp-skills` | `node .omp/hooks/post/check-omp-skills.ts` | Check the skills catalog against the discovered SKILL.md files |
| `make check-omp-types` | `node .omp/hooks/post/check-omp-types.ts` | Type-check the harness TypeScript (.omp/**/*.ts) |
| `make check-readme` | `node .omp/hooks/post/check-readme.ts` | Check the README's links, make targets and docs/ pictures |
| `make check-tooling` | `node .omp/hooks/post/check-tooling.ts` | Check the tooling language policy (Swift + TypeScript only, no scripts) |
| `make check-verify` | `node .omp/hooks/post/check-verify.ts` | Run the root make verify and quote the failing lines. Outside `verify` because it runs `verify` |

## Targets Outside `verify`

`make build` and `make run` need Xcode and a signing identity, `make app-smoke` a GUI session with Accessibility, and
`make doctor` reports the Mac's own state, which is not a property of the tree.

## Verification Status

- A `make verify` failure is authoritative only when the command's captured exit
  status is nonzero.
- If a tool wrapper reports a nonzero status while every check prints `PASS`, rerun
  the command and capture Make's status before changing code:

  ```bash
  make verify; status=$?; printf 'MAKE_VERIFY_EXIT=%s\n' "$status"
  ```

- `MAKE_VERIFY_EXIT=0` means verification passed. Report the wrapper discrepancy
  as a harness issue; do not change project code to satisfy a contradictory status.

## Never Do These

- Declare a catch-all rule (`%:`, `.DEFAULT:`) — it answers every unknown target
  with success, so every `check-*` gate would pass without running. Measured in
  the harness this was ported from: an unattended local model whose acceptance
  was a nonexistent target added exactly that rule to make the predicate pass.
  `check-makefiles` rejects it.
- Add a `check-*` target that runs anything but `node .omp/hooks/...`
  (`check-tooling` rejects it).
- Run `tsc`, `swiftc -typecheck`, `swift test` or `xcodebuild` directly — use the
  target that owns them.
- Truncate a gate's output with a pipe (`| tail`, `| grep`): the pipe returns its
  own exit status, so a red gate reads green.
