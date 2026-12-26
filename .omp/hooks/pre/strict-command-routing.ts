import type { ExtensionAPI } from "@oh-my-pi/pi-coding-agent";
import { recordedBlocks } from "../lib/hook-metrics.ts";
import { commandRunsOutsideProject, eventWithCwd } from "../lib/hook-project-root.ts";

/**
 * Strict-Command-Routing Pre Hook
 *
 * All commands that have a `make` target must use `make <target>`.
 * Direct tool invocations (tsc, swiftc, swift run/test/build, xcodebuild) are
 * blocked toward the target that owns them, so every run uses the flags the gate uses.
 *
 * A full gate (`make verify`, `make swift-test`) additionally may not have its output
 * truncated by a pipe. Two separate failures come from the same shape:
 * `make verify | tail` returns **tail's** exit code, so a red gate reads green;
 * and the session's own finish gate refuses to count a truncated run as a
 * verification, so the model is asked to verify again after every answer. That
 * is a measured loop — six `make verify | tail` runs in one session, each one
 * green, each one followed by the same "run make verify" notice.
 *
 * Denylist patterns are anchored to a command boundary (line start, or after
 * `&&` / `||` / `;` / `|` / `(`, with optional `sudo`). A binary path used as
 * an argument — e.g. `ls /usr/bin/xcodebuild` — is NOT an invocation and
 * is not blocked.
 *
 * To add/remove rules: modify the denylist array. No other logic changes needed.
 */

/**
 * A project-root full gate. `-fast` variants are excluded for the same reason
 * `continuity/discipline.ts` excludes them: they are a subset, not the gate.
 */
const FULL_GATE = /\bmake\b[^|;&]*\b(?:verify|test)\b(?!-fast)/;

/** The filters that drop a gate's lines and its exit code with them. */
const GATE_TRUNCATION = /\|\s*(?:tail|head|grep|sed|awk|wc)\b/;

/** A `docker run`/`docker exec` invocation at a command boundary, `sudo` and `compose` allowed. */
const DOCKER_RUN = /(?:^|[&|;()]\s*)(?:sudo\s+)?docker\s+(?:compose\s+)?(?:run|exec)\b/;

export default function strictCommandRouting(pi: ExtensionAPI): void {
  // ctx-ok: the session cwd tells where the command runs (eventWithCwd reads it inside a try); it is never a root.
  pi.on("tool_call", recordedBlocks("strict-command-routing", (event: { toolName?: string; input?: Record<string, unknown> }, ctx: unknown) => {
    // 실행 채널은 셋이다: bash, eval(파이썬/JS 본문에서 subprocess.run·execSync), hub(op:start).
    // bash 만 보면 전수 점검 기준 32% 가 샌다(차단 185 vs 우회 87).
    const tool = String(event.toolName ?? "");
    if (!/^(bash|eval)$/.test(tool)) return;

    const cmd = String(event.input?.command ?? event.input?.code ?? "");
    // 형제 프로젝트에서 도는 명령은 그쪽 라우팅의 일이다 — 이 프로젝트의 make 타깃을 강요하지 않는다.
    if (commandRunsOutsideProject(event.input, eventWithCwd(event, ctx))) return;

    // eval 본문에서는 라우팅 대상이 인용부호 안에 들어간다(`execSync("xcodebuild")`) — 셸용
    // 패턴이 못 잡는다. 전수 점검: eval 로 85건/25세션이 우회했다. 실행 함수 + 대상 도구가
    // 같은 본문에 있으면 막고, 셸과 같은 안내(make 타깃)를 준다.
    if (tool === "eval") {
      const runner = /\b(subprocess\.(?:run|call|check_output|Popen)|execSync|spawnSync|os\.system)\b/;
      const routed = /\b(tsc|swiftc|xcodebuild)\b/;
      if (runner.test(cmd) && routed.test(cmd) && !/\bdocker\s+(?:run|exec)\b/.test(cmd)) {
        return {
          block: true,
          reason:
            "도구를 eval 본문에서 직접 실행하지 않는다 — 셸에서 막히는 것과 같은 우회다. " +
            "프로젝트의 make 타깃을 쓰세요(`make swift-test`, `make swift-check`, `make build`).",
        };
      }
    }

    // --- Full gate: never truncated ---
    // 허용목록보다 먼저다. `make verify | tail` 은 `make ` 로 시작하므로 아래 allowlist 가
    // 그대로 통과시켰고, 그래서 이 두 실패가 같은 세션에서 동시에 일어났다: 파이프의
    // 종료코드가 게이트의 것을 덮어 빨간 게이트가 초록으로 읽히고, 마감 게이트는 잘린
    // 실행을 검증으로 세지 않아 답변마다 "make verify 를 돌려라" 를 되풀이한다.
    if (truncatesGate(cmd)) {
      return {
        block: true,
        reason:
          "게이트 출력을 파이프로 자르지 않는다 — `make verify | tail` 은 tail 의 종료코드를 " +
          "돌려주므로 빨간 게이트가 초록으로 보이고, 세션의 마감 게이트도 잘린 실행을 " +
          "검증으로 세지 않아 같은 요구가 반복된다.\n\n  → 허용되는 형태 둘:\n" +
          "    1) `make verify` 를 그대로 실행하세요(출력이 길면 결과가 artifact:// 로 남으니 그것을 읽는다).\n" +
          "    2) `make verify > /tmp/verify.log 2>&1; echo EXIT=$?` — 출력은 파일로, 종료코드는 따로 읽는다" +
          "(`make <target>` 모두 같은 형태).",
      };
    }

    // --- Allowlist ---
    if (cmd.startsWith("make ")) return;

    // --- Denylist (patterns anchored to a command boundary) ---
    const outsideDocker = withoutDockerRuns(cmd);
    for (const rule of denylist) {
      if (rule.pattern.test(outsideDocker)) {
        return {
          block: true,
          reason: `\`${rule.desc}\` — 직접 실행 금지\n\nmake 타겟을 사용하세요:\n  → \`${rule.target}\``,
        };
      }
    }
  }));
}

