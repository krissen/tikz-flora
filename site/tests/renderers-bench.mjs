// The renderer bench (site/tools/renderers.html) in headless Chrome with
// the machine's GPU: prints its table and exits non-zero when it fails, or
// when the two renderers differ at more than 3% of inked samples.
//
//   node site/tests/renderers-bench.mjs [key=value ...]
//     keys as the page's form: mode, width, height, x0, x1, dpr, grow,
//     seed, settings, runs; e.g. dpr=1 settings=backdrop=dark
import { chromium } from "playwright-core";
import { serve } from "./serve.mjs";

const query = new URLSearchParams();
for (const arg of process.argv.slice(2)) {
  const i = arg.indexOf("=");
  if (i < 1) throw new Error(`expected key=value, got ${arg}`);
  query.set(arg.slice(0, i), arg.slice(i + 1));
}

const server = await serve({ port: process.env.BENCH_PORT, dev: true });
const url = `${server.url}tools/renderers.html?${query}`;
let browser, failed = false;
try {
  browser = await chromium.launch({ channel: "chrome", headless: true, args: ["--use-angle=metal", "--enable-gpu", "--ignore-gpu-blocklist"] });
  const page = await browser.newPage();
  const errors = [];
  page.on("pageerror", (e) => errors.push(String(e)));
  await page.goto(url);
  await page.waitForFunction(() => window.bench, null, { timeout: 300000 });
  const r = await page.evaluate(() => window.bench);
  if (r.error || errors.length) throw new Error(r.error ?? errors.join("; "));
  const rows = await page.$$eval("#results tr", (trs) => trs.map((tr) => [tr.cells[0]?.textContent ?? tr.querySelector("th").textContent, tr.querySelector("td").textContent]));
  const w = Math.max(...rows.map(([k]) => k.length));
  for (const [k, v] of rows) console.log(`${k.padEnd(w)}  ${v}`);
  if (r.differ > r.inked * 0.03) {
    console.error(`FAIL: the renderers differ at ${r.differ} of ${r.inked} inked samples`);
    failed = true;
  }
} catch (e) {
  console.error("FAIL: " + e.message);
  failed = true;
} finally {
  await browser?.close();
  await server.close();
}
process.exit(failed ? 1 : 0);
