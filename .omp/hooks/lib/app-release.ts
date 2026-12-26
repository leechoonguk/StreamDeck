/**
 * StreamDeck releases (rule://release), after Juice's `app-release.ts`.
 *
 * Installed copies read `releases/latest/download/appcast.xml` (the app's
 * `SUFeedURL`) without logging in, so publishing a GitHub release is what updates
 * them, and only from a public repository. The version is the project's
 * `MARKETING_VERSION`; Sparkle compares `CURRENT_PROJECT_VERSION`, so both rise
 * with every release. Both keys live in this Mac's login keychain: the Apple
 * Development identity and the Sparkle key (account `streamdeck`).
 *
 *   node app-release.ts dist                  package and sign the built app into the temporary dist folder
 *   node app-release.ts release [--dry-run]   tag, publish and read back
 *   node app-release.ts unrelease <vX.Y.Z>    delete a release and its tag
 *
 * Run through `make dist`, `make release` and `make unrelease`, which build first.
 */
// @ts-expect-error — Node builtin, not project-compiled
import { spawnSync } from "node:child_process";
// @ts-expect-error — Node builtin, not project-compiled
import { createHash } from "node:crypto";
// @ts-expect-error — Node builtin, not project-compiled
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, statSync, symlinkSync, writeFileSync } from "node:fs";
// @ts-expect-error — Node builtin, not project-compiled
import { homedir, tmpdir } from "node:os";
// @ts-expect-error — Node builtin, not project-compiled
import { join } from "node:path";
import { projectRoot } from "./hook-project-root.ts";

declare const process: { argv: string[]; exit(code?: number): never };

// ============================================================
// Constants
// ============================================================

const RELEASE_REPO = "leechoonguk/StreamDeck";
const FEED = "appcast.xml";
const CHECKSUMS = "checksums.txt";
const FEED_URL = `https://github.com/${RELEASE_REPO}/releases/latest/download/${FEED}`;
const SPARKLE_ACCOUNT = "streamdeck";
/** Sparkle's tools, inside the package cache the Makefile's `PACKAGES` names. */
const SPARKLE_BIN = join(homedir(), "Library/Caches/com.uk.deck.build/artifacts/sparkle/Sparkle/bin");
const APP = join(projectRoot, "StreamDeck.app");
const PLIST = join(APP, "Contents/Info.plist");
const DIST = join(tmpdir(), "streamdeck-dist");

// ============================================================
// Commands
// ============================================================

/** Packages the app `make build` left at the project root: disk image, feed, checksums. */
function dist(): string {
  const version = plistValue("CFBundleShortVersionString");
  const build = plistValue("CFBundleVersion");
  if (plistValue("SUFeedURL") !== FEED_URL) fail(`the app reads ${plistValue("SUFeedURL")}, releases go to ${FEED_URL}`);
  const key = output(join(SPARKLE_BIN, "generate_keys"), ["--account", SPARKLE_ACCOUNT, "-p"]).trim();
  if (key !== plistValue("SUPublicEDKey")) fail("the Sparkle key in the keychain is not the app's SUPublicEDKey — installed copies would refuse the update");
  if (!existsSync(join(APP, "Contents/Frameworks/Sparkle.framework"))) fail("Sparkle.framework is not in the app");
  run("codesign", ["--verify", "--deep", "--strict", APP]);

  rmSync(DIST, { recursive: true, force: true });
  mkdirSync(DIST, { recursive: true });
  const image = join(DIST, imageName(version));
  diskImage(image);
  const sign = join(SPARKLE_BIN, "sign_update");
  const signature = output(sign, ["--account", SPARKLE_ACCOUNT, "-p", image]).trim();
  if (!/^[A-Za-z0-9+/]{86}==$/.test(signature)) fail("sign_update printed no signature");
  run(sign, ["--account", SPARKLE_ACCOUNT, "--verify", image, signature]);
  writeFileSync(join(DIST, FEED), appcast(version, build, statSync(image).size, signature));
  const sums = [imageName(version), FEED].map((name) => `${sha256(join(DIST, name))}  ${name}\n`);
  writeFileSync(join(DIST, CHECKSUMS), sums.join(""));
  say(`dist ready in ${DIST}: ${assets(version).join(", ")}`);
  return version;
}

