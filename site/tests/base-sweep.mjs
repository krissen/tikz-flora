// The base sweep: read the built dist/ and fail on every root-absolute
// address that lacks the base, whatever the file type. The base is read
// from vite.config.js, so the base stays the one source.
import { readdir, readFile } from "node:fs/promises";
import { dirname, join, relative } from "node:path";
import { fileURLToPath } from "node:url";

const SITE = join(dirname(fileURLToPath(import.meta.url)), "..");
const DIST = join(SITE, "dist");

const configText = await readFile(join(SITE, "vite.config.js"), "utf8");
const match = configText.match(/base:\s*["']([^"']+)["']/);
if (!match) {
  console.error("base-sweep: no base in vite.config.js");
  process.exit(1);
}
const BASE = match[1];

// Root-absolute addresses: HTML attribute values, CSS url() and JS
// string/template literals that start with a single "/".
const PATTERNS = [
  /(?:href|src|action|poster|data|content)\s*=\s*["'](\/[^"']*)["']/g,
  /url\(\s*["']?(\/[^)"'\s]*)/g,
  /["'](\/[^"'\s]*)["']/g,
  /`(\/[^`]*)`/g,
];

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

// The pdf.js and render worker bundles hold Node, pdf.js and Lua code,
// not URLs.
const isVendorBundle = (file) => {
  const base = file.split("/").pop();
  return /^pdf\.worker/.test(base) || /^render\.worker/.test(base);
};

const allFiles = await walk(DIST);
const files = allFiles.filter((file) => !isVendorBundle(file));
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
      if (isPathLike(staticPart)) bad.push(`${rel}: ${m[1]}`);
    }
  }
}
if (bad.length) {
  console.error("base-sweep: FAIL");
  for (const line of bad) console.error(`  ${line}`);
  process.exit(1);
}
console.log(`base-sweep: ok (${files.length} files scanned)`);