/**
 * The gate's own command segment (up to the next `;`, `&&`, `||` or newline). A gate that
 * redirects its output to a file (`make verify > out 2>&1; echo EXIT=$?`) is not truncated
 * by what the shell does with that file afterwards, and the exit code is read on its own.
 */
function truncatesGate(cmd: string): boolean {
  const gate = FULL_GATE.exec(cmd);
  if (gate === null) return false;
  const segment = cmd.slice(gate.index).split(/;|\|\||&&|\n/)[0];
  return GATE_TRUNCATION.test(segment) && !/(?:^|\s)\d?>>?\s*[^\s&>]/.test(segment.split(/\|/)[0]);
}

/**
 * The command with every `docker run` / `docker exec` invocation cut out, up to the next
 * unquoted `&&`, `||`, `;`, `|` or newline. What runs inside a container is the
 * container's recipe, not this checkout's make target. Whatever the shell runs outside the container stays routed.
 */
function withoutDockerRuns(cmd: string): string {
  let rest = cmd;
  let kept = "";
  for (;;) {
    const start = DOCKER_RUN.exec(rest);
    if (start === null) return kept + rest;
    kept += rest.slice(0, start.index);
    let quote = "";
    let end = start.index + start[0].length;
    for (; end < rest.length; end++) {
      const char = rest[end];
      if (quote !== "") {
        if (char === quote) quote = "";
      } else if (char === "'" || char === '"') {
        quote = char;
      } else if (char === ";" || char === "|" || char === "\n" || (char === "&" && rest[end + 1] === "&")) {
        break;
      }
    }
    rest = rest.slice(end);
  }
}

/**
 * Anchors the given binary name to a command boundary (start or after `&&`, `||`, `;`, `|`, `(`, optional `sudo`).
 * Allows whitespace-free relative-path prefixes (`./`, `/usr/bin/`), but never an argument word —
 * e.g. `ls /usr/bin/xcodebuild` stays unblocked because `ls ` (with space) cannot be part of the prefix.
 */
const atCmdStart = (bin: string) => `(?:^|[&|;()]\\s*)(?:sudo\\s+)?(?:[^\\s&|;()]+/)*${bin}\\b`;

const denylist: Array<{
  desc: string;
  pattern: RegExp;
  target: string;
}> = [
  {
    desc: "TypeScript 컴파일러 직접 실행",
    pattern: new RegExp(`${atCmdStart("(?:npx\\s+)?tsc")}(?:\\s|$)`),
    target: "make check-omp-types",
  },
  {
    desc: "Swift 타입체크 직접 실행",
    pattern: new RegExp(`${atCmdStart("swiftc")}\\s+[^|;&]*-typecheck\\b`),
    target: "make swift-check",
  },
  {
    // A bare SwiftPM run leaves .build/ inside the project; the targets keep its cache outside.
    desc: "SwiftPM 직접 실행",
    pattern: new RegExp(`${atCmdStart("swift")}\\s+(?:test|run|build)\\b`),
    target: "make swift-test / make snapshots / make app-icon",
  },
  {
    desc: "xcodebuild 직접 실행",
    pattern: new RegExp(`${atCmdStart("xcodebuild")}(?:\\s|$)`),
    target: "make build",
  },
  {
    desc: "Script 직접 실행",
    pattern: new RegExp(`${atCmdStart("(?:npx|bash|sh)")}\\s+\\S*scripts/`),
    target: "make <target>",
  },
];
