// The publish script (tools/site-publish.sh) against a scratch repository:
// the first publish, a second with a change, one without, and every
// refusal. The scratch repository is made here, never the real one, and
// nothing is pushed.
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const SCRIPT = join(ROOT, "tools", "site-publish.sh");
let failures = 0;
const check = (cond, msg) => { if (!cond) { failures++; console.error("FAIL: " + msg); } };

const work = mkdtempSync(join(tmpdir(), "site-publish-test-"));
const repo = join(work, "repo");
mkdirSync(repo);
const gitRaw = (...args) => spawnSync("git", args, { cwd: repo, encoding: "utf8" });
const git = (...args) => {
  const r = gitRaw(...args);
  if (r.status !== 0) throw new Error(`git ${args.join(" ")}: ${r.stderr}`);
  return r.stdout.trim();
};
const write = (path, text) => {
  mkdirSync(dirname(join(repo, path)), { recursive: true });
  writeFileSync(join(repo, path), text);
};

try {
  git("init", "-q", "-b", "main");
  git("config", "user.email", "test@example.invalid");
  git("config", "user.name", "Test");

  // A scratch repository with baked data and the check the script runs.
  // The baked data is ignored build output, as in the real repository, so
  // it is on disk but not in the worktree's status.
  write(".gitignore", "site/public/\n");
  write("README.md", "scratch\n");
  write("site/package.json", JSON.stringify({ name: "scratch-site", private: true }));
  // The check from step 2, as the script calls it: --dist names the sweep.
  write("site/tests/base-sweep.mjs", `
import { readFileSync } from "node:fs";
import { join } from "node:path";
const args = process.argv.slice(2);
const dist = args[args.indexOf("--dist") + 1];
if (readFileSync(join(dist, "index.html"), "utf8").includes("BAD")) {
  console.error("base-sweep: FAIL");
  process.exit(1);
}
console.log("base-sweep: ok");
`);
  git("add", "-A");
  git("commit", "-q", "-m", "Initial");
  const head = git("rev-parse", "HEAD");
  const MANIFEST = "[]";
  write("site/public/bake/manifest.json", MANIFEST);
  write("site/public/bake/catalog.json", "{}");
  write("site/public/tikzflora.zip", "zip");
  write("site/public/img/og.jpg", "jpg");
  const stamp = (source, dirty = false) => write("site/public/bake/stamp.json", JSON.stringify({ source, dirty, baked: "2026-12-16T00:00:00Z" }));
  stamp(head);

  // Outside the repository: the dist is build output, not a worktree file.
  const dist = join(work, "dist");
  mkdirSync(dist);
  writeFileSync(join(dist, "index.html"), '<a href="/tikz-flora/x">x</a>\n');
  writeFileSync(join(dist, "app.js"), "const x = 1;\n");

  const run = (...args) => spawnSync("sh", [SCRIPT, "--repo", repo, "--dist", dist, ...args], { encoding: "utf8" });
  const gh = (...args) => spawnSync("git", ["-C", repo, ...args], { encoding: "utf8" });
  const ghCount = () => Number(gh("rev-list", "--count", "gh-pages").stdout.trim());
  const ghTip = () => gh("rev-parse", "gh-pages").stdout.trim();
  const expectRefusal = (r, pattern, what) => {
    check(r.status === 1, `${what}: exit ${r.status}, not 1 (${r.stdout + r.stderr})`);
    check(pattern.test(r.stdout + r.stderr), `${what}: did not say ${pattern}: ${r.stdout + r.stderr}`);
  };

  // The first publish: one commit on gh-pages, dist at its root, with
  // .nojekyll, saying which source version it came from, and nothing pushed.
  let r = run();
  check(r.status === 0, `first publish: exit ${r.status}: ${r.stderr}`);
  check(ghCount() === 1, `first publish: gh-pages has ${ghCount()} commits, not 1`);
  const first = ghTip();
  check(gh("show", "gh-pages:index.html").stdout === '<a href="/tikz-flora/x">x</a>\n', "first publish: index.html is not the dist's");
  check(gh("show", "gh-pages:app.js").status === 0, "first publish: app.js is not on gh-pages");
  check(gh("show", "gh-pages:.nojekyll").status === 0, "first publish: no empty .nojekyll");
  check(gh("show", "gh-pages:.nojekyll").stdout === "", "first publish: .nojekyll is not empty");
  const message = gh("log", "-1", "--format=%B", "gh-pages").stdout;
  check(message.includes(head), `first publish: the commit does not name the source ${head}: ${message}`);
  check(/not pushed/.test(r.stdout), `first publish: it does not say it pushed nothing: ${r.stdout}`);
  check(gitRaw("status", "--porcelain").stdout === "", "first publish: it left the worktree changed");

  // A second publish with a change: a commit on the first, not a rewrite.
  writeFileSync(join(dist, "index.html"), '<a href="/tikz-flora/y">y</a>\n');
  r = run();
  check(r.status === 0, `second publish: exit ${r.status}: ${r.stderr}`);
  check(ghCount() === 2, `second publish: gh-pages has ${ghCount()} commits, not 2`);
  check(gh("rev-parse", "gh-pages^").stdout.trim() === first, "second publish: the first commit is not its parent");
  check(gh("show", "gh-pages:index.html").stdout === '<a href="/tikz-flora/y">y</a>\n', "second publish: index.html is not the new dist's");

  // A third without a change: nothing to publish, no commit.
  const tip = ghTip();
  r = run();
  check(r.status === 0, `third publish: exit ${r.status}: ${r.stderr}`);
  check(/nothing to publish/.test(r.stdout), `third publish: it does not say there is nothing: ${r.stdout}`);
  check(ghTip() === tip, "third publish: it committed anyway");

  // Refusals: a dirty worktree, missing baked data, a stamp from another
  // version or a dirty tree, a failing address check, a bad argument.
  write("README.md", "scratch, changed\n");
  expectRefusal(run(), /worktree is not clean/, "a dirty worktree");
  write("README.md", "scratch\n");

  rmSync(join(repo, "site/public/bake/stamp.json"));
  expectRefusal(run(), /baked data missing/, "missing baked data");
  stamp(head);

  stamp("0000000000000000000000000000000000000000");
  expectRefusal(run(), /HEAD is/, "a stamp from another version");
  stamp(head);

  stamp(head, true);
  expectRefusal(run(), /uncommitted changes/, "a stamp from a dirty tree");
  stamp(head);

  writeFileSync(join(dist, "index.html"), '<a href="/BAD">BAD</a>\n');
  expectRefusal(run(), /base-sweep: FAIL/, "a failing address check");
  check(ghTip() === tip, "a refused publish committed anyway");
  writeFileSync(join(dist, "index.html"), '<a href="/tikz-flora/y">y</a>\n');

  r = run("--nope");
  check(r.status === 2, `a bad argument: exit ${r.status}, not 2`);
} finally {
  rmSync(work, { recursive: true, force: true });
}

if (failures) {
  console.error(`publish: ${failures} failure(s)`);
  process.exit(1);
}
console.log("publish: ok");
