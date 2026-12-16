// The push cases of the publish script (tools/site-publish.sh): the first
// publish with push, a commit without push followed by a push of the
// unchanged tree, a second publish with a change, gh-pages only on origin,
// origin ahead, branches gone apart, and a push origin refuses. Every case
// checks origin's tip and content. Nothing outside the test's own directory
// is touched: origin is a bare repository there, and the test refuses to run
// if the scratch repository's origin is not under it.
//
//   just test-site-push   (site/tests/publish-push.mjs; not part of test-site)
import { spawnSync } from "node:child_process";
import { chmodSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { world as makeWorld } from "./publish-world.mjs";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const SCRIPT = join(ROOT, "tools", "site-publish.sh");
let failures = 0;
const check = (cond, msg) => { if (!cond) { failures++; console.error("FAIL: " + msg); } };
const tail = (r) => (r.stdout + r.stderr).trim().split("\n").slice(-6).join("\n");
const says = (r, pattern) => pattern.test(r.stdout + r.stderr);

const work = mkdtempSync(join(tmpdir(), "site-publish-push-"));
// A path under the test's own directory, and nothing else.
const inside = (url) => resolve(url).startsWith(resolve(work) + "/");
const world = () => {
  const w = makeWorld(work, SCRIPT);
  const origin = w.git("remote", "get-url", "origin");
  if (!inside(origin)) {
    console.error(`publish-push: origin ${origin} is not under ${work}; refusing to run`);
    process.exit(1);
  }
  return w;
};

try {
  check(!inside("/tmp/elsewhere.git"), "a path outside the test's directory is taken as inside");

  {
    const w = world();
    // The first publish, pushed: origin gets the commit and the dist.
    let r = w.run("push");
    check(r.status === 0, `first push: exit ${r.status}: ${tail(r)}`);
    check(w.originTip() === w.localTip(), "first push: origin's tip is not the local one");
    check(w.originGit("show", "gh-pages:index.html") === '<a href="/tikz-flora/x">x</a>', "first push: origin's index.html is not the dist's");
    check(w.originGit("show", "gh-pages:.nojekyll") === "", "first push: origin has no empty .nojekyll");

    // A commit made without push, then pushed with an unchanged tree.
    writeFileSync(join(w.dist, "index.html"), '<a href="/tikz-flora/y">y</a>\n');
    r = w.run();
    check(r.status === 0, `commit without push: exit ${r.status}: ${tail(r)}`);
    const waiting = w.localTip();
    check(w.originTip() !== waiting, "commit without push: origin moved anyway");
    r = w.run("push");
    check(r.status === 0, `push of the unchanged tree: exit ${r.status}: ${tail(r)}`);
    check(w.originTip() === waiting, "push of the unchanged tree: origin's tip is not the waiting commit");
    check(w.originGit("show", "gh-pages:index.html") === '<a href="/tikz-flora/y">y</a>', "push of the unchanged tree: origin's index.html is not the new dist's");

    // A second publish with a change.
    writeFileSync(join(w.dist, "index.html"), '<a href="/tikz-flora/z">z</a>\n');
    r = w.run("push");
    check(r.status === 0, `second push: exit ${r.status}: ${tail(r)}`);
    check(w.originTip() === w.localTip(), "second push: origin's tip is not the local one");
    check(w.originGit("rev-list", "--count", "gh-pages") === "3", `second push: origin has ${w.originGit("rev-list", "--count", "gh-pages")} commits, not 3`);
    check(w.originGit("show", "gh-pages:index.html") === '<a href="/tikz-flora/z">z</a>', "second push: origin's index.html is not the new dist's");
  }

  {
    // gh-pages only on origin: the local branch starts from it, and a push
    // with nothing new says already published.
    const w = world();
    check(w.run("push").status === 0, "origin only: the first push failed");
    const tip = w.originTip();
    w.git("update-ref", "-d", "refs/heads/gh-pages");
    let r = w.run("push");
    check(r.status === 0, `origin only: exit ${r.status}: ${tail(r)}`);
    check(says(r, /exists only on origin/), `origin only: it does not say so: ${tail(r)}`);
    check(w.localTip() === tip, "origin only: the local branch did not start from origin's");
    check(w.originTip() === tip, "origin only: origin moved");
    r = w.run("push");
    check(says(r, /already published/), `origin only, nothing new: it does not say already published: ${tail(r)}`);
    check(w.originTip() === tip, "origin only, nothing new: origin moved");
  }

  {
    // Origin ahead: followed, then a change is pushed on top of it.
    const w = world();
    check(w.run("push").status === 0, "origin ahead: the first push failed");
    const ahead = w.commitOn("origin", w.originTip(), "A publish from elsewhere");
    let r = w.run("push");
    check(r.status === 0, `origin ahead: exit ${r.status}: ${tail(r)}`);
    check(w.localTip() === ahead, "origin ahead: the local branch did not follow origin's");
    check(w.originTip() === ahead, "origin ahead: origin moved");
    writeFileSync(join(w.dist, "index.html"), '<a href="/tikz-flora/y">y</a>\n');
    r = w.run("push");
    check(r.status === 0, `origin ahead, then a change: exit ${r.status}: ${tail(r)}`);
    check(w.originTip() === w.localTip(), "origin ahead, then a change: origin's tip is not the local one");
    check(w.originGit("rev-parse", "gh-pages^") === ahead, "origin ahead, then a change: the new commit's parent is not the followed one");
    check(w.originGit("show", "gh-pages:index.html") === '<a href="/tikz-flora/y">y</a>', "origin ahead, then a change: origin's index.html is not the new dist's");
  }

  {
    // Gone apart: refused, and origin unchanged.
    const w = world();
    check(w.run("push").status === 0, "gone apart: the first push failed");
    const base = w.originTip();
    w.commitOn("repo", base, "Here");
    const origin = w.commitOn("origin", base, "There");
    const local = w.localTip();
    const r = w.run("push");
    check(r.status === 1, `gone apart: exit ${r.status}, not 1: ${tail(r)}`);
    check(says(r, /gone apart/), `gone apart: it does not say so: ${tail(r)}`);
    check(w.originTip() === origin, "gone apart: origin changed");
    check(w.localTip() === local, "gone apart: the local branch changed");
    check(w.originGit("show", "gh-pages:index.html") === '<a href="/tikz-flora/x">x</a>', "gone apart: origin's content changed");
  }

  {
    // A push origin refuses: the script ends with an error and says it.
    const w = world();
    check(w.run("push").status === 0, "refused push: the first push failed");
    const tip = w.originTip();
    writeFileSync(join(w.origin, "hooks", "pre-receive"), "#!/bin/sh\nexit 1\n");
    chmodSync(join(w.origin, "hooks", "pre-receive"), 0o755);
    writeFileSync(join(w.dist, "index.html"), '<a href="/tikz-flora/y">y</a>\n');
    const r = w.run("push");
    check(r.status === 1, `refused push: exit ${r.status}, not 1: ${tail(r)}`);
    check(says(r, /origin refused the push/), `refused push: it does not say so: ${tail(r)}`);
    check(w.originTip() === tip, "refused push: origin moved");
    check(w.originGit("show", "gh-pages:index.html") === '<a href="/tikz-flora/x">x</a>', "refused push: origin's content changed");
  }
} finally {
  rmSync(work, { recursive: true, force: true });
}

if (failures) {
  console.error(`publish-push: ${failures} failure(s)`);
  process.exit(1);
}
console.log("publish-push: ok");
