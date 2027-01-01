import { render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { LibraryStats } from "@/components/LibraryStats";
import { STATS_MINIMUM } from "@/lib/libraryStats";
import type { LibraryItem } from "@/lib/library";
import type { MediaKind } from "@/lib/media";

let seq = 0;

function item(kind: MediaKind, rating: number | null = null): LibraryItem {
  seq += 1;
  return {
    id: `p${seq}`,
    action: rating === null ? "logged" : "rated",
    rating,
    caption: null,
    createdAt: new Date("2026-06-01T00:00:00Z"),
    hallPosition: null,
    media: {
      id: `m${seq}`,
      kind,
      title: `Title ${seq}`,
      year: 2020,
      primaryCreator: null,
      coverUrl: null,
      coverPath: null,
      externalId: null,
      externalSource: null
    }
  };
}

describe("LibraryStats", () => {
  it("leads with how many there are", () => {
    render(<LibraryStats items={[item("movie"), item("movie"), item("book"), item("book")]} />);

    expect(screen.getByText("4")).toBeDefined();
    expect(screen.getByText("in all")).toBeDefined();
  });

  it("names each kind for anyone who cannot see the glyph", () => {
    render(<LibraryStats items={[item("movie"), item("movie"), item("book"), item("album")]} />);

    expect(screen.getByText("Movies")).toBeDefined();
    expect(screen.getByText("Books")).toBeDefined();
    expect(screen.getByText("Albums")).toBeDefined();
  });

  it("says what the shelf mostly amounts to", () => {
    render(<LibraryStats items={Array.from({ length: 6 }, () => item("movie", 4))} />);

    expect(screen.getByText("Mostly worth it")).toBeDefined();
  });

  it("renders nothing over a shelf too small to summarise", () => {
    const { container } = render(
      <LibraryStats items={Array.from({ length: STATS_MINIMUM - 1 }, () => item("movie"))} />
    );

    expect(container.innerHTML).toBe("");
  });

  it("drops the verdicts row for a shelf with no verdicts", () => {
    // A watchlist: four things, nothing rated. Every mark would be a zero,
    // which is a row of five glyphs saying nothing.
    render(<LibraryStats items={Array.from({ length: 4 }, () => item("book"))} />);

    // The marks carry their tier in the accessible name, so their absence
    // is what is asserted rather than the absence of a number — with four
    // books the total and the kind count are both "4".
    expect(screen.queryByText("Worth It")).toBeNull();
    expect(screen.queryByText("Don't Miss It")).toBeNull();
    expect(screen.getByText("Books")).toBeDefined();
  });
});
