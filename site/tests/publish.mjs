// The publish script (tools/site-publish.sh) against scratch repositories:
// the first publish, a second with a change, one without, what it says
// about being pushed or not, gh-pages on origin (only there, ahead, behind,
// gone apart, missing, unreachable), every refusal, an ignored file in
// dist/, and the argument check. The scratch repositories are made here,
// never the real one; origin is a bare repository in the test's own
// directory, seeded through local plumbing, and nothing is pushed.
//
//   node site/tests/publish.mjs
//
// SITE_PUBLISH_UNDER_TEST, a path, runs another script instead of this
// repository's (to show this test fails on an earlier version).
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, relative } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const SCRIPT = process.env.SITE_PUBLISH_UNDER_TEST || join(ROOT, "tools", "site-publish.sh");
let failures = 0;
const check = (cond, msg) => { if (!cond) { failures++; console.error("FAIL: " + msg); } };

const work = mkdtempSync(join(tmpdir(), "site-publish-test-"));

// One scratch world: a repository with baked data and a dist, and a bare
// origin beside it.
function world() {
  const dir = mkdtempSync(join(work, "world-"));
  const repo = join(dir, "repo");
  const origin = join(dir, "origin.git");
  const dist = join(dir, "dist");
  mkdirSync(repo);
  mkdirSync(dist);

  const inRepo = (...args) => spawnSync("git", args, { cwd: repo, encoding: "utf8" });
  const git = (...args) => {
    const r = inRepo(...args);
    if (r.status !== 0) throw new Error(`git ${args.join(" ")}: ${r.stderr}`);
    return r.stdout.trim();
  };
  const inOrigin = (...args) => spawnSync("git", ["--git-dir", origin, ...args], { cwd: dir, encoding: "utf8" });
  const originGit = (...args) => {
    const r = inOrigin(...args);
    if (r.status !== 0) throw new Error(`git --git-dir origin.git ${args.join(" ")}: ${r.stderr}`);
    return r.stdout.trim();
  };
  const write = (path, text) => {
    mkdirSync(dirname(join(repo, path)), { recursive: true });
    writeFileSync(join(repo, path), text);
  };

  git("init", "-q", "-b", "main");
  git("config", "user.email", "test@example.invalid");
  git("config", "user.name", "Test");
  // The baked data is ignored build output, as in the real repository, so
  // it is on disk but not in the worktree's status.
  write(".gitignore", "site/public/\nignored.txt\n");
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

  writeFileSync(join(dist, "index.html"), '<a href="/tikz-flora/x">x</a>\n');
  writeFileSync(join(dist, "app.js"), "const x = 1;\n");

  spawnSync("git", ["init", "-q", "--bare", origin], { cwd: dir });
  git("remote", "add", "origin", origin);

  const run = (...args) => spawnSync("sh", [SCRIPT, "--repo", repo, "--dist", dist, ...args], { encoding: "utf8" });
  const localTip = () => inRepo("rev-parse", "-q", "--verify", "refs/heads/gh-pages").stdout.trim();
  const originTip = () => inOrigin("rev-parse", "-q", "--verify", "refs/heads/gh-pages").stdout.trim();
  const count = (ref) => Number(inRepo("rev-list", "--count", ref).stdout.trim());
  // A commit on the branch named, in the repository named (repo or origin).
  const commitOn = (where, parent, message) => {
    const g = where === "origin" ? originGit : git;
    const tree = g("rev-parse", parent + "^{tree}");
    const sha = g("commit-tree", tree, "-p", parent, "-m", message);
    g("update-ref", "refs/heads/gh-pages", sha, parent);
    return sha;
  };
  return {
    dir, repo, origin, dist, head, run, git, originGit,
    localTip, originTip, count, commitOn,
    seedOrigin: () => originGit("fetch", "-q", repo, "refs/heads/gh-pages:refs/heads/gh-pages"),
    files: (ref) => git("ls-tree", "-r", "--name-only", ref).split("\n").filter(Boolean).sort().join("\n"),
    distFiles: () => readdirSync(join(dist), { recursive: true })
      .map((f) => relative(dist, join(dist, String(f)))).sort().join("\n"),
  };
}

