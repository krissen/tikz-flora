// The base sweep: read the built dist/ and fail on every root-absolute
// address that lacks the base, whatever the file type.
//
//   node site/tests/base-sweep.mjs [--base BASE] [--dist DIR]
//
// The base is --base, or Vite's resolved configuration when it is left
// out; the directory is --dist, or the site's own dist/.
import { readdir, readFile } from "node:fs/promises";
import { dirname, join, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const SITE = join(dirname(fileURLToPath(import.meta.url)), "..");

let base;
let dist = join(SITE, "dist");
const args = process.argv.slice(2);
while (args.length) {
  const flag = args.shift();
  if (flag === "--base") base = args.shift();
  else if (flag === "--dist") dist = resolve(args.shift());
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

// Root-absolute addresses: HTML attribute values, CSS url(), fetch() and
// JS string/template literals that start with a single "/". A bare "/" is
// an address only in an address's own context (an attribute, url() or
// fetch()); as a plain string it is nearly always a separator
// (`base + "/" + path`), so the literal patterns ask for more than it.
const PATTERNS = [
  { re: /(?:href|src|action|poster|data|content)\s*=\s*["'](\/[^"']*)["']/g, bare: true },
  { re: /(?:href|src|action|poster|data):\s*["'`](\/[^"'`\s]*)["'`]/g, bare: true },
  { re: /url\(\s*["']?(\/[^)"'\s]*)/g, bare: true },
  { re: /fetch\(\s*["'`](\/[^"'`\s]*)/g, bare: true },
  { re: /["'](\/[^"'\s]+)["']/g, bare: false },
  { re: /`(\/[^`]+)`/g, bare: false },
];

// Strings that look like paths but are not addresses, each with its reason:
// - wasmoon's virtual filesystem mounts these device nodes in the worker.
// - the Node glue bundled with wasmoon fakes these environment paths.
// - the Lua page cache joins this file name to a directory (embedded
//   lua/flora/cache.lua: dir .. "/index.lua").
// - render.worker.js mounts the generator's Lua sources under this
//   virtual prefix inside wasmoon, never served over HTTP, and sets Lua's
//   package.path to another virtual path there.
// - pdf.js (bundled into the render chunk) scans a URL's hash for these
//   characters; the string is a set of separators, not an address.
const NON_ADDRESSES = new Set([
  "/dev", "/dev/", "/dev/null", "/dev/shm", "/dev/shm/tmp", "/dev/stderr", "/dev/stdin", "/dev/stdout", "/dev/tty", "/dev/tty1",
  "/home", "/home/web_user", "/proc", "/proc/self", "/proc/self/fd", "/tmp",
  "/index.lua",
  "/lua/flora/", "/lua/?.lua;",
  "/?#=",
]);

// An address: "/" itself, or a path of segments, with a query or a
// fragment after it (anything but whitespace).
function isAddress(url) {
  const path = url.split(/[?#]/)[0];
  if (path === "/") return true;
  return /^\/[A-Za-z0-9._~-]+(\/[A-Za-z0-9._~-]+)*\/?$/.test(path);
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
  for (const { re: pattern, bare } of PATTERNS) {
    pattern.lastIndex = 0;
    let m;
    while ((m = pattern.exec(text)) !== null) {
      if (m[1].startsWith(BASE)) continue;
      // A template literal is checked on its static part, before the
      // first interpolation.
      const staticPart = m[1].includes("${") ? m[1].split("${")[0] : m[1];
      if (!bare && staticPart === "/") continue; // a separator, not an address
      if (!isAddress(staticPart)) continue; // not an address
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
