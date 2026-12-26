// Every picture and film the home page and the guide name is served: the
// images, the large copies behind them, the video and the link preview.
// `just site-bake-pictures` makes them, and CI takes the published site's,
// so a page can name one that is not there yet; it is named here.
//
//   node site/tests/pictures.mjs
import { chromium } from "playwright-core";
import { fetchRead } from "./fetch-read.mjs";
import { serve } from "./serve.mjs";

const server = await serve({});
const missing = [];
let asked = 0, browser;
try {
  browser = await chromium.launch({ channel: "chrome", headless: true });
  const page = await browser.newPage();
  for (const path of ["", "guide/"]) {
    await page.goto(server.url + path);
    await page.waitForSelector("img", { state: "attached" });
    const named = await page.evaluate(() => [
      ...[...document.querySelectorAll("img, video")].flatMap((e) => [e.src, e.poster]),
      ...[...document.querySelectorAll("a")].map((e) => e.href),
      ...[...document.querySelectorAll("meta[property='og:image']")].map((e) => location.origin + new URL(e.content).pathname),
    ].filter((u) => /\/(img|media)\//.test(u ?? "")));
    if (!named.length) missing.push(`/${path} names no picture`);
    for (const url of new Set(named)) {
      asked++;
      const { status } = await fetchRead(url);
      if (status !== 200) missing.push(`/${path} names ${new URL(url).pathname}, which answers ${status}`);
    }
  }
} finally {
  await browser?.close();
  await server.close();
}
if (missing.length) {
  for (const m of missing) console.error("FAIL: " + m);
  console.error("pictures: just site-bake-pictures makes them; CI has them once they are published");
  process.exit(1);
}
console.log(`pictures: ok (${asked})`);
