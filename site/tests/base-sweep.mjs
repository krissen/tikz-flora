// The base sweep: read the built dist/ and fail on every root-absolute
// address that lacks the base, whatever the file type.
//
//   node site/tests/base-sweep.mjs [--base BASE] [--dist DIR]
//
// The base is --base, or Vite's resolved configuration when it is left
// out; the directory is --dist, or the site's own dist/.
import { readdir, readFile } from "node:fs/promises";
import { dirname, join, relative } from "node:path";
import { fileURLToPath } from "node:url";

const SITE = join(dirname(fileURLToPath(import.meta.url)), "..");

let base;
let dist = join(SITE, "dist");
const args = process.argv.slice(2);
while (args.length) {
  const flag = args.shift();
  if (flag === "--base") base = args.shift();
  else if (flag === "--dist") dist = join(process.cwd(), args.shift());
  else {
    console.error(`base-sweep: unknown argument ${flag}`);
    process.exit(2);
  }
}
const DIST = dist;

// The base: --base, or the base Vite resolved from vite.config.js
// (imported as a module, not read out of the file text).
let BASE = base;
if (BASE === undefined) {
  const { default: viteConfig } = await import("../vite.config.js");
  BASE = viteConfig.base;
}

// Root-absolute addresses: HTML attribute values, CSS url() and JS
// string/template literals that start with a single "/".
const PATTERNS = [
  /(?:href|src|action|poster|data|content)\s*=\s*["'](\/[^"']*)["']/g,
  /url\(\s*["']?(\/[^)"'\s]*)/g,
  /["'](\/[^"'\s]*)["']/g,
  /`(\/[^`]*)`/g,
];

// Strings that look like paths but are not addresses, each with its reason:
// - wasmoon's virtual filesystem mounts these device nodes in the worker.
// - the Node glue bundled with wasmoon fakes these environment paths.
// - the Lua page cache joins this file name to a directory (embedded
//   lua/flora/cache.lua: dir .. "/index.lua").
// - render.worker.js mounts the generator's Lua sources under this
//   virtual prefix inside wasmoon, never served over HTTP.
const NON_ADDRESSES = new Set([
  "/dev", "/dev/", "/dev/null", "/dev/shm", "/dev/shm/tmp", "/dev/stderr", "/dev/stdin", "/dev/stdout", "/dev/tty", "/dev/tty1",
  "/home", "/home/web_user", "/proc", "/proc/self", "/proc/self/fd", "/tmp",
  "/index.lua",
  "/lua/flora/",
]);

// A path: "/", segments separated by "/", with a trailing "/" allowed.
function isPathLike(url) {
  return /^\/[A-Za-z0-9._~-]+(\/[A-Za-z0-9._~-]+)*\/?$/.test(url);
}

async function walk(dir) {
  const out = [];
  for (const entry of await readdir(dir, { withFileTypes: true })) {
    const p = join(dir, entry.name);
    if (entry.isDirectory()) out.push(...await walk(p));
    else out.push(p);
  }
  return out;
}

// The pdf.js worker bundle holds Node, pdf.js and Lua code, not URLs.
const isPdfWorkerBundle = (file) => /^pdf\.worker/.test(file.split("/").pop());

const allFiles = await walk(DIST);
const files = allFiles.filter((file) => !isPdfWorkerBundle(file));
const bad = [];
for (const file of files) {
  const textBuf = await readFile(file);
  if (textBuf.includes(0)) continue; // binary file
  const text = textBuf.toString("utf8");
  const rel = relative(DIST, file);
  for (const pattern of PATTERNS) {
    pattern.lastIndex = 0;
    let m;
    while ((m = pattern.exec(text)) !== null) {
      if (m[1].startsWith(BASE)) continue;
      // A template literal is checked on its static part, before the
      // first interpolation.
      const staticPart = m[1].includes("${") ? m[1].split("${")[0] : m[1];
      if (!isPathLike(staticPart)) continue; // not an address
      if (NON_ADDRESSES.has(m[1]) || NON_ADDRESSES.has(staticPart)) continue;
      bad.push(`${rel}: ${m[1]}`);
    }
  }
}
if (bad.length) {
  console.error("base-sweep: FAIL");
  for (const line of bad) console.error(`  ${line}`);
  process.exit(1);
}
console.log(`base-sweep: ok (${files.length} files scanned)`);
