import { render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { ProfileLists } from "@/components/ProfileLists";
import type { UserList } from "@/lib/lists";

function list(overrides: Partial<UserList> = {}): UserList {
  return {
    id: "list-1",
    ownerId: "viewer-1",
    title: "girls night",
    description: null,
    isPublic: true,
    createdAt: new Date("2026-12-01"),
    updatedAt: new Date("2026-12-01"),
    ...overrides
  };
}

describe("ProfileLists", () => {
  it("names the lists on the profile, each one a way in", () => {
    // A tester asked for lists as a new feature four months after they
    // shipped: the only way to them was an unlabelled glyph in a menu you
    // have to open first.
    render(
      <ProfileLists
        lists={[list(), list({ id: "list-2", title: "for when life sucks" })]}
        canEdit
      />
    );

    expect(screen.getByRole("link", { name: "girls night" }).getAttribute("href")).toBe(
      "/lists/list-1"
    );
    expect(
      screen.getByRole("link", { name: "for when life sucks" }).getAttribute("href")
    ).toBe("/lists/list-2");
  });

  it("invites a first one rather than showing an empty row", () => {
    render(<ProfileLists lists={[]} canEdit />);

    expect(screen.getByRole("link", { name: "Make one" }).getAttribute("href")).toBe(
      "/lists"
    );
    expect(screen.getByText(/Group your logs however you like/)).toBeDefined();
  });

  it("says nothing at all on a profile that is not yours and has none", () => {
    // An empty section with an invitation you cannot accept is worse than
    // no section.
    const { container } = render(<ProfileLists lists={[]} />);
    expect(container.textContent).toBe("");
  });
});
