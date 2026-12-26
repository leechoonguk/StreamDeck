/**
 * Check-App-Native-Boundary Post Hook
 *
 * Holds the lines between the layers of the app (app-native-boundary.md):
 *
 *   1. `Shared/` and `Core/` import no SwiftUI: what `make swift-test` covers
 *      holds the logic, the views under `UI/` only draw it.
 *   2. IOKit and IOUSBHost are imported only under `Core/`: one writer to the keypad.
 *   3. Nothing reads or fakes input. The keys live on the keypad; an app that
 *      listens to keys or posts them needs permissions over the whole Mac.
 *   4. The widget only shows the key map: it is sandboxed and runs nothing.
 *   5. App and widget share state as files, never through
 *      `UserDefaults(suiteName:)`: cfprefsd refuses a suite shared with a
 *      sandboxed process and never notifies the other side — both silent.
 *   6. A protocol extension defines only methods the protocol declares. A
 *      method that exists only in the extension is statically dispatched, so a
 *      conformer's own implementation is never called through the protocol.
 *   7. The widget draws no AppKit-backed control — `ProgressView`, `Toggle`,
 *      `Slider`, `TextField`, `Picker`. WidgetKit and `ImageRenderer` cannot
 *      render them and show a placeholder.
 */
import type { ExtensionAPI } from "@oh-my-pi/pi-coding-agent";
// @ts-expect-error — Node builtin, not project-compiled
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
// @ts-expect-error — Node builtin, not project-compiled
import { join } from "node:path";
import { buildSafeWarning, resetSuppression, wrapWarning } from "../lib/hook-safety-guard.ts";
import { guarded } from "../lib/hook-visibility.ts";
import { printRuleHint } from "../lib/hook-rule-hint.ts";
import { MUTATING_TOOLS } from "../lib/hook-mutating-tools.ts";
import { touchesPath } from "../lib/hook-scope.ts";
import { dormant, passLine } from "../lib/hook-dormancy.ts";
import { projectRoot, WALK_EXCLUDES } from "../lib/hook-project-root.ts";

// ============================================================
// Constants
// ============================================================


const MACOS_DIR = "app/macos";
const SHARED_DIR = "app/macos/Shared";
const CORE_DIR = "app/macos/StreamDeck-macOS/Core";
const WIDGET_DIR = "app/macos/StreamDeckWidget";

/** Every native tree; CoreTests reaches the others through directory links, which the walk does not follow. */
const NATIVE_SWIFT_DIRS = [SHARED_DIR, "app/macos/StreamDeck-macOS", WIDGET_DIR, "app/macos/CoreTests"];

const UI_IMPORT = /^\s*import\s+SwiftUI\b/;
const DEVICE_IMPORT = /^\s*import\s+(?:class\s+|struct\s+)?(IOKit|IOUSBHost|CoreBluetooth|IOBluetooth)\b/;
const INTERCEPTION =
  /\b(CGEvent|CGEventTap|CGPreflight\w*EventAccess|CGRequest\w*EventAccess|AXIsProcessTrusted\w*|IOHIDManager\w*|IOHIDRequestAccess|IOHIDCheckAccess|IOHIDEventSystemClient\w*|addGlobalMonitorForEvents)\b/;
