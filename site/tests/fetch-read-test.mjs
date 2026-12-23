// A process that has asked a server for a file with fetchRead() ends by
// itself, though the server never closes the connection.
//
//   node site/tests/fetch-read-test.mjs
import { spawn } from "node:child_process";
import { createServer } from "node:http";

// An unread body holds node only within a window of sizes (measured: 70 000
// and 100 000 bytes did, 40 000 and 200 000 did not), and another Node
// version may move it. So several sizes are tried, and a bare fetch() beside
// them must be held at one at least, or this test no longer tests anything.
const SIZES = [70000, 100000, 150000];
const server = createServer((req, res) => res.end(Buffer.alloc(Number(req.url.slice(1)))));
server.keepAliveTimeout = 0;
await new Promise((ok) => server.listen(0, "127.0.0.1", ok));
const base = `http://127.0.0.1:${server.address().port}/`;

const helper = new URL("./fetch-read.mjs", import.meta.url).href;
// Asks for one file in a process of its own, which is killed if it stays.
const ask = (name, size) => new Promise((ok) => {
  const child = spawn(process.execPath, ["--input-type=module", "-e",
    `import { fetchRead } from ${JSON.stringify(helper)}; await ${name}(${JSON.stringify(base + size)}); console.log("answered");`],
    { stdio: ["ignore", "pipe", "inherit"], timeout: 8000 });
  let out = "";
  child.stdout.on("data", (d) => { out += d; });
  child.on("close", (code, signal) => ok({ size, code, signal, answered: out.includes("answered") }));
});
const [read, bare] = await Promise.all(["fetchRead", "fetch"].map((name) => Promise.all(SIZES.map((size) => ask(name, size)))));
server.closeAllConnections();
server.close();

const failed = read.filter((r) => r.code !== 0)
  .map((r) => `${r.size} bytes: the process did not end by itself (code ${r.code}, signal ${r.signal})`);
if (!bare.some((r) => r.answered && r.signal)) failed.push(`no unread body of ${SIZES.join(", ")} bytes holds node: this test no longer tests the fault`);
if (failed.length) {
  for (const f of failed) console.error("fetch read: FAIL: " + f);
  process.exit(1);
}
console.log(`fetch read: ok (a bare fetch is held at ${bare.filter((r) => r.signal).map((r) => r.size).join(", ")} bytes)`);
