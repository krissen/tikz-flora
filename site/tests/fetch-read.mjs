// fetch for a test that only asks whether an address is served. The body is
// read to its end: an unread one of some size keeps its connection, and so
// node, alive for as long as the server holds it. A local preview is killed
// at the end of a run; a published site's server is not.
export async function fetchRead(url) {
  const r = await fetch(url);
  await r.arrayBuffer();
  return r;
}
