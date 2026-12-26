/**
 * `make doctor` — the environment StreamDeck runs and signs in
 * (rule://app-macos-project), read without changing it:
 *
 *   1. one registered copy: a bundle Launch Services registers besides
 *      `StreamDeck.app` at the project root is a finding
 *   2. the widget: the registration pluginkit chose must belong to the app that runs
 *   3. the keypad: whether it is on USB (its absence is reported, not a finding)
 *   4. signing: a valid identity of the project's `DEVELOPMENT_TEAM` (an ad-hoc
 *      build loses the App Group prefix, and macOS then denies the shared
 *      container without prompting) and Apple's WWDR G3 intermediate certificate
 *   5. the toolchain: `xcode-select -p` is Xcode when Xcode is installed
 *
 *   node app-doctor.ts     print the report, exit 1 when there is a finding
 */
// @ts-expect-error — Node builtin, not project-compiled
import { spawnSync } from "node:child_process";
// @ts-expect-error — Node builtin, not project-compiled
import { existsSync, readFileSync } from "node:fs";
// @ts-expect-error — Node builtin, not project-compiled
import { join } from "node:path";
import { BUILT_APP, registeredCopies, runningApps, widgetRegistrations } from "./app-launch-services.ts";
import { projectRoot } from "./hook-project-root.ts";

// ============================================================
// Constants
// ============================================================

const PROJECT_FILE = "app/macos/StreamDeck.xcodeproj/project.pbxproj";
const XCODE_APP = "/Applications/Xcode.app";
const WWDR_NAME = "Apple Worldwide Developer Relations Certification Authority";
/** The vendor id the keypad reports over USB (`KeypadUSB`), as hidutil prints it. */
const KEYPAD_VENDOR = "0x1189";

interface Section {
  title: string;
  lines: string[];
}

// ============================================================
// Commands
// ============================================================

/** Prints the report; the exit code is 1 when any section reports a finding. */
export function doctor(): number {
  const findings: string[] = [];
  const sections = [copies(findings), widget(findings), keypad(findings), signing(findings), toolchain(findings)];
  console.log("==> doctor (read-only: Launch Services, pluginkit, input devices, keychain, processes)");
  for (const section of sections) {
    console.log(`${section.title}:`);
    for (const line of section.lines) console.log(`  ${line}`);
  }
  if (findings.length === 0) {
    console.log("==> doctor: no findings");
    return 0;
  }
  console.log(`==> doctor: ${findings.length} finding(s)`);
  for (const finding of findings) console.log(`  - ${finding}`);
  return 1;
}

// ============================================================
// Sections
// ============================================================

/** Every registered copy; the only one allowed is the project's own. */
function copies(findings: string[]): Section {
  const section: Section = { title: "copies registered for com.uk.deck", lines: [] };
  try {
    const registered = registeredCopies();
    for (const copy of registered) {
      section.lines.push(`${copy.path}  ${copy.version}  ${copy.path === BUILT_APP ? "built here" : "STRAY"}${copy.exists ? "" : " (missing on disk)"}`);
      if (copy.path !== BUILT_APP) findings.push(`${copy.path} is registered beside ${BUILT_APP} — \`make run\` unregisters it`);
    }
    if (registered.length === 0) section.lines.push("none");
  } catch (error) {
    findings.push(`Launch Services is unreadable: ${message(error)}`);
  }
  return section;
}

/** The widget pluginkit chose against the app that runs. */
function widget(findings: string[]): Section {
  const section: Section = { title: "widget com.uk.deck.widget and running processes", lines: [] };
  try {
    const chosen = widgetRegistrations(false)[0];
    const all = widgetRegistrations(true);
    const running = runningApps();
    section.lines.push(chosen === undefined ? "chosen: none" : `chosen: ${chosen.path}  ${chosen.version}`);
    section.lines.push(`registered: ${all.map((registration) => registration.parent).join(", ") || "none"}`);
    section.lines.push(running.length === 0 ? "running: StreamDeck is not running" : `running: ${running.map((app) => `${app.path} (pid ${app.pid})`).join(", ")}`);

    for (const registration of all.filter((one) => one.parent !== BUILT_APP)) {
      findings.push(`the widget is registered from ${registration.parent}, not from the project`);
    }
    if (chosen === undefined && all.length === 0) findings.push("no widget extension is registered — the widget gallery has no StreamDeck");
    if (running.length > 1) findings.push(`${running.length} StreamDeck processes run — the menu bar shows ${running.length} icons`);
    if (chosen !== undefined && running.length > 0 && !running.some((app) => app.path === chosen.parent)) {
      findings.push(
        `the widget points at ${chosen.parent}, but ${running.map((app) => app.path).join(", ")} runs — ` +
          "its buttons talk to an app that is not the one on screen",
      );
    }
  } catch (error) {
    findings.push(`pluginkit or the process table is unreadable: ${message(error)}`);
  }
  return section;
}

/** Whether macOS sees the keypad: it sleeps and is switched off, so its absence is not a finding. */
function keypad(findings: string[]): Section {
  const section: Section = { title: "keypad", lines: [] };
  try {
    const seen = run("hidutil", ["list"]).split("\n").some((line) => line.trim().startsWith(`${KEYPAD_VENDOR} `));
    section.lines.push(seen ? "connected over USB" : "not on USB (needed only to store keys)");
  } catch (error) {
    findings.push(`the input devices are unreadable: ${message(error)}`);
  }
  return section;
}

