import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";

/**
 * The interception is a folder name.
 *
 * `app/(app)/feed/@modal/(..)media/[id]/page.tsx` is the whole mechanism:
 * `@modal` is the slot, `(..)` is the matcher, and `media/[id]` is the
 * route being intercepted. Nothing that runs in jsdom can see any of it,
 * and every way of getting it wrong — one dot too many, a missing
 * `default`, a layout that forgets the slot — leaves an app that builds,
 * navigates, and silently shows the old full page.
 *
 * So this checks the shape on disk. It is deliberately weak: whether the
 * dialog *behaves* is `DetailDialog.test.tsx`'s job, and whether the
 * interception actually fires is proved in the browser by
 * `e2e/authenticated/detailDialog.spec.ts`. This is the cheap guard that
 * catches a rename.
 */
const APP = join(process.cwd(), "app", "(app)");
const SLOT = join(APP, "feed", "@modal");

describe("the feed's detail modal", () => {
  it("intercepts /media/[id] one segment above the feed", () => {
    // `(..)` rather than `(.)`: a slot is not a segment, so `media` is one
    // level up from `feed` despite being two folders away.
    expect(existsSync(join(SLOT, "(..)media", "[id]", "page.tsx"))).toBe(true);
  });

  it("has a default for when nothing is open", () => {
    // Without it, a reload of any feed URL that does not fill the slot is
    // a 404 rather than a plain feed.
    expect(existsSync(join(SLOT, "default.tsx"))).toBe(true);
    expect(readFileSync(join(SLOT, "default.tsx"), "utf8")).toContain("return null");
  });

  it("is rendered by a layout that takes the slot", () => {
    const layout = readFileSync(join(APP, "feed", "layout.tsx"), "utf8");
    expect(layout).toContain("modal");
    expect(layout).toContain("{modal}");
  });

  it("shows the same content the page shows", () => {
    // The reason `MediaDetail` was extracted. A modal that re-implemented
    // the page would drift from it by the second section.
    const intercepted = readFileSync(join(SLOT, "(..)media", "[id]", "page.tsx"), "utf8");
    const page = readFileSync(join(APP, "media", "[id]", "page.tsx"), "utf8");

    expect(intercepted).toContain("<MediaDetail id={id} />");
    expect(intercepted).toContain("<DetailDialog");
    expect(page).toContain("<MediaDetail id={id} />");
    expect(page).not.toContain("DetailDialog");
  });
});
