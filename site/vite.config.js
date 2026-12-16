import { defineConfig } from "vite";
import { svelte } from "@sveltejs/vite-plugin-svelte";
import { relative, resolve } from "node:path";

// The mixer imports the generator's Lua straight from ../lua, so the site
// always runs the same code as the package. Each page is its own HTML
// entry, so only the mixer and the ornaments load the generator.
const PAGES = ["index", "mixer/index", "ornaments/index", "guide/index"];

// Where the site is published: this origin, under the base. The origin
// and the base together are the site's address, and the base is the one
// place the path is set.
export const SITE_ORIGIN = "https://krissen.github.io";

// Fills each page's own address into its HTML: %SITE_URL% is the site's
// address (origin and base) and %PAGE_URL% this page's (that and the
// page's path). canonical, og: and twitter: use them, so no address is
// written out in a page.
function addresses() {
  let base = "/";
  return {
    name: "site-addresses",
    configResolved(config) { base = config.base; },
    transformIndexHtml(html, ctx) {
      const site = SITE_ORIGIN + base;
      const page = site + relative(import.meta.dirname, ctx.filename).replace(/index\.html$/, "");
      return html.replaceAll("%SITE_URL%", site).replaceAll("%PAGE_URL%", page);
    },
  };
}

export default defineConfig({
  // The site is published under https://krissen.github.io/tikz-flora/,
  // so the base is the one place it is set.
  base: "/tikz-flora/",
  plugins: [svelte(), addresses()],
  server: { fs: { allow: [".."] } },
  worker: { format: "es" },
  // Bundle every dependency at startup. Vite scans only index.html by
  // default and never the workers, so a dependency found later (opening
  // another page, or a worker importing flora or wasmoon) re-bundles them
  // and fails requests in flight (504 Outdated Optimize Dep).
  optimizeDeps: {
    entries: PAGES.map((p) => `${p}.html`),
    include: ["@alpaca-software/web-flora", "@alpaca-software/web-flora/engine", "wasmoon", "pdfjs-dist"],
  },
  build: {
    outDir: "dist", assetsInlineLimit: 0, chunkSizeWarningLimit: 2000,
    rollupOptions: {
      input: Object.fromEntries(PAGES
        .map((p) => [p.replace("/index", ""), resolve(import.meta.dirname, `${p}.html`)])),
    },
  },
});
