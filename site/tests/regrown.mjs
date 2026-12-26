// Waits until the mixer's sheet shows every change made to the panel so
// far. At least one of the changes made since the last wait on this page
// has to ask for a new page, or the wait times out; that each of several
// did is not checked. `step` names the wait in the error.
export async function regrown(page, step) {
  try {
    await page.waitForFunction(() => {
      const g = window.__floraMixer;
      if (g.shown !== g.asked || g.asked === (g.seen ?? 1)) return false;
      g.seen = g.asked;
      return true;
    }, null, { timeout: 120000 });
  } catch (cause) {
    throw new Error(`the sheet does not show the last change${step ? ` (${step})` : ""}; the mixer says "${await page.locator(".status").textContent()}"`, { cause });
  }
}
