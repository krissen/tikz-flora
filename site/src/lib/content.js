// The page's own data, marked while it is fetched. The margin garden
// (margins.js) waits for it, bounded, before laying out: content that
// arrives after load and changes the page's height would otherwise get a
// second run of plants under the first.
let pending = 0;

export function contentPending(promise) {
  const root = document.documentElement;
  pending++;
  root.dataset.floraContent = "pending";
  return promise.finally(() => {
    pending--;
    if (pending === 0) delete root.dataset.floraContent;
  });
}