/** The signing chain: a valid identity of the project's team, and the WWDR G3 intermediate. */
function signing(findings: string[]): Section {
  const section: Section = { title: "signing", lines: [] };
  try {
    const teams = projectTeams();
    section.lines.push(`project DEVELOPMENT_TEAM: ${teams.join(", ") || "none"}`);
    if (teams.length !== 1) findings.push(`${PROJECT_FILE} names ${teams.length} development teams — it must name exactly one`);

    const identities = [...run("security", ["find-identity", "-v", "-p", "codesigning"]).matchAll(/^\s*\d+\)\s+([0-9A-F]{40})\s+"(.+)"\s*$/gm)];
    if (identities.length === 0) {
      section.lines.push("identity: none valid");
      findings.push(
        "no valid code-signing identity in the keychain — builds sign ad-hoc, the App Group loses its team prefix and " +
          "macOS denies the shared container without prompting (sign in to Xcode > Settings > Accounts and create an Apple Development certificate)",
      );
    }
    const identityTeams: string[] = [];
    for (const [, hash, name] of identities) {
      const team = certificateFields(certificatePem(name, hash)).unit ?? "unknown";
      identityTeams.push(team);
      section.lines.push(`identity: ${name}  team ${team}`);
    }
    if (identities.length > 0 && teams.length === 1 && !identityTeams.includes(teams[0])) {
      findings.push(`no valid identity belongs to team ${teams[0]} (identities: ${identityTeams.join(", ")}) — the build would sign with another team's App Group prefix`);
    }

    const intermediates = wwdrCertificates().filter((pem) => {
      const fields = certificateFields(pem);
      return fields.unit === "G3" && fields.valid;
    });
    section.lines.push(`WWDR G3 intermediate: ${intermediates.length > 0 ? "present" : "missing"}`);
    if (intermediates.length === 0) {
      findings.push(
        "Apple's WWDR G3 intermediate certificate is not in the keychain — a new development certificate never validates; " +
          "download AppleWWDRCAG3.cer from apple.com/certificateauthority and add it to the login keychain",
      );
    }
  } catch (error) {
    findings.push(`the signing chain is unreadable: ${message(error)}`);
  }
  return section;
}

/** Xcode, not the Command Line Tools, when Xcode exists: `xcodebuild` and the widget gallery need it. */
function toolchain(findings: string[]): Section {
  const section: Section = { title: "toolchain", lines: [] };
  try {
    const developer = run("xcode-select", ["-p"]).trim();
    section.lines.push(`xcode-select -p: ${developer}`);
    if (existsSync(XCODE_APP) && developer.includes("CommandLineTools")) {
      findings.push(`xcode-select points at the Command Line Tools while ${XCODE_APP} exists — sudo xcode-select -s ${XCODE_APP}/Contents/Developer`);
    }
  } catch (error) {
    findings.push(`xcode-select is unreadable: ${message(error)}`);
  }
  return section;
}

// ============================================================
// Helpers
// ============================================================

/** The distinct `DEVELOPMENT_TEAM` values of the Xcode project. */
function projectTeams(): string[] {
  const path = join(projectRoot, PROJECT_FILE);
  if (!existsSync(path)) return [];
  return [...new Set([...readFileSync(path, "utf-8").matchAll(/DEVELOPMENT_TEAM = "?([A-Z0-9]+)"?;/g)].map((match) => match[1]))];
}

/** The PEM of the certificate behind an identity: the keychain entry named `name` whose SHA-1 is `hash`. */
function certificatePem(name: string, hash: string): string {
  const listing = run("security", ["find-certificate", "-a", "-Z", "-p", "-c", name]);
  for (const chunk of listing.split(/^SHA-256 hash: .*$/m)) {
    if (chunk.includes(`SHA-1 hash: ${hash}`)) return /-----BEGIN CERTIFICATE-----[\s\S]*?-----END CERTIFICATE-----/.exec(chunk)?.[0] ?? "";
  }
  return "";
}

/** Every WWDR intermediate certificate in the keychains, as PEM. */
function wwdrCertificates(): string[] {
  const listing = run("security", ["find-certificate", "-a", "-p", "-c", WWDR_NAME]);
  return [...listing.matchAll(/-----BEGIN CERTIFICATE-----[\s\S]*?-----END CERTIFICATE-----/g)].map((match) => match[0]);
}

/** The certificate's organizational unit — the team of a development certificate, the generation of an Apple CA — and whether it has not expired. */
function certificateFields(pem: string): { unit?: string; valid: boolean } {
  const subject = spawnSync("openssl", ["x509", "-noout", "-subject", "-nameopt", "RFC2253"], { input: pem, encoding: "utf8" });
  const alive = spawnSync("openssl", ["x509", "-noout", "-checkend", "0"], { input: pem, encoding: "utf8" });
  const unit = /(?:^|,)OU=([^,\n]+)/.exec(String(subject.stdout))?.[1];
  return { unit, valid: alive.status === 0 };
}

function run(command: string, args: string[]): string {
  const result = spawnSync(command, args, { encoding: "utf8", maxBuffer: 16 * 1024 * 1024 });
  if (result.status !== 0) throw new Error(`${command} ${args.slice(0, 3).join(" ")} … exited ${result.status ?? result.signal}`);
  return String(result.stdout);
}

function message(error: unknown): string {
  return error instanceof Error ? error.message : String(error);
}

// ============================================================
// CLI
// ============================================================

if (typeof process !== "undefined" && process.argv[1]?.endsWith("app-doctor.ts")) {
  process.exit(doctor());
}
