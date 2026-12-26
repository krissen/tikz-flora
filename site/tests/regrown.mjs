// Waits until the mixer's sheet shows every change made to the panel so
// far. A change has to have been made since the last wait on this page: a
// control that asks for no new page fails here by timing out.
export async function regrown(page) {
  try {
    await page.waitForFunction(() => {
      const g = window.__floraMixer;
      if (g.shown !== g.asked || g.asked === (g.seen ?? 1)) return false;
      g.seen = g.asked;
      return true;
    }, null, { timeout: 120000 });
  } catch (cause) {
    throw new Error(`the sheet does not show the last change; the mixer says "${await page.locator(".status").textContent()}"`, { cause });
  }
}
