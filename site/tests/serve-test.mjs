// The tests' own server (serve.mjs): two at once get a port each, a taken
// port is an error rather than the other server's site, a file that is not
// there is a 404, and a test that is killed leaves no server behind.
//
//   node site/tests/serve-test.mjs   (after a build)
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { once } from "node:events";
import { fetchRead } from "./fetch-read.mjs";
import { serve } from "./serve.mjs";

const [a, b] = [await serve(), await serve()];
assert.notEqual(a.url, b.url);
assert.equal((await fetchRead(a.url + "img/none.jpg")).status, 404);
await assert.rejects(serve({ port: new URL(a.url).port }), /already in use/);
await Promise.all([a.close(), b.close()]);
await assert.rejects(fetchRead(a.url), "a closed server still answers");

const child = spawn(process.execPath, ["--input-type=module", "-e",
  `import { serve } from ${JSON.stringify(new URL("./serve.mjs", import.meta.url).href)};
   console.log((await serve()).url); setInterval(() => {}, 1000);`], { stdio: ["ignore", "pipe", "inherit"], timeout: 60000 });
const [out] = await once(child.stdout, "data");
const url = String(out).trim();
assert.equal((await fetchRead(url)).status, 200);
child.kill("SIGKILL");
await once(child, "exit");
await assert.rejects(fetchRead(url), "a killed test leaves its server behind");
console.log("serve: ok");