const WIDGET_ACTION = /\b(Process\s*\(|NSWorkspace|NSAppleScript|KeypadUSB)/;
const SUITE_DEFAULTS = /\bUserDefaults\s*\(\s*suiteName\s*:/;
const APPKIT_CONTROL = /\b(ProgressView|Toggle|Slider|TextField|Picker)\b\s*[({<]/;
const SWIFT_FUNC = /\bfunc\s+(\w+)\s*(?:<[^>{]*>)?\s*\(/g;

// ============================================================
// Functions
// ============================================================

export default function checkAppNativeBoundary(pi: ExtensionAPI): void {
  pi.on("tool_result", (event: { toolName?: string; input?: Record<string, unknown>; content?: Array<{ type: string; text?: string }> }) => guarded("check-app-native-boundary", event, () => {
    if (event.toolName && !MUTATING_TOOLS.has(event.toolName)) return;
    if (!touchesPath(event, ["app/"])) return;

    const issues = checkAppNativeBoundarySync();
    if (issues.length === 0) {
      resetSuppression("check-app-native-boundary");
      return;
    }
    const warning = buildSafeWarning(
      event.toolName,
      "check-app-native-boundary",
      issues,
      "keep logic in Core or Shared, drawing in UI, and the keys on the keypad",
    );
    if (warning === null) return;
    console.error(warning);
    return { content: wrapWarning(warning, event.content, "check-app-native-boundary") };
  }));
}

export function checkAppNativeBoundarySync(): string[] {
  if (!existsSync(join(projectRoot, MACOS_DIR))) {
    return dormant("check-app-native-boundary", "absent", "no app/macos/ native tree");
  }
  const issues: string[] = [];
  const report = (dirs: string[], pattern: RegExp, except: string | null, text: (found: string) => string) => {
    for (const path of dirs.flatMap((dir) => walk(dir, [".swift"]))) {
      if (except !== null && path.startsWith(`${except}/`)) continue;
      eachCodeLine(path, (line, number) => {
        const match = pattern.exec(line);
        if (match !== null) issues.push(`${path}:${number}: ${text((match[1] ?? match[0]).trim())}`);
      });
    }
  };
  report([SHARED_DIR, CORE_DIR], UI_IMPORT, null, () => "imports SwiftUI — views live in UI/; the logic here is what make swift-test covers");
  report(NATIVE_SWIFT_DIRS, DEVICE_IMPORT, CORE_DIR, (found) => `imports ${found} — the keypad is written only from ${CORE_DIR}/`);
  report(NATIVE_SWIFT_DIRS, INTERCEPTION, null, (found) => `uses ${found} — nothing here listens to keys or posts them; store the key on the keypad (KeypadUSB)`);
  report([WIDGET_DIR], WIDGET_ACTION, null, (found) => `uses ${found} — the sandboxed widget runs nothing itself; it only shows the key map`);
  report(NATIVE_SWIFT_DIRS, SUITE_DEFAULTS, null, () => "shares state through UserDefaults(suiteName:) — cfprefsd refuses it for the sandboxed widget; use SharedStore");
  report([WIDGET_DIR], APPKIT_CONTROL, null, (found) => `draws ${found} — WidgetKit and ImageRenderer cannot render it; draw it with shapes`);
  issues.push(...checkProtocolExtensionMethods());
  return issues;
}

/**
 * Claim 6: every method a protocol extension defines is a requirement of that
 * protocol, matched by name and argument labels. Protocols are collected across
 * every native tree first, so an extension in one file meets its protocol in another.
 */
function checkProtocolExtensionMethods(): string[] {
  const issues: string[] = [];
  const files = NATIVE_SWIFT_DIRS.flatMap((dir) => walk(dir, [".swift"]));
  const texts = new Map(files.map((path) => [path, codeText(path)]));

  const requirements = new Map<string, Set<string>>();
  for (const [path, text] of texts) {
    for (const m of text.matchAll(/\bprotocol\s+(\w+)[^{\n]*\{/g)) {
      const body = braced(text, (m.index ?? 0) + m[0].length - 1);
      if (body === null) {
        issues.push(`${path}:${lineOf(text, m.index ?? 0)}: cannot read the body of protocol ${m[1]} — the extension check is blind to it`);
        continue;
      }
      requirements.set(m[1], new Set(functionKeys(body)));
    }
  }

  for (const [path, text] of texts) {
    for (const m of text.matchAll(/\bextension\s+(\w+)\s*(?:where[^{]*)?\{/g)) {
      const declared = requirements.get(m[1]);
      if (declared === undefined) continue;
      const start = (m.index ?? 0) + m[0].length - 1;
      const body = braced(text, start);
      if (body === null) {
        issues.push(`${path}:${lineOf(text, m.index ?? 0)}: cannot read the body of extension ${m[1]} — the extension check is blind to it`);
        continue;
      }
      for (const key of functionKeys(body)) {
        if (declared.has(key)) continue;
        issues.push(
          `${path}:${lineOf(text, m.index ?? 0)}: extension ${m[1]} defines ${key}, which protocol ${m[1]} does not declare — ` +
            "it is statically dispatched, so a conformer's own implementation is never called through the protocol; declare it in the protocol",
        );
      }
    }
  }
  return issues;
}

/** `name(label:label:)` for every function in `body`, Swift's own selector spelling. */
function functionKeys(body: string): string[] {
  const keys: string[] = [];
  for (const m of body.matchAll(SWIFT_FUNC)) {
    const params = balanced(body, (m.index ?? 0) + m[0].length - 1);
    if (params === null) continue;
    const labels = splitTopLevel(params)
      .map((param) => param.trim().replace(/^@\w+\s+/, ""))
      .filter((param) => param.length > 0)
      .map((param) => /^(\w+)/.exec(param)?.[1] ?? "_");
    keys.push(`${m[1]}(${labels.map((label) => `${label}:`).join("")})`);
  }
  return keys;
}

/** Splits on commas outside (), [] and <>. */
function splitTopLevel(text: string): string[] {
  const parts: string[] = [];
  let depth = 0;
  let start = 0;
  for (let index = 0; index < text.length; index++) {
    const char = text[index];
    if ("([<".includes(char)) depth++;
    else if (")]>".includes(char)) depth--;
    else if (char === "," && depth === 0) {
      parts.push(text.slice(start, index));
      start = index + 1;
    }
  }
  parts.push(text.slice(start));
  return parts;
}

/** The text between the `{` at `open` and its matching `}`, or null when it never closes. */
function braced(text: string, open: number): string | null {
  let depth = 0;
  for (let index = open; index < text.length; index++) {
    if (text[index] === "{") depth++;
    else if (text[index] === "}" && --depth === 0) return text.slice(open + 1, index);
  }
  return null;
}

// ============================================================
// Helpers
// ============================================================

/** Project-relative files under `dir` with one of the extensions. */
function walk(dir: string, extensions: string[]): string[] {
  const abs = join(projectRoot, dir);
  if (!existsSync(abs) || !statSync(abs).isDirectory()) return [];
  const found: string[] = [];
  for (const entry of readdirSync(abs, { withFileTypes: true })) {
    if (WALK_EXCLUDES.has(entry.name)) continue;
    const path = `${dir}/${entry.name}`;
    if (entry.isDirectory()) {
      found.push(...walk(path, extensions));
      continue;
    }
    if (extensions.some((extension) => entry.name.endsWith(extension))) found.push(path);
  }
  return found;
}

/**
 * Every line outside comments, with its 1-based number. Comments explain the
 * boundary and therefore name the very symbols it forbids; only code counts.
 */
function eachCodeLine(path: string, visit: (line: string, number: number) => void): void {
  let inBlock = false;
  readFileSync(join(projectRoot, path), "utf-8").split("\n").forEach((raw: string, index: number) => {
    let line = raw;
    if (inBlock) {
      const end = line.indexOf("*/");
      if (end === -1) return;
      line = line.slice(end + 2);
      inBlock = false;
    }
    line = line.replace(/\/\*.*?\*\//g, "");
    const open = line.indexOf("/*");
    if (open !== -1) {
      line = line.slice(0, open);
      inBlock = true;
    }
    line = line.replace(/\/\/.*$/, "");
    visit(line, index + 1);
  });
}

/** The file's code lines (comments blanked, line count preserved) joined back into one text. */
function codeText(path: string): string {
  const lines: string[] = [];
  eachCodeLine(path, (line) => lines.push(line));
  return lines.join("\n");
}

/** 1-based line of a character offset. */
function lineOf(text: string, offset: number): number {
  return text.slice(0, offset).split("\n").length;
}

/** The text between the `(` at `open` and its matching `)`, or null when it never closes. */
function balanced(text: string, open: number): string | null {
  let depth = 0;
  for (let index = open; index < text.length; index++) {
    if (text[index] === "(") depth++;
    else if (text[index] === ")" && --depth === 0) return text.slice(open + 1, index);
  }
  return null;
}

// Direct execution (make check-app-native-boundary): run the check and print results.
if (typeof process !== "undefined" && process.argv[1]?.endsWith("check-app-native-boundary.ts")) {
  const issues = checkAppNativeBoundarySync();
  console.log("==> check-app-native-boundary");
  if (issues.length === 0) {
    console.log(passLine("check-app-native-boundary", "layer boundaries hold"));
  } else {
    for (const issue of issues) {
      console.log(`    FAIL: ${issue}`);
    }
    printRuleHint("check-app-native-boundary");
    console.log(`    ${issues.length} issue(s) found`);
    process.exit(1);
  }
}
