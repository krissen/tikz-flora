// The base sweep on made-up files: every form an address takes (an HTML
// attribute, a compiled attribute, CSS url(), fetch, a string and a
// template literal), each with no suffix, a query and a fragment, and the
// bare "/" in an address's own context. Without the base the sweep must
// fail on each; with it, pass.
//
//   node site/tests/base-sweep-test.mjs
//
// SWEEP_UNDER_TEST, a path, runs another sweep instead of this repository's
// (to show this test fails on an earlier version).
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const SWEEP = process.env.SWEEP_UNDER_TEST || join(ROOT, "site/tests/base-sweep.mjs");
const BASE = "/tikz-flora/";
let failures = 0;
const check = (cond, msg) => { if (!cond) { failures++; console.error("FAIL: " + msg); } };

// Each form, with the suffixes an address carries, as (file, line).
const SUFFIXES = ["", "?way=x", "#credits"];
const forms = [];
for (const suffix of SUFFIXES) {
  forms.push(["index.html", `<a href="/href${suffix}">x</a>`, `/href${suffix}`]);
  forms.push(["index.html", `<img src="/src${suffix}">`, `/src${suffix}`]);
  forms.push(["style.css", `.a { background: url(/url${suffix}) }`, `/url${suffix}`]);
  forms.push(["app.js", `fetch("/fetch${suffix}");`, `/fetch${suffix}`]);
  forms.push(["app.js", `const a = "/string${suffix}";`, `/string${suffix}`]);
  forms.push(["app.js", "const b = `/template" + suffix + "`;", `/template${suffix}`]);
}
// The bare "/", where it is an address: an attribute, url(), fetch, and a
// compiled attribute.
forms.push(["index.html", '<a href="/">x</a>', "/"]);
forms.push(["index.html", '<a href="/?way=x">x</a>', "/?way=x"]);
forms.push(["index.html", '<a href="/#credits">x</a>', "/#credits"]);
forms.push(["style.css", ".a { background: url(/) }", "/"]);
forms.push(["app.js", 'fetch("/");', "/"]);
forms.push(["app.js", 'x = { href: "/" };', "/"]);

const work = mkdtempSync(join(tmpdir(), "base-sweep-test-"));
const write = (dir, files) => {
  const byFile = new Map();
  for (const [path, text] of files) byFile.set(path, (byFile.get(path) ?? "") + text + "\n");
  for (const [path, text] of byFile) {
    mkdirSync(join(dir, dirname(path)), { recursive: true });
    writeFileSync(join(dir, path), text);
  }
};
const sweep = (dir) => spawnSync(process.execPath, [SWEEP, "--base", BASE, "--dist", dir.split("/").pop()], { cwd: work, encoding: "utf8" });

try {
  // Without the base: every address is a finding.
  const bad = join(work, "bad");
  write(bad, forms.map(([file, line]) => [file, line]));
  const r = sweep(bad);
  const out = r.stdout + r.stderr;
  check(r.status === 1, `without the base the sweep passed: ${out}`);
  for (const [file, , address] of forms) {
    const lines = out.split("\n").map((line) => line.trim());
    check(lines.includes(`${file}: ${address}`), `the sweep did not catch ${address} in ${file}: ${out}`);
  }

  // With the base: none is.
  const good = join(work, "good");
  write(good, forms.map(([file, line]) => [file, line.replaceAll('"/', `"${BASE}`).replaceAll("url(/", `url(${BASE}`).replaceAll("`/", `\`${BASE}`)]));
  const g = sweep(good);
  check(g.status === 0, `with the base the sweep failed: ${g.stdout + g.stderr}`);

  // A bare "/" as a plain string is a separator, not an address.
  const separator = join(work, "separator");
  write(separator, [["app.js", 'const path = base + "/" + name; const parts = text.split("/");']]);
  const s = sweep(separator);
  check(s.status === 0, `a separator was taken for an address: ${s.stdout + s.stderr}`);
} finally {
  rmSync(work, { recursive: true, force: true });
}

if (failures) {
  console.error(`base-sweep-test: ${failures} failure(s)`);
  process.exit(1);
}
console.log("base-sweep-test: ok");
