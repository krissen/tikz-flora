// Faults put into a copy of the site, to see that the browser tests' waits
// notice them: each one is built and its test run, which must fail with
// the message expected. Not part of test-site: every fault costs up to a
// whole run of its test.
//
//   node site/tests/faults.mjs                 every fault, one at a time
//   node site/tests/faults.mjs winter dials    these faults
//   node site/tests/faults.mjs --tests DIR ... with the tests of another
//                                              version of site/tests
//
// `test` runs on a site whose `file` has `from` (a string found once) as
// `to`; `expect` matches what it prints. Without `expect` the test must
// pass: the page is slow there, not wrong.
import { spawn, spawnSync } from "node:child_process";
import { cpSync, mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "../..");
const MIXER = "src/lib/Mixer.svelte", MARGINS = "src/lib/margins.js";
// The page asked for when `when` holds never reaches the sheet, and the
// status goes on saying that the last one has grown.
const dropped = (when) => [
  [MIXER, `status = "Growing…";`, `if (!(${when})) status = "Growing…";`],
  [MIXER, "await show(out, canvas, frame.clientWidth);", `if (${when}) { busy = false; return; }\n      await show(out, canvas, frame.clientWidth);`],
];
// The garden's first layout comes late in windows narrower than `width`.
const late = (width) => [MARGINS, "whenContent(() => { laid = true; build(); });", `whenContent(() => win.setTimeout(() => { laid = true; build(); }, win.innerWidth < ${width} ? 3000 : 0));`];
// The wait named `step` ran out while the mixer said that it had grown its
// page: on a page that is only slow it says "Growing…", or another wait runs
// out first.
const waited = (step) => new RegExp(`the sheet does not show the last change \\(${step}\\); the mixer says "Grown in`);

const FAULTS = {
  // The mixer's sheet, e2e.mjs and pattern-keys.mjs.
  flora: { test: "e2e", edits: [[MIXER, `pattern.name = "kikko"; changed(); }}`, `pattern.name = "kikko"; if (k === "geometry") changed(); }}`]], expect: waited("back to Flora") },
  retained: { test: "e2e", edits: dropped(`expression === "flora" && pattern.name && mix.leaves === 0 && mix.gyps !== 0`), expect: waited("Flora with a retained pattern") },
  seed: { test: "e2e", edits: dropped("seed === 123"), expect: waited("seed typed") },
  winter: { test: "e2e", edits: [[MIXER, "    spin = 0;\n    changed();", "    spin = 0;\n    if (COLOURWAYS[i]?.key !== \"winter\") changed();"]], expect: waited("Winter") },
  key: { test: "pattern-keys", edits: dropped(`grows.asked === 2 && pattern.name === "celtic_knot"`), expect: waited("ends at its default") },
  // The home page's viewer, e2e.mjs.
  resize: { test: "e2e", edits: [[MARGINS, "      if (!laid) return;", "      if (!laid || doc.querySelector(\"dialog[open]\")) return;"]], expect: /not laid out again at 1400 px/ },
  zoom: { test: "e2e", edits: [["src/lib/Lightbox.svelte", "scroller.scrollTop += z.top + fy * z.height - py;", ""]], expect: /^(?![^]*(show the large copy|zoom to full size))[^]*does not keep the clicked point/ },
  // The margin garden, margins-e2e.mjs.
  together: { test: "margins-e2e", edits: [[MARGINS, "const TOGETHER_MS = 1200;", "const TOGETHER_MS = 0;"]], expect: /a margin grows while the other/ },
  apart: { test: "margins-e2e", edits: [[MARGINS, "      together = true;\n    }", "      together = true;\n    }\n    if (runs.some((r) => !r.side.mirror && r.u > 0) === false) runs = runs.filter((r) => !r.side.mirror);"]], expect: /do not start growing together/ },
  slowworker: { test: "margins-e2e", edits: [["src/lib/margins.worker.js", "    tileFor(e.data).then(", "    if (e.data.mirror && e.data.rows) for (const t = performance.now(); performance.now() - t < 1500;);\n    tileFor(e.data).then("]] },
  slowgrowth: { test: "margins-e2e", edits: [[MARGINS, "slow: 200, catch: 2, top: 900,", "slow: 20, catch: 2, top: 20,"]], expect: /the top corners are bare after 4 s/ },
  narrow: { test: "margins-e2e", edits: [["src/lib/Shell.svelte", "@media (min-width: 1200px)", "@media (min-width: 1000px)"], late(1200)], expect: /too narrow to inset the tool/ },
  phone: { test: "margins-e2e", edits: [[MARGINS, "      if (m < MIN_MARGIN) continue;", "      if (m < 1) continue;"], late(400)], expect: /phone: margins under/ },
  dials: { test: "margins-e2e", edits: [["src/lib/dials.js", `  root.element.dataset.floraUi = "";`, ""]], expect: /dials: the margins with the panel open/ },
  uncached: { test: "margins-e2e", edits: [["src/lib/margins.worker.js", "store?.().catch(() => {});", ""]], expect: /grew its plant again, with 0 tiles kept/ },
  slowcache: { test: "margins-e2e", edits: [["src/lib/margins.worker.js", "store?.().catch(() => {});", "setTimeout(() => store?.().catch(() => {}), 3000);"]] },
};

const args = process.argv.slice(2);
const other = args[0] === "--tests" ? resolve(args.splice(0, 2)[1]) : null;
for (const name of args) if (!FAULTS[name]) throw new Error(`no fault ${name}; there are ${Object.keys(FAULTS).join(", ")}`);
let missed = 0;
for (const name of args.length ? args : Object.keys(FAULTS)) {
  const { test, edits, expect } = FAULTS[name];
  const dir = mkdtempSync(join(tmpdir(), `site-fault-${name}-`));
  try {
    const site = join(dir, "site");
    cpSync(join(ROOT, "site"), site, { recursive: true, filter: (f) => !/\/site\/(node_modules|dist)$/.test(f) });
    symlinkSync(join(ROOT, "site/node_modules"), join(site, "node_modules"));
    for (const d of ["lua", "tex", "tools"]) cpSync(join(ROOT, d), join(dir, d), { recursive: true });
    if (other) cpSync(other, join(site, "tests"), { recursive: true });
    for (const [file, from, to] of edits) {
      const text = readFileSync(join(site, file), "utf8");
      if (text.split(from).length !== 2) throw new Error(`${name}: ${file} does not hold this once: ${from}`);
      writeFileSync(join(site, file), text.replace(from, () => to));
    }
    const built = spawnSync("npx", ["vite", "build", "--logLevel", "warn"], { cwd: site, encoding: "utf8" });
    if (built.status !== 0) throw new Error(`${name}: the build failed\n${built.stderr}`);
    const run = spawn(process.execPath, [join(site, `tests/${test}.mjs`)], { cwd: dir, stdio: ["ignore", "ignore", "pipe"], timeout: 1800000 });
    let said = "";
    for await (const text of run.stderr) said += text;
    if (run.exitCode === null && run.signalCode === null) await new Promise((r) => run.on("exit", r));
    const ok = expect ? run.exitCode !== 0 && expect.test(said) : run.exitCode === 0;
    if (!ok) missed++;
    console.log(`${ok ? "ok    " : "MISSED"} ${name}: ${test} exits with ${run.exitCode ?? run.signalCode}`);
    if (!ok || other) console.log(said.trim().split("\n").filter((l) => /FAIL|Error/.test(l)).map((l) => `       ${l.slice(0, 300)}`).join("\n"));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}
process.exit(missed ? 1 : 0);
