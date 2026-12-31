import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";

/**
 * The profile page is a server component that opens a Supabase session
 * before it renders anything, so rendering it in jsdom means mocking the
 * whole server client — a lot of scaffolding to assert one element is
 * present. This reads the source instead.
 *
 * A weak test, deliberately: it cannot tell you the strip *works*, which
 * is `ProfileLists.test.tsx`'s job. It tells you the page still mounts it.
 * A component suite passing while the parent never mounted the component
 * is how a feature ships half-missing, and has already happened once here
 * (Explorer never passed `onSave`).
 */
const SOURCE = readFileSync(
  join(process.cwd(), "app", "(app)", "profile", "page.tsx"),
  "utf8"
);

describe("the profile page's lists strip", () => {
  it("is mounted", () => {
    expect(SOURCE).toContain("<ProfileLists");
  });

  it("is given the lists, fetched alongside the shelves", () => {
    expect(SOURCE).toContain("fetchListsFor(supabase, user.id)");
    expect(SOURCE).toContain("lists={lists}");
  });

  it("is told these shelves are the viewer's own, so it offers a first list", () => {
    expect(SOURCE).toMatch(/<ProfileLists[^>]*canEdit/);
  });

  it("does not take the page down with it when the query fails", () => {
    // Every other shelf query on this page is caught the same way: a
    // failed list fetch should thin the page out, not replace the profile
    // with an error.
    expect(SOURCE).toMatch(/fetchListsFor\(supabase, user\.id\)\.catch\(\(\) => \[\]\)/);
  });
});
