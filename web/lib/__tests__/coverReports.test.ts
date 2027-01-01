import { describe, expect, it, vi } from "vitest";
import {
  COVER_MAX_BYTES,
  CoverTooLargeError,
  coverUploadPath,
  isCoverCandidate,
  reportCover,
  uploadCoverReplacement
} from "@/lib/coverReports";

/**
 * The adoption rule itself — whether a replacement becomes the cover — is
 * the database's, and is covered by supabase/tests/cover_reports_test.sql.
 * What is worth testing here is the half the client owns: where an upload
 * lands, what it refuses to send, and that the RPC is called with the three
 * arguments it declares.
 */

function file(type: string, size: number): File {
  const blob = new Blob([new Uint8Array(size)], { type });
  return new File([blob], "cover", { type });
}

/** A prepared JPEG, as `prepareCover` would have returned it. */
function jpeg(size: number): Blob {
  return new Blob([new Uint8Array(size)], { type: "image/jpeg" });
}

describe("coverUploadPath", () => {
  it("puts the uploader's own id first, lowercased", () => {
    // The bucket policy checks `(storage.foldername(name))[1] = auth.uid()`,
    // and auth.uid() renders lowercase. An uppercase folder would pass every
    // client-side check and be refused by Postgres.
    const path = coverUploadPath("A1B2C3D4-0000-0000-0000-000000000000", "m1");
    expect(path.startsWith("a1b2c3d4-0000-0000-0000-000000000000/")).toBe(true);
  });

  it("is always a jpg, because everything is re-encoded before it gets here", () => {
    expect(coverUploadPath("u1", "m1").endsWith(".jpg")).toBe(true);
  });

  it("names the title, so one person's uploads are tellable apart", () => {
    expect(coverUploadPath("u1", "m1").includes("m1-")).toBe(true);
  });

  it("does not repeat itself, however fast the second pick comes", () => {
    // A report already filed may still point at the previous attempt, so two
    // picks cannot land on the same object — and a clock-based suffix would
    // collide for anybody who changes their mind quickly.
    const paths = new Set(Array.from({ length: 50 }, () => coverUploadPath("u1", "m1")));
    expect(paths.size).toBe(50);
  });

  it("matches the shape the media_cover_path_shape constraint requires", () => {
    // One uuid folder, one filename, nothing else. A path the column will not
    // accept is an upload that can never become a cover.
    const path = coverUploadPath("A1B2C3D4-0000-0000-0000-000000000000", "m1");
    expect(
      /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\/[A-Za-z0-9._-]+$/.test(path)
    ).toBe(true);
  });
});

describe("isCoverCandidate", () => {
  it("rules out anything that is not claiming to be a picture", () => {
    // Only a pre-check. The real one is the decode in prepareCover, which a
    // content type cannot talk its way past, and the bucket's own mime list.
    expect(isCoverCandidate(file("application/pdf", 10))).toBe(false);
    expect(isCoverCandidate(file("image/jpeg", 10))).toBe(true);
    expect(isCoverCandidate(file("image/heic", 10))).toBe(true);
  });
});

describe("uploadCoverReplacement", () => {
  it("refuses one over the size limit before it uploads", async () => {
    const upload = vi.fn();
    const client = { storage: { from: () => ({ upload }) } };

    await expect(
      uploadCoverReplacement(client as never, "u1", "m1", jpeg(COVER_MAX_BYTES + 1))
    ).rejects.toBeInstanceOf(CoverTooLargeError);
    expect(upload).not.toHaveBeenCalled();
  });

  it("returns the object path, not a URL", async () => {
    // The RPC takes a path on purpose: a URL from a client is unverifiable.
    // If this ever returned one, report_cover would reject every upload.
    const upload = vi.fn().mockResolvedValue({ error: null });
    const client = { storage: { from: () => ({ upload }) } };

    const path = await uploadCoverReplacement(client as never, "u1", "m1", jpeg(100));
    expect(path.includes("://")).toBe(false);
    expect(path.startsWith("u1/")).toBe(true);
  });

  it("uploads it as the jpeg it has been re-encoded to", async () => {
    const upload = vi.fn().mockResolvedValue({ error: null });
    const client = { storage: { from: () => ({ upload }) } };

    await uploadCoverReplacement(client as never, "u1", "m1", jpeg(100));
    expect(upload.mock.calls[0][2].contentType).toBe("image/jpeg");
  });

  it("does not overwrite an earlier upload", async () => {
    // A report already filed may still point at it, and since 20270101150000
    // nobody may overwrite one anyway.
    const upload = vi.fn().mockResolvedValue({ error: null });
    const client = { storage: { from: () => ({ upload }) } };

    await uploadCoverReplacement(client as never, "u1", "m1", jpeg(100));
    expect(upload.mock.calls[0][2].upsert).toBe(false);
  });
});

describe("reportCover", () => {
  it("calls the RPC with the three arguments it declares", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: { adopted: true }, error: null });

    await reportCover({ rpc } as never, "m1", "wrong", "u1/m1-1.jpg");

    expect(rpc.mock.calls[0][0]).toBe("report_cover");
    expect(rpc.mock.calls[0][1]).toEqual({
      _media_id: "m1",
      _reason: "wrong",
      _replacement_path: "u1/m1-1.jpg"
    });
  });

  it("passes a bare report through with no path", async () => {
    // "That's the wrong cover" is worth hearing from somebody who has no
    // better picture to hand.
    const rpc = vi.fn().mockResolvedValue({ data: { adopted: false }, error: null });

    const result = await reportCover({ rpc } as never, "m1", "poor", null);

    expect(rpc.mock.calls[0][1]._replacement_path).toBeNull();
    expect(result.adopted).toBe(false);
  });

  it("reads back whether the replacement became the cover", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: { adopted: true }, error: null });
    expect((await reportCover({ rpc } as never, "m1", "missing", "u1/x.jpg")).adopted).toBe(true);
  });

  it("treats a missing answer as not adopted rather than as adopted", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: null, error: null });
    expect((await reportCover({ rpc } as never, "m1", "missing", "u1/x.jpg")).adopted).toBe(false);
  });

  it("throws the database's own error, so its message reaches the person", async () => {
    // The rate limit and the ownership checks all arrive this way, and all
    // three say something a person can act on.
    const rpc = vi
      .fn()
      .mockResolvedValue({ data: null, error: new Error("Too many cover reports.") });

    await expect(reportCover({ rpc } as never, "m1", "wrong", null)).rejects.toThrow(
      "Too many cover reports."
    );
  });
});
