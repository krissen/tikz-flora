// Every test of `just test-site` has a job in .github/workflows/site.yml:
// the workflow runs test-site-light whole and names each of the others, and
// nothing in it is switched off or allowed to fail.
//
//   node site/tests/workflow-test.mjs
import { readFileSync } from "node:fs";

const read = (path) => readFileSync(new URL(`../../${path}`, import.meta.url), "utf8");
const justfile = read("justfile"), workflow = read(".github/workflows/site.yml");
const recipe = justfile.match(/^test-site: test-site-light\n((?:(?: {4}.*)?\n)+)/m)?.[1];
const wanted = ["just test-site-light", ...(recipe ?? "").trim().split(/\n\s*/)];
// The commands no `run:` of the workflow has as a line of its own.
const unrun = (text) => wanted.filter((c) => !text.split("\n").some((l) => l.replace(/^\s*(- )?(run: )?/, "") === c));

const problems = unrun(workflow).map((c) => `no job runs: ${c}`);
if (!recipe) problems.push("justfile: test-site is not test-site-light and a list of tests");
for (const l of workflow.match(/^[\s-]*(if:.*\bfalse\b|continue-on-error:).*$/gm) ?? []) problems.push(`switched off or allowed to fail: ${l.trim()}`);
// Taken out of the workflow, or left in a comment, each one is missed.
for (const c of wanted)
  for (const text of [workflow.replaceAll(c, ""), workflow.replaceAll(c, `# ${c}`)])
    if (!unrun(text).includes(c)) problems.push(`not missed when it is taken out: ${c}`);
if (problems.length) {
  for (const p of problems) console.error("FAIL: " + p);
  process.exit(1);
}
console.log("workflow: ok");
