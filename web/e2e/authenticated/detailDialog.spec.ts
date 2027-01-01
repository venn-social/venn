import { expect, test } from "@playwright/test";
import { hasAdminCredentials, seedOwnPost } from "../support/testUser";

/**
 * Opening a title from the feed, end to end.
 *
 * This is the only place the interception is actually proved. The route is
 * a folder name — `@modal/(..)media/[id]` — so nothing a unit test can
 * reach decides whether it fires; get the matcher wrong by one dot and the
 * app still builds, still navigates, and quietly shows the full page it
 * always did.
 *
 * Both halves matter, and they are the same URL:
 *   - arriving from the feed gives a dialog over the feed
 *   - arriving cold at that URL gives the page
 */
test.describe("a title opened from the feed", () => {
  test.skip(!hasAdminCredentials(), "Needs SUPABASE_SERVICE_ROLE_KEY.");

  test("opens over the feed and closes back onto it", async ({ page }) => {
    const { title } = await seedOwnPost();
    await page.goto("/feed");

    const cover = page.getByRole("link", { name: title }).first();
    await expect(cover).toBeVisible();
    await cover.click();

    // The URL is the open state — that is what makes it shareable and
    // survive a reload.
    await expect(page).toHaveURL(/\/media\//);
    const dialog = page.getByRole("dialog", { name: title });
    await expect(dialog).toBeVisible();
    await expect(dialog.getByRole("heading", { name: title })).toBeVisible();

    // The feed is still underneath rather than unmounted — the whole point
    // of the change.
    await expect(page.locator("article").first()).toBeAttached();

    await dialog.getByRole("button", { name: "Close" }).click();
    await expect(page).toHaveURL(/\/feed$/);
    await expect(page.getByRole("dialog")).toHaveCount(0);
  });

  test("escape closes it, the same way back does", async ({ page }) => {
    const { title } = await seedOwnPost();
    await page.goto("/feed");

    await page.getByRole("link", { name: title }).first().click();
    await expect(page.getByRole("dialog", { name: title })).toBeVisible();

    await page.keyboard.press("Escape");
    await expect(page).toHaveURL(/\/feed$/);
  });

  test("the same address loaded cold is the page, not a dialog", async ({ page }) => {
    const { title } = await seedOwnPost();
    await page.goto("/feed");

    await page.getByRole("link", { name: title }).first().click();
    const url = page.url();

    await page.goto(url);
    await expect(page.getByRole("heading", { name: title })).toBeVisible();
    await expect(page.getByRole("dialog")).toHaveCount(0);
  });
});
