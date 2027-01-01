import { describe, expect, it } from "vitest";
import { type MediaRow, toMedia } from "@/lib/media";

function row(overrides: Partial<MediaRow> = {}): MediaRow {
  return {
    id: "m1",
    kind: "book",
    title: "Piranesi",
    year: 2020,
    primary_creator: "Susanna Clarke",
    cover_url: null,
    external_source: "openlibrary",
    external_id: "OL1W",
    ...overrides
  };
}

/**
 * The mapping boundary every surface goes through. Covers here rather than
 * at the `<img src>` sites on purpose — there are a dozen of those, and the
 * preference between a reader's picture and the catalog's belongs in one
 * place. Mirrors ios/Venn/Models/Media.swift's `init(row:)`.
 */
describe("toMedia", () => {
  it("resolves a reader's picture to a URL the browser can load", () => {
    // The database stores a path, not a URL, because a URL from a client is
    // unverifiable (see 20270101140000_cover_reports.sql). Something has to
    // turn it back into one, and this is the only place that does.
    const media = toMedia(row({ cover_path: "u1/m1-1.jpg" }));
    expect(media?.coverUrl).toBe(
      "http://localhost:54321/storage/v1/object/public/media-covers/u1/m1-1.jpg"
    );
  });

  it("prefers the reader's picture over the catalog's", () => {
    // Only ever set by report_cover(), and only when a human decided the
    // catalog's was wrong. That decision outranks the provider.
    const media = toMedia(
      row({ cover_url: "https://covers.example/ol.jpg", cover_path: "u1/m1-1.jpg" })
    );
    expect(media?.coverUrl?.includes("media-covers")).toBe(true);
  });

  it("falls back to the catalog's when there is no replacement", () => {
    const media = toMedia(row({ cover_url: "https://covers.example/ol.jpg" }));
    expect(media?.coverUrl).toBe("https://covers.example/ol.jpg");
  });

  it("keeps the path as well as the URL, so a surface can tell them apart", () => {
    expect(toMedia(row({ cover_path: "u1/m1-1.jpg" }))?.coverPath).toBe("u1/m1-1.jpg");
    expect(toMedia(row({ cover_url: "https://covers.example/ol.jpg" }))?.coverPath).toBeNull();
  });

  it("leaves a title with neither without a cover", () => {
    expect(toMedia(row())?.coverUrl).toBeNull();
  });

  it("still returns null for a kind this client does not know", () => {
    expect(toMedia(row({ kind: "podcast" as never }))).toBeNull();
  });
});
