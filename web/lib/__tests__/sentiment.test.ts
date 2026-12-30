import { describe, expect, it } from "vitest";
import { ratingToChoice, ratingToPost, type RatingChoice } from "@/lib/compose";
import { onShelfLabel, SAVED_CONFIRMATION, SAVED_SHELF, wantLabel } from "@/lib/savedShelf";
import type { MediaKind } from "@/lib/media";

describe("ratingToChoice", () => {
  it("is the exact inverse of ratingToPost", () => {
    // If these two ever disagree, a post is shown as something other than
    // what its author said.
    for (const choice of ["love", "like", "dislike"] as RatingChoice[]) {
      const { rating } = ratingToPost(choice);
      expect(ratingToChoice(rating)).toBe(choice);
    }
  });

  it("has no sentiment for an unrated log", () => {
    expect(ratingToChoice(null)).toBeNull();
    expect(ratingToPost(null).rating).toBeNull();
  });

  it("uses the same thresholds as RatingChoice.init?(rating:) on iOS", () => {
    // Imports land values between the three the composer writes, so the
    // boundaries matter and have to match the other platform exactly.
    expect(ratingToChoice(5)).toBe("love");
    expect(ratingToChoice(4.5)).toBe("like");
    expect(ratingToChoice(3)).toBe("like");
    expect(ratingToChoice(2.9)).toBe("dislike");
    expect(ratingToChoice(1)).toBe("dislike");
    expect(ratingToChoice(0)).toBe("dislike");
  });
});

describe("the saved shelf's name", () => {
  it("never says watch for something you read or listen to", () => {
    // "Add to Watchlist" on a novel told readers, quietly, that this app
    // was built for films and they were a guest.
    expect(wantLabel("book")).toBe("Want to read");
    expect(wantLabel("album")).toBe("Want to listen");
    expect(wantLabel("movie")).toBe("Want to watch");
    expect(wantLabel("show")).toBe("Want to watch");
  });

  it("gives every kind a verb that fits it", () => {
    const kinds: MediaKind[] = ["movie", "show", "book", "album"];
    for (const kind of kinds) {
      expect(wantLabel(kind)).toMatch(/^Want to /);
    }
  });

  it("names the shelf after when, not what, because it holds all four", () => {
    expect(SAVED_SHELF).toBe("Up Next");
    expect(SAVED_SHELF.toLowerCase()).not.toContain("watch");
    expect(SAVED_SHELF.toLowerCase()).not.toContain("read");
  });

  it("agrees with itself across the place, the on-state, and the toast", () => {
    expect(onShelfLabel()).toContain(SAVED_SHELF);
    expect(SAVED_CONFIRMATION).toContain(SAVED_SHELF);
  });
});