const says = (r, pattern) => pattern.test(r.stdout + r.stderr);
const tail = (r) => (r.stdout + r.stderr).trim().split("\n").slice(-6).join("\n");

try {
  {
    // A first publish, then the same site again: it waits to be pushed, it
    // does not say there is nothing to publish. Once origin has the branch
    // it says up to date, and with push and nothing new it says already
    // published without pushing.
    const w = world();
    let r = w.run();
    check(r.status === 0, `first publish: exit ${r.status}: ${tail(r)}`);
    check(w.count("gh-pages") === 1, `first publish: gh-pages has ${w.count("gh-pages")} commits, not 1`);
    check(w.files("gh-pages") === w.distFiles(), "first publish: the commit's files are not dist/'s");
    check(w.git("cat-file", "-e", "gh-pages:.nojekyll") === "", "first publish: no empty .nojekyll");
    const message = w.git("log", "-1", "--format=%B", "gh-pages");
    check(message.includes(w.head), `first publish: the commit does not name the source ${w.head}: ${message}`);
    check(says(r, /waiting to be pushed/), `first publish: it does not say it waits to be pushed: ${tail(r)}`);
    check(!says(r, /nothing to publish/), "first publish: it says there is nothing to publish");

    r = w.run();
    check(r.status === 0, `second run: exit ${r.status}: ${tail(r)}`);
    check(says(r, /has not changed/), `second run: it does not say the site is unchanged: ${tail(r)}`);
    check(says(r, /waiting to be pushed/), `second run: it does not say it waits to be pushed: ${tail(r)}`);
    check(says(r, /has no gh-pages yet/), `second run: it does not say origin has no gh-pages: ${tail(r)}`);

    w.seedOrigin();
    r = w.run();
    check(r.status === 0, `third run: exit ${r.status}: ${tail(r)}`);
    check(says(r, /up to date/), `third run: it does not say origin is up to date: ${tail(r)}`);

    r = w.run("push");
    check(r.status === 0, `push run: exit ${r.status}: ${tail(r)}`);
    check(says(r, /already published/), `push run with nothing new: it does not say already published: ${tail(r)}`);

    // A change: a commit on the last one, and once more the wait.
    writeFileSync(join(w.dist, "index.html"), '<a href="/tikz-flora/y">y</a>\n');
    r = w.run();
    check(r.status === 0, `changed publish: exit ${r.status}: ${tail(r)}`);
    check(w.count("gh-pages") === 2, `changed publish: gh-pages has ${w.count("gh-pages")} commits, not 2`);
    check(w.git("show", "gh-pages:index.html") === '<a href="/tikz-flora/y">y</a>', "changed publish: index.html is not the new dist's");
    check(says(r, /waiting to be pushed/), `changed publish: it does not say it waits: ${tail(r)}`);

    // A file in dist/ that an ignore file names is still published.
    writeFileSync(join(w.dist, "ignored.txt"), "kept\n");
    r = w.run();
    check(r.status === 0, `ignored file: exit ${r.status}: ${tail(r)}`);
    check(w.git("cat-file", "-e", "gh-pages:ignored.txt") === "", "ignored file: ignored.txt is not on gh-pages");
    check(w.files("gh-pages") === w.distFiles(), "ignored file: the commit's files are not dist/'s");
  }

  {
    // gh-pages only on origin: the local branch starts from it. Origin
    // ahead: the local branch follows it. Local ahead: said.
    const w = world();
    check(w.run().status === 0, "origin only: the first publish failed");
    w.seedOrigin();
    const tip = w.originTip();
    w.git("update-ref", "-d", "refs/heads/gh-pages");
    let r = w.run();
    check(r.status === 0, `origin only: exit ${r.status}: ${tail(r)}`);
    check(says(r, /exists only on origin/), `origin only: it does not say so: ${tail(r)}`);
    check(w.localTip() === tip, "origin only: the local branch did not start from origin's");

    const ahead = w.commitOn("origin", w.originTip(), "A publish from elsewhere");
    r = w.run();
    check(r.status === 0, `origin ahead: exit ${r.status}: ${tail(r)}`);
    check(says(r, /ahead; following it/), `origin ahead: it does not follow origin: ${tail(r)}`);
    check(w.localTip() === ahead, "origin ahead: the local branch did not follow origin's");

    w.commitOn("repo", w.localTip(), "A publish only here");
    r = w.run();
    check(r.status === 0, `local ahead: exit ${r.status}: ${tail(r)}`);
    check(says(r, /1 commit\(s\) not on origin/), `local ahead: it does not say the commit is not on origin: ${tail(r)}`);
  }

  {
    // Gone apart: refused, and neither branch moved.
    const w = world();
    check(w.run().status === 0, "gone apart: the first publish failed");
    w.seedOrigin();
    const base = w.localTip();
    const local = w.commitOn("repo", base, "Here");
    const origin = w.commitOn("origin", base, "There");
    const r = w.run();
    check(r.status === 1, `gone apart: exit ${r.status}, not 1: ${tail(r)}`);
    check(says(r, /gone apart/), `gone apart: it does not say so: ${tail(r)}`);
    check(w.localTip() === local && w.originTip() === origin, "gone apart: it changed a branch");
  }

  {
    // Origin without the branch, and origin that cannot be reached: said
    // without push, refused with it.
    const w = world();
    let r = w.run();
    check(says(r, /has no gh-pages yet/), `origin without the branch: it does not say so: ${tail(r)}`);

    const url = join(w.dir, "no-such-origin.git");
    w.git("remote", "set-url", "origin", url);
    r = w.run();
    check(r.status === 0, `unreachable, no push: exit ${r.status}: ${tail(r)}`);
    check(says(r, /cannot be reached/), `unreachable, no push: it does not say so: ${tail(r)}`);
    check(says(r, /unknown/), `unreachable, no push: it does not say origin's state is unknown: ${tail(r)}`);
    r = w.run("push");
    check(r.status === 1, `unreachable, push: exit ${r.status}, not 1: ${tail(r)}`);
    check(says(r, /cannot be reached/), `unreachable, push: it does not say so: ${tail(r)}`);
  }

  {
    // Refusals: a dirty worktree, missing baked data, a stamp from another
    // version or a dirty tree, a failing address check.
    const w = world();
    const expectRefusal = (r, pattern, what) => {
      check(r.status === 1, `${what}: exit ${r.status}, not 1 (${tail(r)})`);
      check(says(r, pattern), `${what}: did not say ${pattern}: ${tail(r)}`);
    };
    writeFileSync(join(w.repo, "README.md"), "scratch, changed\n");
    expectRefusal(w.run(), /worktree is not clean/, "a dirty worktree");
    writeFileSync(join(w.repo, "README.md"), "scratch\n");

    const stampPath = join(w.repo, "site/public/bake/stamp.json");
    const stamp = (source, dirty = false) => writeFileSync(stampPath, JSON.stringify({ source, dirty, baked: "2026-12-16T00:00:00Z" }));
    rmSync(stampPath);
    expectRefusal(w.run(), /baked data missing/, "missing baked data");
    stamp("0000000000000000000000000000000000000000");
    expectRefusal(w.run(), /HEAD is/, "a stamp from another version");
    stamp(w.head, true);
    expectRefusal(w.run(), /uncommitted changes/, "a stamp from a dirty tree");
    stamp(w.head);

    writeFileSync(join(w.dist, "index.html"), '<a href="/BAD">BAD</a>\n');
    expectRefusal(w.run(), /base-sweep: FAIL/, "a failing address check");
    check(w.localTip() === "", "a refused publish committed anyway");
  }

  {
    // The argument: only nothing or the word push.
    const w = world();
    let r = w.run("psuh");
    check(r.status === 2, `a misspelt push: exit ${r.status}, not 2`);
    check(says(r, /psuh/), `a misspelt push: it does not name it: ${tail(r)}`);
    const dry = spawnSync("just", ["--dry-run", "site-publish", "psuh"], { cwd: ROOT, encoding: "utf8" });
    check(dry.status === 0 && /site-publish\.sh psuh/.test(dry.stdout + dry.stderr), `just site-publish psuh does not pass it on: ${dry.stdout}${dry.stderr}`);
  }
} finally {
  rmSync(work, { recursive: true, force: true });
}

if (failures) {
  console.error(`publish: ${failures} failure(s)`);
  process.exit(1);
}
console.log("publish: ok");
