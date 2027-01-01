import { describe, expect, it } from "vitest";
import { COVER_MAX_DIMENSION, CoverUnreadableError, coverTargetSize, prepareCover } from "@/lib/coverImage";

/**
 * The pure half of the re-encode. The canvas half needs a browser — Playwright
 * exercises it end to end — so what is pinned here is the rule about size and
 * the refusal when nothing can decode the file at all.
 *
 * Mirrors ios/VennTests/Utils/AvatarImageTests.swift, which tests the same
 * rule for the same reason on the other platform.
 */
describe("coverTargetSize", () => {
  it("leaves something already small enough alone", () => {
    expect(coverTargetSize(800, 1200)).toEqual({ width: 800, height: 1200 });
  });

  it("scales the longest side down to the budget", () => {
    expect(coverTargetSize(2400, 3600)).toEqual({ width: 800, height: 1200 });
  });

  it("scales by the longest side whichever side that is", () => {
    // A landscape still of a film, say, rather than a portrait book jacket.
    expect(coverTargetSize(3600, 2400)).toEqual({ width: 1200, height: 800 });
  });

  it("never rounds a side away to nothing", () => {
    const { width, height } = coverTargetSize(12_000, 1);
    expect(width).toBe(COVER_MAX_DIMENSION);
    expect(height).toBe(1);
  });
});

describe("prepareCover", () => {
  it("refuses a file nothing can decode rather than uploading it blind", async () => {
    // jsdom has no createImageBitmap, which is the path this takes here; in a
    // browser the same error comes from a decode that actually failed. Either
    // way nothing reaches the bucket.
    const file = new File([new Uint8Array(8)], "notes.pdf", { type: "application/pdf" });
    await expect(prepareCover(file)).rejects.toBeInstanceOf(CoverUnreadableError);
  });
});
