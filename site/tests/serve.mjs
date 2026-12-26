// The site served for one test: the built site (vite preview), or its
// sources (dev: true, the dev server). The server runs in the test's own
// process, so it ends with the test however that ends, and no other run's
// server can answer in its place. `port` is the one given in the
// environment, if any; else a free one is taken. Resolves once the site's
// front page answers, and rejects with the reason when it does not.
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { createServer, preview } from "vite";
import { fetchRead } from "./fetch-read.mjs";

const SITE = join(dirname(fileURLToPath(import.meta.url)), "..");

export async function serve({ port, dev = false } = {}) {
  const at = { host: "127.0.0.1", port: Number(port || 0), strictPort: true };
  // "mpa": a file that is not there is a 404, as on Pages, not the front page.
  const site = { root: SITE, logLevel: "warn", appType: "mpa" };
  const server = dev
    ? await (await createServer({ ...site, server: at })).listen()
    : await preview({ ...site, preview: at });
  // The site's base, as Vite resolved it: each page is served only under
  // it, as on GitHub Pages.
  const url = `http://127.0.0.1:${server.httpServer.address().port}${server.config.base}`;
  const { status } = await fetchRead(url);
  if (status !== 200) {
    await server.close();
    throw new Error(`the server answers ${status} at ${url}${dev ? "" : " (is site/dist built?)"}`);
  }
  return { url, close: () => server.close() };
}
