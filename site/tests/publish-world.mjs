// One scratch world for the publish tests (publish.mjs and
// publish-push.mjs): a repository with baked data and a dist beside it, and
// a bare origin in the same directory. Nothing here touches the real
// repository.
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readdirSync, writeFileSync } from "node:fs";
import { dirname, join, relative } from "node:path";

// The environment every git call and the script itself run in. The
// machine's git setup (hooks, ignore files, signing, identity) must not
// reach the tests, nor the GIT_* variables of a surrounding git call (a
// hook's GIT_DIR, GIT_WORK_TREE, GIT_INDEX_FILE, ...). The identity is set
// here, for both scratch repositories and the script, and
// user.useConfigOnly forbids git to guess one: a missing identity fails
// here rather than on another machine.
export const GIT_ENV = {
  ...process.env,
  GIT_CONFIG_GLOBAL: "/dev/null",
  GIT_CONFIG_NOSYSTEM: "1",
  GIT_AUTHOR_NAME: "Test",
  GIT_AUTHOR_EMAIL: "test@example.invalid",
  GIT_COMMITTER_NAME: "Test",
  GIT_COMMITTER_EMAIL: "test@example.invalid",
  GIT_CONFIG_COUNT: "1",
  GIT_CONFIG_KEY_0: "user.useConfigOnly",
  GIT_CONFIG_VALUE_0: "true",
};
for (const name of ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY",
  "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_COMMON_DIR", "GIT_NAMESPACE", "GIT_PREFIX"]) {
  delete GIT_ENV[name];
}

export function world(parent, script) {
  const dir = mkdtempSync(join(parent, "world-"));
  const repo = join(dir, "repo");
  const origin = join(dir, "origin.git");
  const dist = join(dir, "dist");
  mkdirSync(repo);
  mkdirSync(dist);

  const env = GIT_ENV;

  const inRepo = (...args) => spawnSync("git", args, { cwd: repo, env, encoding: "utf8" });
  const git = (...args) => {
    const r = inRepo(...args);
    if (r.status !== 0) throw new Error(`git ${args.join(" ")}: ${r.stderr}`);
    return r.stdout.trim();
  };
  const inOrigin = (...args) => spawnSync("git", ["--git-dir", origin, ...args], { cwd: dir, env, encoding: "utf8" });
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

  write("site/public/bake/manifest.json", "[]");
  write("site/public/bake/catalog.json", "{}");
  write("site/public/tikzflora.zip", "zip");
  write("site/public/img/og.jpg", "jpg");
  const stamp = (source, dirty = false) => write("site/public/bake/stamp.json", JSON.stringify({ source, dirty, baked: "2026-12-16T00:00:00Z" }));
  stamp(head);

  writeFileSync(join(dist, "index.html"), '<a href="/tikz-flora/x">x</a>\n');
  writeFileSync(join(dist, "app.js"), "const x = 1;\n");

  spawnSync("git", ["init", "-q", "--bare", origin], { cwd: dir, env });
  git("remote", "add", "origin", origin);

  const run = (...args) => spawnSync("sh", [script, "--repo", repo, "--dist", dist, ...args], { env, encoding: "utf8" });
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
    files: (ref) => inRepo("ls-tree", "-r", "-z", "--name-only", ref).stdout.split("\0").filter(Boolean).sort().join("\n"),
    distFiles: () => readdirSync(dist, { recursive: true })
      .map((f) => relative(dist, join(dist, String(f)))).sort().join("\n"),
  };
}
