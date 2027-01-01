import { describe, expect, it, vi } from "vitest";
import { publicObjectUrl } from "@/lib/storage";

/**
 * The URL shape the Supabase client would have built, built without one.
 * vitest.config.ts sets NEXT_PUBLIC_SUPABASE_URL to the local stack.
 */
describe("publicObjectUrl", () => {
  it("builds the public-object route", () => {
    expect(publicObjectUrl("media-covers", "u1/m1.jpg")).toBe(
      "http://localhost:54321/storage/v1/object/public/media-covers/u1/m1.jpg"
    );
  });

  it("keeps the folder separator and encodes within segments", () => {
    // The first path component is the uploader's uid and is what the bucket
    // policy splits on — encoding the slash itself would break that check.
    expect(publicObjectUrl("media-covers", "u1/a b.jpg")).toBe(
      "http://localhost:54321/storage/v1/object/public/media-covers/u1/a%20b.jpg"
    );
  });

  it("does not double the slash when the base has a trailing one", () => {
    vi.stubEnv("NEXT_PUBLIC_SUPABASE_URL", "https://x.supabase.co/");
    expect(publicObjectUrl("media-covers", "u1/m1.jpg")).toBe(
      "https://x.supabase.co/storage/v1/object/public/media-covers/u1/m1.jpg"
    );
    vi.unstubAllEnvs();
  });

  it("returns null for an empty path rather than a URL to the bucket root", () => {
    expect(publicObjectUrl("media-covers", "")).toBeNull();
  });

  it("returns null rather than throwing when the env var is missing", () => {
    // A cover is not worth taking a page down for; the provider's own
    // cover_url is usually right there.
    vi.stubEnv("NEXT_PUBLIC_SUPABASE_URL", "");
    expect(publicObjectUrl("media-covers", "u1/m1.jpg")).toBeNull();
    vi.unstubAllEnvs();
  });
});
