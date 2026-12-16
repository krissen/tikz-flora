// Every URL the site uses is built through url() from the base Vite
// resolved (import.meta.env.BASE_URL), so the base lives in one place:
// in vite.config.js.
export function url(path) {
  const base = import.meta.env.BASE_URL.replace(/\/$/, "");
  return base + "/" + path.replace(/^\/+/, "");
}
