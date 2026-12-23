// requestFailure() against headless Chrome and a local server: only a
// picture the page cancelled itself is let pass.
//
//   node site/tests/request-failure-test.mjs   (needs Google Chrome)
import { createServer } from "node:http";
import { chromium } from "playwright-core";
import { requestFailure } from "./request-failure.mjs";

// /slow never answers, /drop closes the connection, /download is a file.
const server = createServer((req, res) => {
  if (req.url === "/slow") return;
  if (req.url === "/drop") return req.socket.destroy();
  if (req.url === "/download") res.setHeader("content-disposition", "attachment");
  res.end("<!doctype html><title>t</title>");
});
const listen = (s) => new Promise((ok) => s.listen(0, "127.0.0.1", () => ok(`http://127.0.0.1:${s.address().port}`)));
const base = await listen(server);
// An address nothing listens on.
const gone = createServer();
const refused = await listen(gone);
await new Promise((ok) => gone.close(ok));

const add = (tag, src) => [([tag, src]) => { const e = document.createElement(tag); e.src = src; e.id = "e"; document.body.append(e); }, [tag, src]];
// Each case fails one request; `pass` says whether it is let through.
const CASES = [
  ["a picture replaced before it arrived", true, async (p) => {
    await p.evaluate(...add("img", "/slow"));
    await p.evaluate(() => { document.getElementById("e").src = "data:,"; });
  }],
  ["a refused connection", false, (p) => p.evaluate(...add("img", refused + "/x"))],
  ["a dropped connection", false, (p) => p.evaluate(...add("img", "/drop"))],
  ["a script stopped on its way", false, async (p) => {
    await p.evaluate(...add("script", "/slow"));
    await p.evaluate(() => window.stop());
  }],
  ["a fetch the page aborted", false, (p) => p.evaluate(() => {
    const c = new AbortController();
    fetch("/slow", { signal: c.signal }).catch(() => {});
    setTimeout(() => c.abort(), 100);
  })],
  ["a link that turns into a download", false, (p) => p.evaluate(() => { location.href = "/download"; })],
];

let failures = 0;
let browser;
try {
  browser = await chromium.launch({ channel: "chrome", headless: true });
  for (const [name, pass, act] of CASES) {
    const page = await browser.newPage();
    await page.goto(base);
    const [request] = await Promise.all([page.waitForEvent("requestfailed", { timeout: 10000 }), act(page)]);
    const why = requestFailure(request);
    if ((why === null) !== pass) {
      failures++;
      console.error(`FAIL: ${name}: ${why ?? `let through (${request.failure()?.errorText})`}`);
    }
    await page.close();
  }
} finally {
  if (browser) await browser.close();
  server.closeAllConnections();
  server.close();
}
if (failures) {
  console.error(`request failures: ${failures} failure(s)`);
  process.exit(1);
}
console.log("request failures: ok");