function release(dryRun: boolean): void {
  const visibility = output("gh", ["repo", "view", RELEASE_REPO, "--json", "visibility", "--jq", ".visibility"]).trim();
  if (visibility !== "PUBLIC") fail(`${RELEASE_REPO} is ${visibility.toLowerCase()}: installed copies cannot download from it`);
  if (output("git", ["rev-parse", "--abbrev-ref", "HEAD"]).trim() !== "main") fail("releases are cut from main");
  if (output("git", ["status", "--porcelain"]).trim() !== "") fail("the worktree has changes; a release is a commit");
  run("git", ["fetch", "-q", "origin", "main", "--tags"]);
  if (output("git", ["rev-parse", "HEAD"]) !== output("git", ["rev-parse", "origin/main"])) fail("HEAD is not origin/main; push first");
  const version = plistValue("CFBundleShortVersionString");
  const tag = `v${version}`;
  if (output("git", ["tag", "-l", tag]).trim() !== "") fail(`${tag} is already released; raise both versions in the Xcode project`);
  const last = output("git", ["tag", "-l", "v*", "--sort=-v:refname"]).split("\n")[0].trim();
  if (last !== "" && Number(plistValue("CFBundleVersion")) <= projectBuild(last)) fail(`the build number must be higher than ${last}'s`);
  const notes = output("git", ["log", "--format=- %s", last === "" ? "HEAD" : `${last}..HEAD`]).trim();
  dist();
  console.log(`${tag}\n${notes}`);
  if (dryRun) return say("dry run: nothing tagged or published");

  run("git", ["tag", "-a", tag, "-m", `StreamDeck ${tag}`]);
  run("git", ["push", "-q", "origin", tag]);
  run("gh", ["release", "create", tag, "-R", RELEASE_REPO, "--verify-tag", "--title", `스트림덱 ${version}`, "--notes", notes,
    ...assets(version).map((name) => join(DIST, name))]);
  // The way an installed copy asks: no login.
  const feed = output("curl", ["-fsSL", "--retry", "5", "--retry-all-errors", FEED_URL]);
  if (!feed.includes(`<sparkle:shortVersionString>${version}<`)) fail(`${FEED_URL} does not name ${version}`);
  rmSync(DIST, { recursive: true, force: true });
  say(`released https://github.com/${RELEASE_REPO}/releases/tag/${tag}`);
}

function unrelease(tag: string | undefined): void {
  if (tag === undefined || !/^v\d+\.\d+\.\d+$/.test(tag)) fail("usage: make unrelease v=vX.Y.Z");
  run("gh", ["release", "delete", tag, "-R", RELEASE_REPO, "--yes", "--cleanup-tag"]);
  spawnSync("git", ["tag", "-d", tag], { cwd: projectRoot, stdio: "ignore" });
  say(`unreleased ${tag}`);
}

// ============================================================
// Helpers
// ============================================================

function imageName(version: string): string {
  return `StreamDeck-${version}-macos.dmg`;
}

function assets(version: string): string[] {
  return [imageName(version), FEED, CHECKSUMS];
}

/** The app beside a link to Applications: what a person drags, and what Sparkle installs from. */
function diskImage(image: string): void {
  const stage = mkdtempSync(join(tmpdir(), "streamdeck-dmg-"));
  try {
    run("ditto", [APP, join(stage, "StreamDeck.app")]);
    symlinkSync("/Applications", join(stage, "Applications"));
    run("hdiutil", ["create", "-quiet", "-volname", "StreamDeck", "-srcfolder", stage, "-fs", "HFS+", "-format", "UDZO", "-ov", image]);
  } finally {
    rmSync(stage, { recursive: true, force: true });
  }
  const details = spawnSync("codesign", ["-dvv", APP], { encoding: "utf8" });
  const identity = /^Authority=(.+)$/m.exec(String(details.stderr))?.[1];
  if (identity === undefined) fail("the app carries no signing authority");
  run("codesign", ["--sign", identity, "--timestamp=none", image]);
  run("hdiutil", ["verify", "-quiet", image]);
}

function appcast(version: string, build: string, length: number, signature: string): string {
  const page = `https://github.com/${RELEASE_REPO}/releases`;
  return `<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>스트림덱</title>
    <item>
      <title>스트림덱 ${version}</title>
      <pubDate>${new Date().toUTCString()}</pubDate>
      <sparkle:version>${build}</sparkle:version>
      <sparkle:shortVersionString>${version}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>${plistValue("LSMinimumSystemVersion")}</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>${page}/tag/v${version}</sparkle:fullReleaseNotesLink>
      <enclosure url="${page}/download/v${version}/${imageName(version)}" length="${length}" type="application/octet-stream" sparkle:edSignature="${signature}"/>
    </item>
  </channel>
</rss>
`;
}

/** The build number the project had at `tag`. */
function projectBuild(tag: string): number {
  const project = output("git", ["show", `${tag}:app/macos/StreamDeck.xcodeproj/project.pbxproj`]);
  return Number(/CURRENT_PROJECT_VERSION = (\d+);/.exec(project)?.[1] ?? fail(`${tag} has no build number`));
}

function plistValue(key: string): string {
  return output("/usr/libexec/PlistBuddy", ["-c", `Print :${key}`, PLIST]).trim();
}

function sha256(path: string): string {
  return createHash("sha256").update(readFileSync(path)).digest("hex");
}

function run(command: string, args: string[]): void {
  const result = spawnSync(command, args, { cwd: projectRoot, stdio: "inherit" });
  if (result.status !== 0) fail(`${command} ${args.slice(0, 2).join(" ")} … exited ${result.status ?? result.signal}`);
}

function output(command: string, args: string[]): string {
  const result = spawnSync(command, args, { cwd: projectRoot, encoding: "utf8", stdio: ["ignore", "pipe", "inherit"] });
  if (result.status !== 0) fail(`${command} ${args.slice(0, 2).join(" ")} … exited ${result.status ?? result.signal}`);
  return String(result.stdout);
}

function say(message: string): void {
  console.log(`==> ${message}`);
}

function fail(message: string): never {
  console.error(`release: ${message}`);
  process.exit(1);
}

// ============================================================
// CLI
// ============================================================

const [command, argument] = process.argv.slice(2);
if (command === "dist") dist();
else if (command === "release") release(argument === "--dry-run");
else if (command === "unrelease") unrelease(argument);
else fail("usage: app-release.ts dist | release [--dry-run] | unrelease <vX.Y.Z>");
