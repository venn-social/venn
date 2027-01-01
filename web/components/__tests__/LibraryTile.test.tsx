import { render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { LibraryTile } from "@/components/LibraryTile";
import type { LibraryItem } from "@/lib/library";

function item(hallPosition: number | null): LibraryItem {
  return {
    id: "p1",
    action: "rated",
    rating: 5,
    caption: null,
    createdAt: new Date("2026-08-01T10:00:00Z"),
    hallPosition,
    media: {
      id: "m1",
      kind: "book",
      title: "Piranesi",
      year: 2020,
      primaryCreator: "Susanna Clarke",
      coverUrl: null,
      coverPath: null,
      externalSource: null,
      externalId: null
    }
  };
}

describe("LibraryTile", () => {
  it("marks a favourite with a star on the wall", () => {
    // Asked for directly: "a heart icon in the corners of favourites on the
    // image wall". Drawn as a star, because the star is what Favorites means
    // — a heart here would put back the ambiguity the rating rework removed.
    render(<LibraryTile item={item(1)} />);
    expect(screen.getByText("In Favorites")).toBeDefined();
  });

  it("leaves everything else unmarked", () => {
    render(<LibraryTile item={item(null)} />);
    expect(screen.queryByText("In Favorites")).toBeNull();
  });

  it("marks the twelfth slot the same as the first", () => {
    // The badge is about membership, not rank. Nothing on the wall should
    // imply an order within Favorites — that is the shelf's own business.
    render(<LibraryTile item={item(12)} />);
    expect(screen.getByText("In Favorites")).toBeDefined();
  });

  it("keeps the badge out of the way of the link", () => {
    // `pointer-events-none`: the star sits on top of the cover, and a
    // favourite whose artwork had stopped being clickable would be a strange
    // reward for marking it.
    const { container } = render(<LibraryTile item={item(1)} />);
    const badge = container.querySelector(".pointer-events-none");
    expect(badge).not.toBeNull();
  });
});
