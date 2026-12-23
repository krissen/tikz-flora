// A process that has asked a server for a file with fetchRead() ends by
// itself, though the server never closes the connection.
//
//   node site/tests/fetch-read-test.mjs
import { spawn } from "node:child_process";
import { createServer } from "node:http";

// An unread body of this size was measured to hold node; a much smaller or
// larger one did not.
const server = createServer((req, res) => res.end(Buffer.alloc(100000)));
server.keepAliveTimeout = 0;
await new Promise((ok) => server.listen(0, "127.0.0.1", ok));
const url = `http://127.0.0.1:${server.address().port}/`;

const helper = new URL("./fetch-read.mjs", import.meta.url).href;
const child = spawn(process.execPath, ["--input-type=module", "-e",
  `import { fetchRead } from ${JSON.stringify(helper)}; await fetchRead(${JSON.stringify(url)});`],
  { stdio: "inherit", timeout: 20000 });
const [code, signal] = await new Promise((ok) => child.on("exit", (...end) => ok(end)));
server.closeAllConnections();
server.close();
if (code !== 0) {
  console.error(`fetch read: FAIL: the process did not end by itself (code ${code}, signal ${signal})`);
  process.exit(1);
}
console.log("fetch read: ok");
